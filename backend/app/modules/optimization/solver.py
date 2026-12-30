from __future__ import annotations

from dataclasses import dataclass, field
from decimal import Decimal

from ortools.sat.python import cp_model

PORTION_MULTIPLIERS: tuple[float, ...] = (0.75, 1.0, 1.25, 1.5)


def slots_for_meals_per_day(meals_per_day: int) -> list[str]:
    if meals_per_day <= 1:
        return ["lunch"]
    if meals_per_day == 2:
        return ["lunch", "dinner"]
    if meals_per_day == 3:
        return ["breakfast", "lunch", "dinner"]
    return ["breakfast", "lunch", "dinner", "snack"]


@dataclass(frozen=True)
class CandidateRecipe:
    id: str
    title: str
    cuisine: str
    meal_types: list[str]
    allergen_codes: set[str]
    ingredient_slugs: set[str]
    dietary_tags: set[str]
    calories_per_serving: float
    protein_g_per_serving: float
    carbs_g_per_serving: float | None
    fat_g_per_serving: float | None
    cost_php_per_serving: Decimal
    is_batch_friendly: bool = True
    is_verified: bool = True
    is_optimizer_eligible: bool = True
    llm_preference_score: float = 0.5


@dataclass(frozen=True)
class LockedMealSpec:
    day_index: int
    slot: str
    recipe_id: str
    portion_multiplier: float = 1.0


@dataclass(frozen=True)
class SolvedMealSlot:
    day_index: int
    slot: str
    recipe_id: str
    portion_multiplier: float
    calories: float
    protein_g: float
    carbs_g: float | None
    fat_g: float | None
    cost_php: Decimal
    is_locked: bool = False
    is_leftover: bool = False


@dataclass(frozen=True)
class SolvedBatch:
    recipe_id: str
    cook_day_index: int
    total_servings: float
    slots: list[tuple[int, str, float, bool]]  # (day_index, slot, servings, is_leftover)


@dataclass
class OptimizationResult:
    feasible: bool
    meals: list[SolvedMealSlot] = field(default_factory=list)
    batches: list[SolvedBatch] = field(default_factory=list)
    estimated_total_cost_php: Decimal = Decimal("0.00")
    limiting_factor: str | None = None
    explanation: str | None = None
    suggested_relaxation: dict[str, object] | None = None
    solver_status: str = "UNKNOWN"
    used_llm_ranking: bool = False


def filter_candidates(
    candidates: list[CandidateRecipe],
    *,
    user_allergens: set[str],
    excluded_ingredients: set[str],
    dietary_exclusions: set[str] | None = None,
) -> list[CandidateRecipe]:
    """Apply hard safety and dietary filters before CP-SAT solving."""
    allergen_norm = {a.strip().lower() for a in user_allergens if a.strip()}
    excl_ing_norm = {i.strip().lower() for i in excluded_ingredients if i.strip()}
    diet_norm = {d.strip().lower() for d in (dietary_exclusions or set()) if d.strip()}

    eligible: list[CandidateRecipe] = []
    for c in candidates:
        if not c.is_verified or not c.is_optimizer_eligible:
            continue
        if allergen_norm and (allergen_norm & {a.lower() for a in c.allergen_codes}):
            continue
        if excl_ing_norm and (excl_ing_norm & {s.lower() for s in c.ingredient_slugs}):
            continue
        if "no_pork" in diet_norm and any("pork" in s.lower() for s in c.ingredient_slugs):
            continue
        if "pescatarian" in diet_norm and any(
            k in s.lower() for s in c.ingredient_slugs for k in ("pork", "chicken", "beef")
        ):
            continue
        if "vegetarian" in diet_norm and any(
            k in s.lower()
            for s in c.ingredient_slugs
            for k in ("pork", "chicken", "beef", "bangus", "tilapia", "tuna", "sardines", "galunggong")
        ):
            continue
        eligible.append(c)
    return eligible


def _build_and_solve(
    *,
    eligible_by_slot: dict[str, list[CandidateRecipe]],
    slots: list[str],
    days: int,
    target_daily_calories: int,
    target_daily_protein_g: float,
    weekly_budget_php: Decimal | None,
    strict_budget: bool,
    locked_map: dict[tuple[int, str], LockedMealSpec],
    time_limit_seconds: float = 3.0,
) -> tuple[int, list[SolvedMealSlot], Decimal]:
    model = cp_model.CpModel()

    # Decision variables: x[(d, slot, r_idx, p_idx)] in {0, 1}
    x: dict[tuple[int, str, int, int], cp_model.IntVar] = {}
    all_recipe_ids: set[str] = set()
    recipe_lookup: dict[str, CandidateRecipe] = {}

    for slot in slots:
        for r in eligible_by_slot[slot]:
            all_recipe_ids.add(r.id)
            recipe_lookup[r.id] = r

    for d in range(days):
        for slot in slots:
            slot_recipes = eligible_by_slot[slot]
            locked = locked_map.get((d, slot))
            slot_vars: list[cp_model.IntVar] = []
            for r_idx, rec in enumerate(slot_recipes):
                for p_idx, mult in enumerate(PORTION_MULTIPLIERS):
                    var = model.NewBoolVar(f"x_d{d}_{slot}_r{r_idx}_p{p_idx}")
                    x[(d, slot, r_idx, p_idx)] = var
                    slot_vars.append(var)
                    if locked is not None:
                        if rec.id == locked.recipe_id and abs(mult - locked.portion_multiplier) < 1e-6:
                            model.Add(var == 1)
                        else:
                            model.Add(var == 0)
            model.AddExactlyOne(slot_vars)

    objective_terms: list[cp_model.LinearExpr] = []

    # Daily nutrition objectives
    total_cost_cents_expr: list[cp_model.LinearExpr] = []
    for d in range(days):
        day_cal_terms: list[cp_model.LinearExpr] = []
        day_prot_terms: list[cp_model.LinearExpr] = []
        for slot in slots:
            for r_idx, rec in enumerate(eligible_by_slot[slot]):
                for p_idx, mult in enumerate(PORTION_MULTIPLIERS):
                    var = x[(d, slot, r_idx, p_idx)]
                    cal_int = int(round(rec.calories_per_serving * mult))
                    prot_tenths = int(round(rec.protein_g_per_serving * mult * 10))
                    cost_cents = int(round(float(rec.cost_php_per_serving) * mult * 100))

                    day_cal_terms.append(var * cal_int)
                    day_prot_terms.append(var * prot_tenths)
                    total_cost_cents_expr.append(var * cost_cents)

                    # Preference bonus from LLM/deterministic ranker (scaled negative cost)
                    pref_bonus = int(round(rec.llm_preference_score * 40))
                    if pref_bonus:
                        objective_terms.append(var * (-pref_bonus))

        day_cal = model.NewIntVar(0, 15000, f"day_cal_{d}")
        model.Add(day_cal == sum(day_cal_terms))
        cal_dev = model.NewIntVar(0, 15000, f"cal_dev_{d}")
        model.AddAbsEquality(cal_dev, day_cal - target_daily_calories)
        objective_terms.append(cal_dev * 12)

        target_prot_tenths = int(round(target_daily_protein_g * 10))
        day_prot = model.NewIntVar(0, 5000, f"day_prot_{d}")
        model.Add(day_prot == sum(day_prot_terms))
        prot_dev = model.NewIntVar(0, 5000, f"prot_dev_{d}")
        model.AddAbsEquality(prot_dev, day_prot - target_prot_tenths)
        objective_terms.append(prot_dev * 10)

        # Extra penalty for falling short of protein target
        prot_short = model.NewIntVar(0, 5000, f"prot_short_{d}")
        model.Add(prot_short >= target_prot_tenths - day_prot)
        objective_terms.append(prot_short * 8)

    # Weekly budget constraint / soft penalty
    total_cost_cents = model.NewIntVar(0, 10_000_000, "total_cost_cents")
    model.Add(total_cost_cents == sum(total_cost_cents_expr))
    if weekly_budget_php is not None:
        budget_cents = int(round(float(weekly_budget_php) * 100))
        if strict_budget:
            model.Add(total_cost_cents <= budget_cents)
        else:
            budget_over = model.NewIntVar(0, 10_000_000, "budget_over_cents")
            model.Add(budget_over >= total_cost_cents - budget_cents)
            # Soft penalty per PHP over budget
            objective_terms.append(budget_over * 2)

    # Meal variety & batch-friendly reuse
    for rid in all_recipe_ids:
        usage_vars: list[cp_model.IntVar] = []
        for d in range(days):
            for slot in slots:
                for r_idx, rec in enumerate(eligible_by_slot[slot]):
                    if rec.id == rid:
                        for p_idx in range(len(PORTION_MULTIPLIERS)):
                            usage_vars.append(x[(d, slot, r_idx, p_idx)])
        if not usage_vars:
            continue
        count_var = model.NewIntVar(0, days * len(slots), f"use_{rid[:8]}")
        model.Add(count_var == sum(usage_vars))
        # Soft penalty when same recipe used more than 2 times in a week
        excess = model.NewIntVar(0, days * len(slots), f"excess_{rid[:8]}")
        model.Add(excess >= count_var - 2)
        objective_terms.append(excess * 350)

        # Mild encouragement to reuse batch-friendly recipes across consecutive days
        rec_obj = recipe_lookup[rid]
        if rec_obj.is_batch_friendly:
            for d in range(days - 1):
                for slot in ("lunch", "dinner"):
                    if slot not in slots:
                        continue
                    r_indices = [
                        idx for idx, r in enumerate(eligible_by_slot[slot]) if r.id == rid
                    ]
                    if not r_indices:
                        continue
                    r_idx = r_indices[0]
                    used_d = model.NewBoolVar(f"used_{rid[:6]}_d{d}_{slot}")
                    used_next = model.NewBoolVar(f"used_{rid[:6]}_d{d+1}_{slot}")
                    model.Add(
                        used_d == sum(x[(d, slot, r_idx, p)] for p in range(len(PORTION_MULTIPLIERS)))
                    )
                    model.Add(
                        used_next
                        == sum(x[(d + 1, slot, r_idx, p)] for p in range(len(PORTION_MULTIPLIERS)))
                    )
                    both = model.NewBoolVar(f"batch_{rid[:6]}_d{d}_{slot}")
                    model.AddBoolAnd([used_d, used_next]).OnlyEnforceIf(both)
                    model.AddBoolOr([used_d.Not(), used_next.Not()]).OnlyEnforceIf(both.Not())
                    objective_terms.append(both * (-60))

    model.Minimize(sum(objective_terms))

    solver = cp_model.CpSolver()
    solver.parameters.max_time_in_seconds = time_limit_seconds
    solver.parameters.num_search_workers = 4
    status = solver.Solve(model)

    if status not in (cp_model.OPTIMAL, cp_model.FEASIBLE):
        return status, [], Decimal("0.00")

    solved_meals: list[SolvedMealSlot] = []
    total_cost = Decimal("0.00")
    for d in range(days):
        for slot in slots:
            locked = locked_map.get((d, slot))
            for r_idx, rec in enumerate(eligible_by_slot[slot]):
                for p_idx, mult in enumerate(PORTION_MULTIPLIERS):
                    if solver.Value(x[(d, slot, r_idx, p_idx)]) == 1:
                        cost = (rec.cost_php_per_serving * Decimal(str(mult))).quantize(
                            Decimal("0.01")
                        )
                        total_cost += cost
                        solved_meals.append(
                            SolvedMealSlot(
                                day_index=d,
                                slot=slot,
                                recipe_id=rec.id,
                                portion_multiplier=mult,
                                calories=round(rec.calories_per_serving * mult, 2),
                                protein_g=round(rec.protein_g_per_serving * mult, 2),
                                carbs_g=(
                                    None
                                    if rec.carbs_g_per_serving is None
                                    else round(rec.carbs_g_per_serving * mult, 2)
                                ),
                                fat_g=(
                                    None
                                    if rec.fat_g_per_serving is None
                                    else round(rec.fat_g_per_serving * mult, 2)
                                ),
                                cost_php=cost,
                                is_locked=locked is not None,
                                is_leftover=False,
                            )
                        )
    return status, solved_meals, total_cost.quantize(Decimal("0.01"))


def _assign_batches_and_leftovers(
    meals: list[SolvedMealSlot],
    candidates_by_id: dict[str, CandidateRecipe],
) -> tuple[list[SolvedMealSlot], list[SolvedBatch]]:
    """Group consecutive-day uses of the same batch-friendly recipe into cook-once batches."""
    meals_copy = list(meals)
    batches: list[SolvedBatch] = []
    grouped_indices: set[int] = set()

    for idx, meal in enumerate(meals_copy):
        if idx in grouped_indices:
            continue
        rec = candidates_by_id.get(meal.recipe_id)
        if rec is None or not rec.is_batch_friendly:
            continue
        # Look for a matching meal of the same recipe on the next day
        partner_indices: list[int] = []
        for j in range(idx + 1, len(meals_copy)):
            if j in grouped_indices:
                continue
            other = meals_copy[j]
            if other.recipe_id == meal.recipe_id and 1 <= (other.day_index - meal.day_index) <= 2:
                partner_indices.append(j)
                if len(partner_indices) >= 2:
                    break
        if partner_indices:
            grouped_indices.add(idx)
            batch_slots: list[tuple[int, str, float, bool]] = [
                (meal.day_index, meal.slot, meal.portion_multiplier, False)
            ]
            total_servings = meal.portion_multiplier
            for pj in partner_indices:
                grouped_indices.add(pj)
                other = meals_copy[pj]
                meals_copy[pj] = SolvedMealSlot(
                    day_index=other.day_index,
                    slot=other.slot,
                    recipe_id=other.recipe_id,
                    portion_multiplier=other.portion_multiplier,
                    calories=other.calories,
                    protein_g=other.protein_g,
                    carbs_g=other.carbs_g,
                    fat_g=other.fat_g,
                    cost_php=other.cost_php,
                    is_locked=other.is_locked,
                    is_leftover=True,
                )
                batch_slots.append((other.day_index, other.slot, other.portion_multiplier, True))
                total_servings += other.portion_multiplier
            batches.append(
                SolvedBatch(
                    recipe_id=meal.recipe_id,
                    cook_day_index=meal.day_index,
                    total_servings=round(total_servings, 2),
                    slots=batch_slots,
                )
            )
    return meals_copy, batches


def solve_weekly_meal_plan(
    *,
    candidates: list[CandidateRecipe],
    target_daily_calories: int,
    target_daily_protein_g: float,
    weekly_budget_php: Decimal | None = None,
    strict_budget: bool = False,
    meals_per_day: int = 3,
    days: int = 7,
    user_allergens: set[str] | None = None,
    excluded_ingredients: set[str] | None = None,
    dietary_exclusions: set[str] | None = None,
    locked_meals: list[LockedMealSpec] | None = None,
    used_llm_ranking: bool = False,
) -> OptimizationResult:
    slots = slots_for_meals_per_day(meals_per_day)
    eligible = filter_candidates(
        candidates,
        user_allergens=user_allergens or set(),
        excluded_ingredients=excluded_ingredients or set(),
        dietary_exclusions=dietary_exclusions,
    )

    if not eligible:
        return OptimizationResult(
            feasible=False,
            limiting_factor="allergens_or_exclusions",
            explanation=(
                "No verified recipes remain after applying your allergen and dietary filters."
            ),
            suggested_relaxation={
                "action": "relax_exclusions",
                "suggestion": "Review excluded ingredients or dietary filters, or add compatible recipes to your cookbook.",
            },
            solver_status="INFEASIBLE",
            used_llm_ranking=used_llm_ranking,
        )

    candidates_by_id = {c.id: c for c in eligible}
    locked_map: dict[tuple[int, str], LockedMealSpec] = {}
    for lm in locked_meals or []:
        if lm.recipe_id not in candidates_by_id:
            return OptimizationResult(
                feasible=False,
                limiting_factor="locked_meal_conflict",
                explanation=(
                    f"Locked meal for day {lm.day_index} ({lm.slot}) conflicts with active allergen or dietary filters."
                ),
                suggested_relaxation={
                    "action": "unlock_conflicting_meal",
                    "day_index": lm.day_index,
                    "slot": lm.slot,
                },
                solver_status="INFEASIBLE",
                used_llm_ranking=used_llm_ranking,
            )
        locked_map[(lm.day_index, lm.slot)] = lm

    eligible_by_slot: dict[str, list[CandidateRecipe]] = {}
    for slot in slots:
        slot_matches = [c for c in eligible if slot in c.meal_types]
        # Fall back to all eligible recipes for a slot only if no slot-specific ones exist
        if not slot_matches:
            slot_matches = list(eligible)
        # Ensure locked recipes for this slot are present
        for (d, s), lm in locked_map.items():
            _ = d
            if s == slot and all(r.id != lm.recipe_id for r in slot_matches):
                slot_matches.append(candidates_by_id[lm.recipe_id])
        eligible_by_slot[slot] = slot_matches

    status, solved_meals, total_cost = _build_and_solve(
        eligible_by_slot=eligible_by_slot,
        slots=slots,
        days=days,
        target_daily_calories=target_daily_calories,
        target_daily_protein_g=target_daily_protein_g,
        weekly_budget_php=weekly_budget_php,
        strict_budget=strict_budget,
        locked_map=locked_map,
    )

    if status in (cp_model.OPTIMAL, cp_model.FEASIBLE):
        final_meals, batches = _assign_batches_and_leftovers(solved_meals, candidates_by_id)
        return OptimizationResult(
            feasible=True,
            meals=final_meals,
            batches=batches,
            estimated_total_cost_php=total_cost,
            solver_status="OPTIMAL" if status == cp_model.OPTIMAL else "FEASIBLE",
            used_llm_ranking=used_llm_ranking,
        )

    # Infeasible: diagnose whether strict_budget was the limiting factor
    if strict_budget and weekly_budget_php is not None:
        min_cost_php = Decimal("0.00")
        for d in range(days):
            for slot in slots:
                locked = locked_map.get((d, slot))
                if locked is not None:
                    rec = candidates_by_id[locked.recipe_id]
                    min_cost_php += rec.cost_php_per_serving * Decimal(str(locked.portion_multiplier))
                else:
                    cheapest = min(
                        rec.cost_php_per_serving * Decimal(str(PORTION_MULTIPLIERS[0]))
                        for rec in eligible_by_slot[slot]
                    )
                    min_cost_php += cheapest
        min_cost_q = min_cost_php.quantize(Decimal("0.01"))
        return OptimizationResult(
            feasible=False,
            limiting_factor="strict_budget",
            explanation=(
                f"Strict weekly budget of PHP {weekly_budget_php:.2f} is below the minimum "
                f"achievable cost of PHP {min_cost_q:.2f} for {days} days ({len(slots)} meals/day)."
            ),
            suggested_relaxation={
                "action": "increase_budget_or_disable_strict",
                "min_feasible_budget_php": float(min_cost_q),
                "recommended_budget_php": float((min_cost_q * Decimal("1.15")).quantize(Decimal("0.01"))),
            },
            solver_status="INFEASIBLE",
            used_llm_ranking=used_llm_ranking,
        )

    return OptimizationResult(
        feasible=False,
        limiting_factor="constraints_conflict",
        explanation="No feasible meal plan satisfies all active constraints.",
        suggested_relaxation={"action": "relax_constraints"},
        solver_status="INFEASIBLE",
        used_llm_ranking=used_llm_ranking,
    )
