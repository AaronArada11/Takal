from __future__ import annotations

import math
from dataclasses import dataclass
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.db.models import (
    GroceryItem,
    GroceryList,
    Ingredient,
    MealBatch,
    MealPlan,
    MealPlanDay,
    PantryItem,
    PlannedMeal,
    Recipe,
    RecipeIngredient,
)

FILIPINO_GROCERY_CATEGORIES: tuple[str, ...] = (
    "Meat & Poultry",
    "Fish & Seafood",
    "Eggs & Dairy",
    "Vegetables & Produce",
    "Fruits",
    "Rice, Grains & Bread",
    "Tofu, Legumes & Nuts",
    "Canned & Packaged Goods",
    "Condiments, Oils & Spices",
    "Pantry & Dry Goods",
)


def normalize_category(category: str | None) -> str:
    if not category:
        return "Pantry & Dry Goods"
    for valid in FILIPINO_GROCERY_CATEGORIES:
        if category.strip().lower() == valid.lower():
            return valid
    return "Pantry & Dry Goods"


@dataclass(frozen=True)
class AggregatedNeed:
    ingredient_id: str | None
    name: str
    category: str
    required_grams: float
    pantry_deducted_grams: float
    net_needed_grams: float
    purchase_grams: float
    expected_remainder_grams: float
    display_quantity: str
    unit: str
    consumed_cost_php: Decimal
    checkout_cost_php: Decimal


def format_display_quantity(grams: float, unit: str = "g", package_label: str | None = None, package_g: float | None = None) -> str:
    if grams <= 0:
        return "0 g (in pantry)"
    if package_label and package_g and package_g > 0:
        packs = int(round(grams / package_g))
        if packs >= 1 and abs(packs * package_g - grams) < 1e-6:
            return f"{packs} x {package_label} ({int(round(grams))} g)"
    if unit == "mL":
        if grams >= 1000:
            return f"{grams / 1000:.2f} L"
        return f"{int(round(grams))} mL"
    if grams >= 1000:
        kg = grams / 1000.0
        return f"{kg:.2f} kg" if kg % 1 else f"{int(kg)} kg"
    return f"{int(round(grams))} g"


def compute_purchase_rounding(
    *,
    required_grams: float,
    pantry_available_grams: float,
    standard_package_g: float | None,
    price_php_per_gram: Decimal,
    unit: str = "g",
    package_label: str | None = None,
) -> tuple[float, float, float, float, Decimal, Decimal, str]:
    """Pure deterministic calculation for pantry deduction, package rounding, and split costs."""
    req = max(0.0, float(required_grams))
    pantry_avail = max(0.0, float(pantry_available_grams))
    pantry_deducted = min(req, pantry_avail)
    net_needed = max(0.0, req - pantry_deducted)

    if net_needed <= 1e-9:
        purchase_grams = 0.0
        remainder_grams = 0.0
    elif standard_package_g and standard_package_g > 0:
        packs = math.ceil(net_needed / standard_package_g)
        purchase_grams = float(packs * standard_package_g)
        remainder_grams = max(0.0, purchase_grams - net_needed)
    else:
        purchase_grams = net_needed
        remainder_grams = 0.0

    consumed_cost = (price_php_per_gram * Decimal(str(req))).quantize(Decimal("0.01"))
    checkout_cost = (price_php_per_gram * Decimal(str(purchase_grams))).quantize(Decimal("0.01"))
    display_qty = format_display_quantity(
        purchase_grams, unit=unit, package_label=package_label, package_g=standard_package_g
    )
    return (
        round(pantry_deducted, 2),
        round(net_needed, 2),
        round(purchase_grams, 2),
        round(remainder_grams, 2),
        consumed_cost,
        checkout_cost,
        display_qty,
    )


def _get_ingredient_price_per_gram(ingredient: Ingredient) -> Decimal:
    if not ingredient.prices:
        return Decimal("0.00")
    price = ingredient.prices[0]
    return price.price_php / Decimal(str(price.reference_grams))


def aggregate_meal_plan_needs(
    *,
    recipes_by_id: dict[str, Recipe],
    batches: list[MealBatch],
    planned_meals: list[PlannedMeal],
    pantry_by_ingredient_id: dict[str, float],
) -> list[AggregatedNeed]:
    """Aggregate ingredient needs without double-counting batch leftovers."""
    required_by_ing_id: dict[str, float] = {}
    ingredients_by_id: dict[str, Ingredient] = {}

    allocated_meal_ids: set[str] = set()
    for batch in batches:
        for alloc in batch.allocations:
            allocated_meal_ids.add(alloc.planned_meal_id)
        recipe = recipes_by_id.get(batch.recipe_id)
        if recipe is None or recipe.servings <= 0:
            continue
        scale = batch.total_servings / recipe.servings
        for ri in recipe.ingredients:
            ingredients_by_id[ri.ingredient_id] = ri.ingredient
            required_by_ing_id[ri.ingredient_id] = (
                required_by_ing_id.get(ri.ingredient_id, 0.0) + ri.grams * scale
            )

    for meal in planned_meals:
        if meal.id in allocated_meal_ids:
            continue
        if meal.is_leftover:
            # Leftover without an explicit batch record is already covered by its cook meal
            continue
        recipe = recipes_by_id.get(meal.recipe_id)
        if recipe is None or recipe.servings <= 0:
            continue
        scale = meal.portion_multiplier / recipe.servings
        for ri in recipe.ingredients:
            ingredients_by_id[ri.ingredient_id] = ri.ingredient
            required_by_ing_id[ri.ingredient_id] = (
                required_by_ing_id.get(ri.ingredient_id, 0.0) + ri.grams * scale
            )

    results: list[AggregatedNeed] = []
    for ing_id, req_grams in required_by_ing_id.items():
        ing = ingredients_by_id[ing_id]
        pantry_avail = pantry_by_ingredient_id.get(ing_id, 0.0)
        price_per_g = _get_ingredient_price_per_gram(ing)
        (
            pantry_deducted,
            net_needed,
            purchase_grams,
            remainder_grams,
            consumed_cost,
            checkout_cost,
            display_qty,
        ) = compute_purchase_rounding(
            required_grams=req_grams,
            pantry_available_grams=pantry_avail,
            standard_package_g=ing.standard_package_g,
            price_php_per_gram=price_per_g,
            unit=ing.canonical_unit,
            package_label=ing.standard_package_label,
        )
        results.append(
            AggregatedNeed(
                ingredient_id=ing.id,
                name=ing.canonical_name,
                category=normalize_category(ing.category),
                required_grams=round(req_grams, 2),
                pantry_deducted_grams=pantry_deducted,
                net_needed_grams=net_needed,
                purchase_grams=purchase_grams,
                expected_remainder_grams=remainder_grams,
                display_quantity=display_qty,
                unit=ing.canonical_unit,
                consumed_cost_php=consumed_cost,
                checkout_cost_php=checkout_cost,
            )
        )

    cat_order = {cat: idx for idx, cat in enumerate(FILIPINO_GROCERY_CATEGORIES)}
    results.sort(key=lambda item: (cat_order.get(item.category, 99), item.name.lower()))
    return results


def sync_grocery_list_for_meal_plan(db: Session, meal_plan_id: str) -> GroceryList:
    """Create or regenerate a GroceryList for a MealPlan, preserving manual items and purchased state."""
    meal_plan = db.scalar(
        select(MealPlan)
        .where(MealPlan.id == meal_plan_id)
        .options(
            selectinload(MealPlan.days).selectinload(MealPlanDay.meals),
            selectinload(MealPlan.batches).selectinload(MealBatch.allocations),
            selectinload(MealPlan.grocery_list).selectinload(GroceryList.items),
        )
    )
    if meal_plan is None:
        raise ValueError(f"MealPlan '{meal_plan_id}' not found.")

    planned_meals = [meal for day in meal_plan.days for meal in day.meals]
    recipe_ids = {meal.recipe_id for meal in planned_meals} | {
        batch.recipe_id for batch in meal_plan.batches
    }

    recipes = (
        db.scalars(
            select(Recipe)
            .where(Recipe.id.in_(recipe_ids))
            .options(
                selectinload(Recipe.ingredients)
                .selectinload(RecipeIngredient.ingredient)
                .selectinload(Ingredient.prices)
            )
        ).all()
        if recipe_ids
        else []
    )
    recipes_by_id = {r.id: r for r in recipes}

    pantry_rows = db.scalars(
        select(PantryItem).where(PantryItem.user_id == meal_plan.user_id)
    ).all()
    pantry_by_ing: dict[str, float] = {}
    for p in pantry_rows:
        if p.ingredient_id:
            pantry_by_ing[p.ingredient_id] = pantry_by_ing.get(p.ingredient_id, 0.0) + p.quantity_grams

    needs = aggregate_meal_plan_needs(
        recipes_by_id=recipes_by_id,
        batches=list(meal_plan.batches),
        planned_meals=planned_meals,
        pantry_by_ingredient_id=pantry_by_ing,
    )

    grocery_list = db.scalar(
        select(GroceryList)
        .where(GroceryList.meal_plan_id == meal_plan.id)
        .options(selectinload(GroceryList.items))
        .execution_options(populate_existing=True)
    )
    purchased_by_ing_id: dict[str, bool] = {}
    manual_items: list[GroceryItem] = []

    if grocery_list is None:
        grocery_list = GroceryList(
            user_id=meal_plan.user_id,
            meal_plan_id=meal_plan.id,
            title=f"Groceries for Week of {meal_plan.week_start_date.isoformat()}",
        )
        db.add(grocery_list)
        meal_plan.grocery_list = grocery_list
        db.flush()
    else:
        for existing in list(grocery_list.items):
            if existing.is_manual:
                manual_items.append(existing)
            else:
                if existing.ingredient_id:
                    purchased_by_ing_id[existing.ingredient_id] = existing.is_purchased
                db.delete(existing)
        db.flush()

    total_consumed = Decimal("0.00")
    total_checkout = Decimal("0.00")

    for need in needs:
        total_consumed += need.consumed_cost_php
        total_checkout += need.checkout_cost_php
        item = GroceryItem(
            grocery_list_id=grocery_list.id,
            ingredient_id=need.ingredient_id,
            name=need.name,
            category=need.category,
            required_grams=need.required_grams,
            pantry_deducted_grams=need.pantry_deducted_grams,
            net_needed_grams=need.net_needed_grams,
            purchase_grams=need.purchase_grams,
            expected_remainder_grams=need.expected_remainder_grams,
            display_quantity=need.display_quantity,
            unit=need.unit,
            consumed_cost_php=need.consumed_cost_php,
            checkout_cost_php=need.checkout_cost_php,
            is_purchased=purchased_by_ing_id.get(need.ingredient_id or "", False),
            is_manual=False,
        )
        db.add(item)

    for manual in manual_items:
        total_checkout += manual.checkout_cost_php

    grocery_list.consumed_cost_php = total_consumed.quantize(Decimal("0.01"))
    grocery_list.checkout_cost_php = total_checkout.quantize(Decimal("0.01"))
    db.flush()
    return db.scalar(
        select(GroceryList)
        .where(GroceryList.id == grocery_list.id)
        .options(selectinload(GroceryList.items))
        .execution_options(populate_existing=True)
    )  # type: ignore[return-value]
