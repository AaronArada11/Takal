from __future__ import annotations

import json
from decimal import Decimal
from pathlib import Path

import pytest
from hypothesis import given, settings
from hypothesis import strategies as st

from app.modules.nutrition.engine import (
    IngredientAmount,
    NutrientProfilePer100g,
    calculate_bmr,
    calculate_calorie_target,
    calculate_daily_balance,
    calculate_nutrition_targets,
    calculate_recipe_nutrition,
    calculate_tdee,
    convert_to_grams,
)

FIXTURE_PATH = Path(__file__).resolve().parents[2] / "shared" / "nutrition_parity_fixtures.json"
FIXTURES = json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))


@pytest.mark.parametrize("case", FIXTURES["bmr_cases"], ids=lambda c: c["name"])
def test_bmr_parity_fixtures(case: dict) -> None:
    bmr = calculate_bmr(
        sex=case["sex"],
        weight_kg=case["weight_kg"],
        height_cm=case["height_cm"],
        age=case["age"],
    )
    assert bmr == pytest.approx(case["expected_bmr"], abs=1e-6)


@pytest.mark.parametrize("case", FIXTURES["tdee_cases"], ids=lambda c: c["name"])
def test_tdee_and_target_parity_fixtures(case: dict) -> None:
    res = calculate_nutrition_targets(
        sex=case["sex"],
        weight_kg=case["weight_kg"],
        height_cm=case["height_cm"],
        age=case["age"],
        activity_level=case["activity_level"],
        goal=case["goal"],
    )
    assert res.bmr == pytest.approx(case["expected_bmr"], abs=1e-6)
    assert res.tdee == pytest.approx(case["expected_tdee"], abs=1e-6)
    assert res.daily_calories == case["expected_calorie_target"]


@pytest.mark.parametrize("case", FIXTURES["daily_balance_cases"], ids=lambda c: c["name"])
def test_daily_balance_parity_fixtures(case: dict) -> None:
    bal = calculate_daily_balance(
        target_calories=case["target_calories"],
        target_protein_g=case["target_protein_g"],
        consumed_calories=case["consumed_calories"],
        consumed_protein_g=case["consumed_protein_g"],
    )
    assert bal.remaining_calories == pytest.approx(case["expected_remaining_calories"], abs=1e-6)
    assert bal.remaining_protein_g == pytest.approx(case["expected_remaining_protein_g"], abs=1e-6)


def test_deficit_respects_safe_floor() -> None:
    bmr = calculate_bmr("female", weight_kg=48.0, height_cm=152.0, age=30)
    tdee = calculate_tdee(bmr, "sedentary")
    target = calculate_calorie_target(bmr=bmr, tdee=tdee, goal="lose_weight", sex="female")
    assert target >= 1200
    assert target >= int(bmr)


def test_recipe_nutrition_distinguishes_missing_none_from_zero() -> None:
    missing_fiber_item = IngredientAmount(
        grams=100.0,
        nutrients=NutrientProfilePer100g(
            calories=120.0,
            protein_g=22.5,
            carbs_g=0.0,
            fat_g=2.6,
            fiber_g=None,
            sodium_mg=None,
        ),
        price_php_per_gram=Decimal("0.235"),
    )
    res = calculate_recipe_nutrition([missing_fiber_item], servings=1.0)
    assert res.carbs_g_per_serving == 0.0
    assert res.fiber_g_per_serving is None
    assert res.sodium_mg_per_serving is None
    assert "fiber_g" in res.missing_nutrients
    assert "sodium_mg" in res.missing_nutrients


@settings(max_examples=50)
@given(
    qty=st.floats(min_value=0.1, max_value=20.0, allow_nan=False, allow_infinity=False),
    grams_per_unit=st.floats(min_value=1.0, max_value=500.0, allow_nan=False, allow_infinity=False),
)
def test_property_unit_conversion_scales_linearly(qty: float, grams_per_unit: float) -> None:
    g1 = convert_to_grams(qty, "tasa", {"tasa": grams_per_unit})
    g2 = convert_to_grams(qty * 2.0, "tasa", {"tasa": grams_per_unit})
    assert g2 == pytest.approx(g1 * 2.0, rel=1e-6)


@settings(max_examples=50)
@given(
    grams=st.floats(min_value=10.0, max_value=1000.0, allow_nan=False, allow_infinity=False),
    servings=st.floats(min_value=1.0, max_value=8.0, allow_nan=False, allow_infinity=False),
)
def test_property_recipe_scaling_preserves_totals(grams: float, servings: float) -> None:
    item = IngredientAmount(
        grams=grams,
        nutrients=NutrientProfilePer100g(calories=150.0, protein_g=20.0, carbs_g=10.0, fat_g=3.0),
        price_php_per_gram=Decimal("0.20"),
    )
    res = calculate_recipe_nutrition([item], servings=servings)
    assert res.calories_per_serving * servings == pytest.approx(res.total_calories, rel=1e-6)
    assert res.protein_g_per_serving * servings == pytest.approx(res.total_protein_g, rel=1e-6)
