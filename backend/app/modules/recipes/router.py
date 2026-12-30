from __future__ import annotations

import uuid
from decimal import Decimal

from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import get_current_user
from app.db.models import (
    Ingredient,
    Recipe,
    RecipeAllergen,
    RecipeIngredient,
    RecipeStep,
    User,
)
from app.db.session import get_db
from app.modules.nutrition.engine import (
    IngredientAmount,
    NutrientProfilePer100g,
    calculate_recipe_nutrition,
    convert_to_grams,
)
from app.modules.recipes.schemas import (
    IngredientNutrientOut,
    IngredientPriceOut,
    IngredientResponse,
    IngredientUnitOut,
    RecipeCreateRequest,
    RecipeIngredientOut,
    RecipeResponse,
    RecipeStepOut,
)

router = APIRouter(tags=["recipes"])


def _serialize_ingredient(ing: Ingredient) -> IngredientResponse:
    return IngredientResponse(
        id=ing.id,
        slug=ing.slug,
        canonical_name=ing.canonical_name,
        filipino_name=ing.filipino_name,
        aliases=list(ing.aliases or []),
        category=ing.category,
        canonical_unit=ing.canonical_unit,
        standard_package_g=ing.standard_package_g,
        standard_package_label=ing.standard_package_label,
        allergen_codes=list(ing.allergen_codes or []),
        nutrients=[
            IngredientNutrientOut(
                state=n.state,
                calories_per_100g=n.calories_per_100g,
                protein_g_per_100g=n.protein_g_per_100g,
                carbs_g_per_100g=n.carbs_g_per_100g,
                fat_g_per_100g=n.fat_g_per_100g,
                fiber_g_per_100g=n.fiber_g_per_100g,
                sodium_mg_per_100g=n.sodium_mg_per_100g,
                provenance=n.provenance,
            )
            for n in ing.nutrients
        ],
        units=[
            IngredientUnitOut(
                unit_name=u.unit_name,
                grams_per_unit=u.grams_per_unit,
                is_local_unit=u.is_local_unit,
            )
            for u in ing.units
        ],
        prices=[
            IngredientPriceOut(
                price_php=p.price_php,
                reference_grams=p.reference_grams,
                region=p.region,
                source=p.source,
                is_estimated=p.is_estimated,
            )
            for p in ing.prices
        ],
    )


def _serialize_recipe(r: Recipe) -> RecipeResponse:
    return RecipeResponse(
        id=r.id,
        slug=r.slug,
        title=r.title,
        filipino_title=r.filipino_title,
        description=r.description,
        cuisine=r.cuisine,
        meal_types=list(r.meal_types or []),
        prep_minutes=r.prep_minutes,
        cook_minutes=r.cook_minutes,
        servings=r.servings,
        is_batch_friendly=r.is_batch_friendly,
        storage_guidance=r.storage_guidance,
        reheating_guidance=r.reheating_guidance,
        source_type=r.source_type,
        is_verified=r.is_verified,
        is_optimizer_eligible=r.is_optimizer_eligible,
        calories_per_serving=r.calories_per_serving,
        protein_g_per_serving=r.protein_g_per_serving,
        carbs_g_per_serving=r.carbs_g_per_serving,
        fat_g_per_serving=r.fat_g_per_serving,
        estimated_cost_php_per_serving=r.estimated_cost_php_per_serving,
        allergen_codes=[ra.allergen.code for ra in r.allergens if ra.allergen],
        ingredients=[
            RecipeIngredientOut(
                ingredient_id=ri.ingredient_id,
                canonical_name=ri.ingredient.canonical_name if ri.ingredient else "",
                filipino_name=ri.ingredient.filipino_name if ri.ingredient else None,
                quantity=ri.quantity,
                unit=ri.unit,
                grams=ri.grams,
                preparation_note=ri.preparation_note,
            )
            for ri in r.ingredients
        ],
        steps=[
            RecipeStepOut(step_number=s.step_number, instruction=s.instruction)
            for s in sorted(r.steps, key=lambda x: x.step_number)
        ],
    )


@router.get("/ingredients", response_model=list[IngredientResponse])
def list_ingredients(
    q: str | None = Query(default=None),
    category: str | None = Query(default=None),
    db: Session = Depends(get_db),
) -> list[IngredientResponse]:
    stmt = select(Ingredient).options(
        selectinload(Ingredient.nutrients),
        selectinload(Ingredient.units),
        selectinload(Ingredient.prices),
    )
    if category:
        stmt = stmt.where(Ingredient.category == category)
    rows = db.scalars(stmt.order_by(Ingredient.canonical_name.asc())).all()
    if q:
        ql = q.strip().lower()
        rows = [
            r
            for r in rows
            if ql in r.canonical_name.lower()
            or ql in (r.filipino_name or "").lower()
            or any(ql in a.lower() for a in (r.aliases or []))
        ]
    return [_serialize_ingredient(r) for r in rows]


@router.get("/ingredients/{ingredient_id}", response_model=IngredientResponse)
def get_ingredient(
    ingredient_id: str,
    db: Session = Depends(get_db),
) -> IngredientResponse:
    ing = db.scalar(
        select(Ingredient)
        .where(Ingredient.id == ingredient_id)
        .options(
            selectinload(Ingredient.nutrients),
            selectinload(Ingredient.units),
            selectinload(Ingredient.prices),
        )
    )
    if ing is None:
        raise AppError("not_found", "Ingredient not found.", status_code=404)
    return _serialize_ingredient(ing)


@router.get("/recipes", response_model=list[RecipeResponse])
def list_recipes(
    q: str | None = Query(default=None),
    cuisine: str | None = Query(default=None),
    meal_type: str | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[RecipeResponse]:
    stmt = (
        select(Recipe)
        .where((Recipe.owner_user_id.is_(None)) | (Recipe.owner_user_id == current_user.id))
        .options(
            selectinload(Recipe.ingredients).selectinload(RecipeIngredient.ingredient),
            selectinload(Recipe.steps),
            selectinload(Recipe.allergens).selectinload(RecipeAllergen.allergen),
        )
        .order_by(Recipe.title.asc())
    )
    if cuisine:
        stmt = stmt.where(Recipe.cuisine == cuisine)
    rows = db.scalars(stmt).all()
    if q:
        ql = q.strip().lower()
        rows = [
            r
            for r in rows
            if ql in r.title.lower() or ql in (r.filipino_title or "").lower()
        ]
    if meal_type:
        rows = [r for r in rows if meal_type in (r.meal_types or [])]
    return [_serialize_recipe(r) for r in rows]


@router.get("/recipes/{recipe_id}", response_model=RecipeResponse)
def get_recipe(
    recipe_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeResponse:
    recipe = db.scalar(
        select(Recipe)
        .where(Recipe.id == recipe_id)
        .options(
            selectinload(Recipe.ingredients).selectinload(RecipeIngredient.ingredient),
            selectinload(Recipe.steps),
            selectinload(Recipe.allergens).selectinload(RecipeAllergen.allergen),
        )
    )
    if recipe is None:
        raise AppError("not_found", "Recipe not found.", status_code=404)
    if recipe.owner_user_id is not None and recipe.owner_user_id != current_user.id:
        raise AppError("forbidden", "You do not have access to this recipe.", status_code=403)
    return _serialize_recipe(recipe)


@router.post("/recipes", response_model=RecipeResponse, status_code=201)
def create_recipe(
    payload: RecipeCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeResponse:
    ing_ids = [i.ingredient_id for i in payload.ingredients]
    ingredients = db.scalars(
        select(Ingredient)
        .where(Ingredient.id.in_(ing_ids))
        .options(
            selectinload(Ingredient.nutrients),
            selectinload(Ingredient.units),
            selectinload(Ingredient.prices),
        )
    ).all()
    ing_by_id = {ing.id: ing for ing in ingredients}

    amounts: list[IngredientAmount] = []
    resolved: list[tuple[Ingredient, float, str, float, str | None]] = []
    for item in payload.ingredients:
        ing = ing_by_id.get(item.ingredient_id)
        if ing is None or not ing.nutrients:
            raise AppError(
                "invalid_ingredient",
                f"Ingredient '{item.ingredient_id}' not found or missing nutrients.",
                status_code=400,
            )
        unit_map = {u.unit_name: u.grams_per_unit for u in ing.units}
        grams = (
            item.grams
            if item.grams is not None
            else convert_to_grams(item.quantity, item.unit, unit_map)
        )
        nut = ing.nutrients[0]
        price_per_g = (
            ing.prices[0].price_php / Decimal(str(ing.prices[0].reference_grams))
            if ing.prices
            else Decimal("0.00")
        )
        amounts.append(
            IngredientAmount(
                grams=grams,
                nutrients=NutrientProfilePer100g(
                    calories=nut.calories_per_100g,
                    protein_g=nut.protein_g_per_100g,
                    carbs_g=nut.carbs_g_per_100g,
                    fat_g=nut.fat_g_per_100g,
                    fiber_g=nut.fiber_g_per_100g,
                    sodium_mg=nut.sodium_mg_per_100g,
                ),
                price_php_per_gram=price_per_g,
            )
        )
        resolved.append((ing, item.quantity, item.unit, grams, item.preparation_note))

    nutrition = calculate_recipe_nutrition(amounts, payload.servings)
    recipe = Recipe(
        slug=f"custom-{uuid.uuid4().hex[:10]}",
        owner_user_id=current_user.id,
        title=payload.title,
        filipino_title=payload.filipino_title,
        description=payload.description,
        cuisine=payload.cuisine,
        meal_types=payload.meal_types,
        prep_minutes=payload.prep_minutes,
        cook_minutes=payload.cook_minutes,
        servings=payload.servings,
        storage_guidance=payload.storage_guidance,
        reheating_guidance=payload.reheating_guidance,
        source_type="user_created",
        is_verified=True,
        is_optimizer_eligible=True,
        calories_per_serving=round(nutrition.calories_per_serving, 2),
        protein_g_per_serving=round(nutrition.protein_g_per_serving, 2),
        carbs_g_per_serving=(
            None if nutrition.carbs_g_per_serving is None else round(nutrition.carbs_g_per_serving, 2)
        ),
        fat_g_per_serving=(
            None if nutrition.fat_g_per_serving is None else round(nutrition.fat_g_per_serving, 2)
        ),
        estimated_cost_php_per_serving=nutrition.estimated_cost_php_per_serving,
    )
    db.add(recipe)
    db.flush()

    for ing, qty, unit, grams, note in resolved:
        db.add(
            RecipeIngredient(
                recipe_id=recipe.id,
                ingredient_id=ing.id,
                quantity=qty,
                unit=unit,
                grams=grams,
                preparation_note=note,
            )
        )
    for idx, step_text in enumerate(payload.steps, start=1):
        db.add(RecipeStep(recipe_id=recipe.id, step_number=idx, instruction=step_text))
    db.commit()

    loaded = db.scalar(
        select(Recipe)
        .where(Recipe.id == recipe.id)
        .options(
            selectinload(Recipe.ingredients).selectinload(RecipeIngredient.ingredient),
            selectinload(Recipe.steps),
            selectinload(Recipe.allergens).selectinload(RecipeAllergen.allergen),
        )
    )
    return _serialize_recipe(loaded)  # type: ignore[arg-type]
