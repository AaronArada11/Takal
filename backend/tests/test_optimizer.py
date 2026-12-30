from __future__ import annotations

from decimal import Decimal

from app.core.config import Settings
from app.integrations.llm.client import OpenAICompatibleLLMClient
from app.modules.optimization.solver import (
    CandidateRecipe,
    LockedMealSpec,
    solve_weekly_meal_plan,
)


def _sample_candidates() -> list[CandidateRecipe]:
    return [
        CandidateRecipe(
            id="r_tapsilog",
            title="Lean Tapsilog",
            cuisine="Filipino",
            meal_types=["breakfast"],
            allergen_codes={"egg", "soy"},
            ingredient_slugs={"beef_sirloin", "chicken_egg", "white_rice_cooked"},
            dietary_tags=set(),
            calories_per_serving=580.0,
            protein_g_per_serving=42.0,
            carbs_g_per_serving=54.0,
            fat_g_per_serving=20.0,
            cost_php_per_serving=Decimal("95.00"),
            is_batch_friendly=False,
        ),
        CandidateRecipe(
            id="r_oats",
            title="Protein Overnight Oats",
            cuisine="International",
            meal_types=["breakfast"],
            allergen_codes={"dairy", "peanut", "gluten"},
            ingredient_slugs={"rolled_oats", "greek_yogurt", "saba_banana", "peanuts"},
            dietary_tags={"vegetarian"},
            calories_per_serving=490.0,
            protein_g_per_serving=28.0,
            carbs_g_per_serving=65.0,
            fat_g_per_serving=14.0,
            cost_php_per_serving=Decimal("65.00"),
            is_batch_friendly=True,
        ),
        CandidateRecipe(
            id="r_sardinas",
            title="Ginisang Sardinas",
            cuisine="Filipino",
            meal_types=["breakfast", "lunch", "dinner"],
            allergen_codes={"fish"},
            ingredient_slugs={"canned_sardines", "white_rice_cooked", "malunggay"},
            dietary_tags={"pescatarian"},
            calories_per_serving=480.0,
            protein_g_per_serving=32.0,
            carbs_g_per_serving=56.0,
            fat_g_per_serving=12.0,
            cost_php_per_serving=Decimal("42.00"),
            is_batch_friendly=False,
        ),
        CandidateRecipe(
            id="r_adobo",
            title="Chicken Adobo",
            cuisine="Filipino",
            meal_types=["lunch", "dinner"],
            allergen_codes={"soy", "gluten"},
            ingredient_slugs={"chicken_thigh", "white_rice_cooked", "soy_sauce"},
            dietary_tags=set(),
            calories_per_serving=620.0,
            protein_g_per_serving=38.0,
            carbs_g_per_serving=48.0,
            fat_g_per_serving=26.0,
            cost_php_per_serving=Decimal("68.00"),
            is_batch_friendly=True,
        ),
        CandidateRecipe(
            id="r_tinola",
            title="Tinolang Manok",
            cuisine="Filipino",
            meal_types=["lunch", "dinner"],
            allergen_codes={"fish"},
            ingredient_slugs={"chicken_breast", "white_rice_cooked", "chayote_sayote"},
            dietary_tags=set(),
            calories_per_serving=510.0,
            protein_g_per_serving=44.0,
            carbs_g_per_serving=50.0,
            fat_g_per_serving=10.0,
            cost_php_per_serving=Decimal("62.00"),
            is_batch_friendly=True,
        ),
        CandidateRecipe(
            id="r_grilled_chicken",
            title="Grilled Chicken Bowl",
            cuisine="International",
            meal_types=["breakfast", "lunch", "dinner"],
            allergen_codes=set(),
            ingredient_slugs={"chicken_breast", "sweet_potato_kamote", "cabbage"},
            dietary_tags=set(),
            calories_per_serving=470.0,
            protein_g_per_serving=45.0,
            carbs_g_per_serving=44.0,
            fat_g_per_serving=9.0,
            cost_php_per_serving=Decimal("70.00"),
            is_batch_friendly=True,
        ),
    ]


def test_optimizer_excludes_allergens_strictly() -> None:
    candidates = _sample_candidates()
    res = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=1800,
        target_daily_protein_g=120.0,
        weekly_budget_php=Decimal("2500.00"),
        user_allergens={"peanut", "fish"},
        meals_per_day=3,
    )
    assert res.feasible is True
    assert len(res.meals) == 21
    by_id = {c.id: c for c in candidates}
    for meal in res.meals:
        assert not (by_id[meal.recipe_id].allergen_codes & {"peanut", "fish"})


def test_optimizer_preserves_locked_meals() -> None:
    candidates = _sample_candidates()
    locked = [
        LockedMealSpec(day_index=0, slot="lunch", recipe_id="r_adobo", portion_multiplier=1.25),
        LockedMealSpec(day_index=2, slot="breakfast", recipe_id="r_tapsilog", portion_multiplier=1.0),
    ]
    res = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=2000,
        target_daily_protein_g=130.0,
        weekly_budget_php=Decimal("2500.00"),
        locked_meals=locked,
    )
    assert res.feasible is True
    meal_map = {(m.day_index, m.slot): m for m in res.meals}
    assert meal_map[(0, "lunch")].recipe_id == "r_adobo"
    assert meal_map[(0, "lunch")].portion_multiplier == 1.25
    assert meal_map[(0, "lunch")].is_locked is True
    assert meal_map[(2, "breakfast")].recipe_id == "r_tapsilog"


def test_optimizer_enforces_strict_budget_and_reports_infeasible_budget() -> None:
    candidates = _sample_candidates()
    feasible_res = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=1700,
        target_daily_protein_g=110.0,
        weekly_budget_php=Decimal("1500.00"),
        strict_budget=True,
    )
    assert feasible_res.feasible is True
    assert feasible_res.estimated_total_cost_php <= Decimal("1500.00")

    infeasible_res = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=1700,
        target_daily_protein_g=110.0,
        weekly_budget_php=Decimal("100.00"),
        strict_budget=True,
    )
    assert infeasible_res.feasible is False
    assert infeasible_res.limiting_factor == "strict_budget"
    assert infeasible_res.suggested_relaxation is not None
    assert infeasible_res.suggested_relaxation["min_feasible_budget_php"] > 100.0


def test_optimizer_reports_infeasible_when_all_excluded() -> None:
    candidates = [
        c for c in _sample_candidates() if c.id in ("r_oats", "r_sardinas")
    ]
    res = solve_weekly_meal_plan(
        candidates=candidates,
        target_daily_calories=1800,
        target_daily_protein_g=110.0,
        user_allergens={"peanut", "fish"},
    )
    assert res.feasible is False
    assert res.limiting_factor == "allergens_or_exclusions"


def test_llm_client_falls_back_deterministically_without_api_key() -> None:
    client = OpenAICompatibleLLMClient(Settings(llm_api_key=""))
    scores = client.rank_recipe_candidates(
        goal="build_muscle",
        cuisine_preferences=["Filipino"],
        candidates=[
            {"id": "r1", "title": "Tinolang Manok", "cuisine": "Filipino", "protein_g_per_serving": 44, "calories_per_serving": 500, "is_batch_friendly": True},
            {"id": "r2", "title": "Plain Toast", "cuisine": "Other", "protein_g_per_serving": 6, "calories_per_serving": 300, "is_batch_friendly": False},
        ],
    )
    assert scores["r1"] > scores["r2"]
    assert 0.0 <= scores["r1"] <= 1.0
