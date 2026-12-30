from __future__ import annotations

from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.db.models import (
    BatchAllocation,
    MealBatch,
    MealPlan,
    MealPlanDay,
    PlannedMeal,
    Recipe,
    RecipeAllergen,
    RecipeIngredient,
    User,
    UserAllergen,
    UserProfile,
)
from app.integrations.llm.client import get_llm_client
from app.modules.groceries.aggregator import sync_grocery_list_for_meal_plan
from app.modules.nutrition.router import get_or_create_active_target
from app.modules.optimization.solver import (
    CandidateRecipe,
    LockedMealSpec,
    solve_weekly_meal_plan,
)


def _monday_of_week(ref: date | None = None) -> date:
    d = ref or date.today()
    return d - timedelta(days=d.weekday())


def _load_candidates(db: Session, user_id: str, goal: str, cuisine_prefs: list[str]) -> tuple[list[CandidateRecipe], bool]:
    recipes = db.scalars(
        select(Recipe)
        .where(
            Recipe.is_verified.is_(True),
            Recipe.is_optimizer_eligible.is_(True),
            (Recipe.owner_user_id.is_(None)) | (Recipe.owner_user_id == user_id),
        )
        .options(
            selectinload(Recipe.allergens).selectinload(RecipeAllergen.allergen),
            selectinload(Recipe.ingredients).selectinload(RecipeIngredient.ingredient),
        )
    ).all()

    llm_client = get_llm_client()
    raw_for_rank = [
        {
            "id": r.id,
            "title": r.title,
            "cuisine": r.cuisine,
            "meal_types": r.meal_types,
            "protein_g_per_serving": r.protein_g_per_serving or 0.0,
            "calories_per_serving": r.calories_per_serving or 0.0,
            "is_batch_friendly": r.is_batch_friendly,
        }
        for r in recipes
    ]
    scores = llm_client.rank_recipe_candidates(
        goal=goal,
        cuisine_preferences=cuisine_prefs,
        candidates=raw_for_rank,
    )
    used_llm = getattr(llm_client, "is_configured", False)

    candidates: list[CandidateRecipe] = []
    for r in recipes:
        candidates.append(
            CandidateRecipe(
                id=r.id,
                title=r.title,
                cuisine=r.cuisine,
                meal_types=list(r.meal_types or ["lunch", "dinner"]),
                allergen_codes={ra.allergen.code for ra in r.allergens if ra.allergen},
                ingredient_slugs={ri.ingredient.slug for ri in r.ingredients if ri.ingredient},
                dietary_tags=set(r.dietary_tags or []),
                calories_per_serving=float(r.calories_per_serving or 0.0),
                protein_g_per_serving=float(r.protein_g_per_serving or 0.0),
                carbs_g_per_serving=r.carbs_g_per_serving,
                fat_g_per_serving=r.fat_g_per_serving,
                cost_php_per_serving=r.estimated_cost_php_per_serving or Decimal("0.00"),
                is_batch_friendly=r.is_batch_friendly,
                is_verified=r.is_verified,
                is_optimizer_eligible=r.is_optimizer_eligible,
                llm_preference_score=scores.get(r.id, 0.5),
            )
        )
    return candidates, bool(used_llm)


def generate_and_persist_meal_plan(
    db: Session,
    *,
    user: User,
    week_start_date: date | None = None,
    weekly_budget_php: Decimal | None = None,
    strict_budget: bool = False,
    meals_per_day: int | None = None,
    target_daily_calories: int | None = None,
    target_daily_protein_g: float | None = None,
    locked_meals: list[LockedMealSpec] | None = None,
    existing_plan: MealPlan | None = None,
) -> MealPlan:
    profile = db.get(UserProfile, user.id)
    if profile is None:
        profile = UserProfile(user_id=user.id)
        db.add(profile)
        db.flush()

    target = get_or_create_active_target(db, user)
    cal_target = target_daily_calories or target.daily_calories
    prot_target = target_daily_protein_g or target.daily_protein_g
    budget = weekly_budget_php if weekly_budget_php is not None else profile.weekly_budget_php
    mpd = meals_per_day or profile.meals_per_day or 3

    user_allergen_rows = db.scalars(
        select(UserAllergen)
        .where(UserAllergen.user_id == user.id)
        .options(selectinload(UserAllergen.allergen))
    ).all()
    user_allergens = {ua.allergen.code for ua in user_allergen_rows if ua.allergen}
    excluded_ingredients = set(profile.excluded_ingredients or [])
    dietary_exclusions = set(profile.dietary_preferences or [])

    candidates, used_llm = _load_candidates(
        db,
        user_id=user.id,
        goal=profile.goal or "maintain_weight",
        cuisine_prefs=["Filipino"],
    )

    result = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=cal_target,
        target_daily_protein_g=prot_target,
        weekly_budget_php=budget,
        strict_budget=strict_budget,
        meals_per_day=mpd,
        days=7,
        user_allergens=user_allergens,
        excluded_ingredients=excluded_ingredients,
        dietary_exclusions=dietary_exclusions,
        locked_meals=locked_meals,
        used_llm_ranking=used_llm,
    )

    if not result.feasible:
        raise AppError(
            "infeasible_meal_plan",
            result.explanation or "Could not generate a feasible meal plan.",
            status_code=422,
            details={
                "limiting_factor": result.limiting_factor,
                "suggested_relaxation": result.suggested_relaxation,
                "solver_status": result.solver_status,
            },
        )

    start_date = _monday_of_week(week_start_date)
    if existing_plan is not None:
        plan = existing_plan
        for day in list(plan.days):
            db.delete(day)
        for batch in list(plan.batches):
            db.delete(batch)
        db.flush()
        plan.weekly_budget_php = budget
        plan.strict_budget = strict_budget
        plan.estimated_total_cost_php = result.estimated_total_cost_php
        plan.target_daily_calories = cal_target
        plan.target_daily_protein_g = prot_target
        plan.solver_metadata = {
            "solver_status": result.solver_status,
            "used_llm_ranking": result.used_llm_ranking,
            "batch_count": len(result.batches),
        }
    else:
        plan = MealPlan(
            user_id=user.id,
            week_start_date=start_date,
            status="active",
            weekly_budget_php=budget,
            strict_budget=strict_budget,
            estimated_total_cost_php=result.estimated_total_cost_php,
            target_daily_calories=cal_target,
            target_daily_protein_g=prot_target,
            solver_metadata={
                "solver_status": result.solver_status,
                "used_llm_ranking": result.used_llm_ranking,
                "batch_count": len(result.batches),
            },
        )
        db.add(plan)
        db.flush()

    day_models: dict[int, MealPlanDay] = {}
    for d in range(7):
        day_row = MealPlanDay(
            meal_plan_id=plan.id,
            day_index=d,
            day_date=plan.week_start_date + timedelta(days=d),
        )
        db.add(day_row)
        day_models[d] = day_row
    db.flush()

    planned_by_key: dict[tuple[int, str], PlannedMeal] = {}
    for sm in result.meals:
        pm = PlannedMeal(
            meal_plan_day_id=day_models[sm.day_index].id,
            recipe_id=sm.recipe_id,
            slot=sm.slot,
            portion_multiplier=sm.portion_multiplier,
            is_locked=sm.is_locked,
            is_leftover=sm.is_leftover,
            calories=sm.calories,
            protein_g=sm.protein_g,
            carbs_g=sm.carbs_g,
            fat_g=sm.fat_g,
            estimated_cost_php=sm.cost_php,
        )
        db.add(pm)
        planned_by_key[(sm.day_index, sm.slot)] = pm
    db.flush()

    for sb in result.batches:
        batch_row = MealBatch(
            meal_plan_id=plan.id,
            recipe_id=sb.recipe_id,
            cook_day_index=sb.cook_day_index,
            total_servings=sb.total_servings,
        )
        db.add(batch_row)
        db.flush()
        for day_idx, slot, servings_alloc, is_leftover in sb.slots:
            pm_row = planned_by_key.get((day_idx, slot))
            if pm_row is not None:
                db.add(
                    BatchAllocation(
                        batch_id=batch_row.id,
                        planned_meal_id=pm_row.id,
                        servings_allocated=servings_alloc,
                        is_leftover=is_leftover,
                    )
                )
    db.flush()

    sync_grocery_list_for_meal_plan(db, plan.id)
    db.commit()
    db.expire_all()

    return db.scalar(
        select(MealPlan)
        .where(MealPlan.id == plan.id)
        .options(
            selectinload(MealPlan.days)
            .selectinload(MealPlanDay.meals)
            .selectinload(PlannedMeal.recipe),
            selectinload(MealPlan.batches),
            selectinload(MealPlan.grocery_list),
        )
        .execution_options(populate_existing=True)
    )  # type: ignore[return-value]
