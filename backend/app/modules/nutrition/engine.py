from __future__ import annotations

import math
from dataclasses import dataclass, field
from decimal import Decimal

ACTIVITY_MULTIPLIERS: dict[str, float] = {
    "sedentary": 1.200,
    "lightly_active": 1.375,
    "moderately_active": 1.550,
    "very_active": 1.725,
    "extra_active": 1.900,
}

GOAL_CALORIE_ADJUSTMENTS: dict[str, float] = {
    "lose_weight": -400.0,
    "maintain_weight": 0.0,
    "gain_weight": 300.0,
    "build_muscle": 250.0,
}

DEFAULT_PROTEIN_G_PER_KG: dict[str, float] = {
    "lose_weight": 1.8,
    "maintain_weight": 1.5,
    "gain_weight": 1.6,
    "build_muscle": 1.8,
}

GENERIC_UNIT_GRAMS: dict[str, float] = {
    "g": 1.0,
    "gram": 1.0,
    "grams": 1.0,
    "kg": 1000.0,
    "kilogram": 1000.0,
    "kilograms": 1000.0,
    "ml": 1.0,
    "milliliter": 1.0,
    "milliliters": 1.0,
    "l": 1000.0,
    "liter": 1000.0,
    "tbsp": 15.0,
    "kutsara": 15.0,
    "tablespoon": 15.0,
    "tsp": 5.0,
    "kutsarita": 5.0,
    "teaspoon": 5.0,
    "cup": 240.0,
    "tasa": 240.0,
    "sandok": 60.0,
    "piraso": 50.0,
    "piece": 50.0,
    "pcs": 50.0,
    "clove": 5.0,
    "butil": 5.0,
    "can": 155.0,
    "pack": 250.0,
    "slice": 30.0,
}


def _round_half_up(value: float) -> int:
    return int(math.floor(value + 0.5))


@dataclass(frozen=True)
class NutritionTargetResult:
    bmr: float
    tdee: float
    daily_calories: int
    daily_protein_g: float
    daily_carbs_g: float
    daily_fat_g: float
    protein_g_per_kg: float


@dataclass(frozen=True)
class DailyBalanceResult:
    target_calories: float
    target_protein_g: float
    consumed_calories: float
    consumed_protein_g: float
    remaining_calories: float
    remaining_protein_g: float


@dataclass(frozen=True)
class NutrientProfilePer100g:
    calories: float
    protein_g: float
    carbs_g: float | None = None
    fat_g: float | None = None
    fiber_g: float | None = None
    sodium_mg: float | None = None


@dataclass(frozen=True)
class IngredientAmount:
    grams: float
    nutrients: NutrientProfilePer100g
    price_php_per_gram: Decimal | None = None


@dataclass(frozen=True)
class RecipeNutritionResult:
    total_calories: float
    total_protein_g: float
    total_carbs_g: float | None
    total_fat_g: float | None
    total_fiber_g: float | None
    total_sodium_mg: float | None
    calories_per_serving: float
    protein_g_per_serving: float
    carbs_g_per_serving: float | None
    fat_g_per_serving: float | None
    fiber_g_per_serving: float | None
    sodium_mg_per_serving: float | None
    estimated_cost_php_total: Decimal
    estimated_cost_php_per_serving: Decimal
    missing_nutrients: list[str] = field(default_factory=list)


def calculate_bmr(sex: str, weight_kg: float, height_cm: float, age: int) -> float:
    """Mifflin-St Jeor BMR formula."""
    if weight_kg <= 0 or height_cm <= 0 or age <= 0:
        raise ValueError("weight_kg, height_cm, and age must be positive.")
    sex_norm = sex.strip().lower()
    base = 10.0 * weight_kg + 6.25 * height_cm - 5.0 * age
    if sex_norm == "male":
        return base + 5.0
    if sex_norm == "female":
        return base - 161.0
    raise ValueError(f"Unsupported sex '{sex}'. Expected 'male' or 'female'.")


def calculate_tdee(bmr: float, activity_level: str) -> float:
    level = activity_level.strip().lower()
    if level not in ACTIVITY_MULTIPLIERS:
        raise ValueError(
            f"Unsupported activity_level '{activity_level}'. "
            f"Expected one of {sorted(ACTIVITY_MULTIPLIERS)}."
        )
    return bmr * ACTIVITY_MULTIPLIERS[level]


def calculate_calorie_target(bmr: float, tdee: float, goal: str, sex: str) -> int:
    goal_norm = goal.strip().lower()
    if goal_norm not in GOAL_CALORIE_ADJUSTMENTS:
        raise ValueError(
            f"Unsupported goal '{goal}'. Expected one of {sorted(GOAL_CALORIE_ADJUSTMENTS)}."
        )
    raw_target = tdee + GOAL_CALORIE_ADJUSTMENTS[goal_norm]
    if goal_norm == "lose_weight":
        safe_floor = 1500.0 if sex.strip().lower() == "male" else 1200.0
        raw_target = max(raw_target, bmr, safe_floor)
    return _round_half_up(raw_target)


def calculate_nutrition_targets(
    *,
    sex: str,
    weight_kg: float,
    height_cm: float,
    age: int,
    activity_level: str,
    goal: str,
    protein_g_per_kg: float | None = None,
    override_protein_g: float | None = None,
    override_calories: int | None = None,
) -> NutritionTargetResult:
    bmr = calculate_bmr(sex=sex, weight_kg=weight_kg, height_cm=height_cm, age=age)
    tdee = calculate_tdee(bmr=bmr, activity_level=activity_level)
    daily_calories = (
        int(override_calories)
        if override_calories is not None
        else calculate_calorie_target(bmr=bmr, tdee=tdee, goal=goal, sex=sex)
    )

    goal_norm = goal.strip().lower()
    g_per_kg = (
        protein_g_per_kg
        if protein_g_per_kg is not None
        else DEFAULT_PROTEIN_G_PER_KG.get(goal_norm, 1.6)
    )
    if override_protein_g is not None:
        daily_protein_g = float(override_protein_g)
        g_per_kg = daily_protein_g / weight_kg
    else:
        clamped_ratio = min(max(g_per_kg, 1.2), 2.2)
        daily_protein_g = round(weight_kg * clamped_ratio, 1)
        g_per_kg = clamped_ratio

    # Fat at ~27% of calories, carbs fill the remainder (never negative)
    fat_calories = daily_calories * 0.27
    daily_fat_g = round(fat_calories / 9.0, 1)
    remaining_for_carbs = max(0.0, daily_calories - (daily_protein_g * 4.0) - (daily_fat_g * 9.0))
    daily_carbs_g = round(remaining_for_carbs / 4.0, 1)

    return NutritionTargetResult(
        bmr=bmr,
        tdee=tdee,
        daily_calories=daily_calories,
        daily_protein_g=daily_protein_g,
        daily_carbs_g=daily_carbs_g,
        daily_fat_g=daily_fat_g,
        protein_g_per_kg=round(g_per_kg, 2),
    )


def calculate_daily_balance(
    *,
    target_calories: float,
    target_protein_g: float,
    consumed_calories: float,
    consumed_protein_g: float,
) -> DailyBalanceResult:
    """Compute remaining daily calories and protein, allowing negative values when exceeded."""
    return DailyBalanceResult(
        target_calories=target_calories,
        target_protein_g=target_protein_g,
        consumed_calories=consumed_calories,
        consumed_protein_g=consumed_protein_g,
        remaining_calories=round(target_calories - consumed_calories, 4),
        remaining_protein_g=round(target_protein_g - consumed_protein_g, 4),
    )


def convert_to_grams(
    quantity: float,
    unit: str,
    ingredient_unit_map: dict[str, float] | None = None,
) -> float:
    """Convert a quantity + unit to canonical grams using ingredient-specific conversions first."""
    if quantity < 0:
        raise ValueError("Quantity must be non-negative.")
    unit_norm = unit.strip().lower()
    if ingredient_unit_map:
        normalized_map = {k.strip().lower(): v for k, v in ingredient_unit_map.items()}
        if unit_norm in normalized_map:
            return quantity * normalized_map[unit_norm]
    if unit_norm in GENERIC_UNIT_GRAMS:
        return quantity * GENERIC_UNIT_GRAMS[unit_norm]
    raise ValueError(f"Unknown unit '{unit}'.")


def _sum_optional_nutrient(
    items: list[IngredientAmount], attr: str, missing_fields: list[str]
) -> float | None:
    """Sum an optional nutrient across ingredients without fabricating 0.0 when data is missing."""
    known_values: list[float] = []
    any_missing = False
    for item in items:
        per_100g = getattr(item.nutrients, attr)
        if per_100g is None:
            any_missing = True
        else:
            known_values.append((item.grams / 100.0) * per_100g)
    if any_missing:
        missing_fields.append(attr)
    if not known_values:
        return None
    return sum(known_values)


def calculate_recipe_nutrition(
    items: list[IngredientAmount],
    servings: float,
) -> RecipeNutritionResult:
    """Compute exact recipe nutrition from canonical grams without premature rounding."""
    if servings <= 0:
        raise ValueError("servings must be positive.")

    total_calories = sum((item.grams / 100.0) * item.nutrients.calories for item in items)
    total_protein = sum((item.grams / 100.0) * item.nutrients.protein_g for item in items)

    missing_fields: list[str] = []
    total_carbs = _sum_optional_nutrient(items, "carbs_g", missing_fields)
    total_fat = _sum_optional_nutrient(items, "fat_g", missing_fields)
    total_fiber = _sum_optional_nutrient(items, "fiber_g", missing_fields)
    total_sodium = _sum_optional_nutrient(items, "sodium_mg", missing_fields)

    total_cost = Decimal("0.00")
    for item in items:
        if item.price_php_per_gram is not None:
            total_cost += item.price_php_per_gram * Decimal(str(item.grams))
    total_cost_q = total_cost.quantize(Decimal("0.01"))
    per_serving_cost = (total_cost / Decimal(str(servings))).quantize(Decimal("0.01"))

    return RecipeNutritionResult(
        total_calories=total_calories,
        total_protein_g=total_protein,
        total_carbs_g=total_carbs,
        total_fat_g=total_fat,
        total_fiber_g=total_fiber,
        total_sodium_mg=total_sodium,
        calories_per_serving=total_calories / servings,
        protein_g_per_serving=total_protein / servings,
        carbs_g_per_serving=None if total_carbs is None else total_carbs / servings,
        fat_g_per_serving=None if total_fat is None else total_fat / servings,
        fiber_g_per_serving=None if total_fiber is None else total_fiber / servings,
        sodium_mg_per_serving=None if total_sodium is None else total_sodium / servings,
        estimated_cost_php_total=total_cost_q,
        estimated_cost_php_per_serving=per_serving_cost,
        missing_nutrients=missing_fields,
    )
