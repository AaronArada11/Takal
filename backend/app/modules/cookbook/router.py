from __future__ import annotations

import uuid
from decimal import Decimal

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import assert_owner, get_current_user
from app.db.models import (
    Ingredient,
    Recipe,
    RecipeCollection,
    RecipeCollectionItem,
    RecipeIngredient,
    RecipeStep,
    RecipeVersion,
    User,
)
from app.db.session import get_db
from app.modules.cookbook.schemas import (
    CollectionCreateRequest,
    CollectionPatchRequest,
    CollectionResponse,
    CookbookOverviewResponse,
    CookbookRecipeCreateRequest,
    CookbookRecipePatchRequest,
    CookbookRecipeSummary,
)
from app.modules.nutrition.engine import (
    IngredientAmount,
    NutrientProfilePer100g,
    calculate_recipe_nutrition,
    convert_to_grams,
)

router = APIRouter(prefix="/cookbook", tags=["cookbook"])


def _serialize_recipe(r: Recipe) -> CookbookRecipeSummary:
    return CookbookRecipeSummary(
        id=r.id,
        title=r.title,
        filipino_title=r.filipino_title,
        cuisine=r.cuisine,
        source_type=r.source_type,
        servings=r.servings,
        calories_per_serving=r.calories_per_serving,
        protein_g_per_serving=r.protein_g_per_serving,
        estimated_cost_php_per_serving=r.estimated_cost_php_per_serving,
        is_optimizer_eligible=r.is_optimizer_eligible,
        created_at=r.created_at,
    )


def _serialize_collection(c: RecipeCollection) -> CollectionResponse:
    return CollectionResponse(
        id=c.id,
        name=c.name,
        description=c.description,
        recipe_ids=[item.recipe_id for item in c.items],
        created_at=c.created_at,
    )


@router.get("", response_model=CookbookOverviewResponse)
def get_cookbook(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CookbookOverviewResponse:
    recipes = db.scalars(
        select(Recipe)
        .where(Recipe.owner_user_id == current_user.id)
        .order_by(Recipe.created_at.desc())
    ).all()
    collections = db.scalars(
        select(RecipeCollection)
        .where(RecipeCollection.user_id == current_user.id)
        .options(selectinload(RecipeCollection.items))
        .order_by(RecipeCollection.created_at.desc())
    ).all()
    return CookbookOverviewResponse(
        recipes=[_serialize_recipe(r) for r in recipes],
        collections=[_serialize_collection(c) for c in collections],
    )


@router.post("/recipes", response_model=CookbookRecipeSummary, status_code=201)
def create_cookbook_recipe(
    payload: CookbookRecipeCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CookbookRecipeSummary:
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
        slug=f"user-{uuid.uuid4().hex[:10]}",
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
    db.add(
        RecipeVersion(
            recipe_id=recipe.id,
            version_number=1,
            snapshot={"title": recipe.title, "servings": recipe.servings},
        )
    )
    db.commit()
    db.refresh(recipe)
    return _serialize_recipe(recipe)


@router.patch("/recipes/{recipe_id}", response_model=CookbookRecipeSummary)
def patch_cookbook_recipe(
    recipe_id: str,
    payload: CookbookRecipePatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CookbookRecipeSummary:
    recipe = db.get(Recipe, recipe_id)
    if recipe is None:
        raise AppError("not_found", "Recipe not found.", status_code=404)
    assert_owner(recipe.owner_user_id, current_user.id, "cookbook recipe")

    for field_name in (
        "title",
        "description",
        "servings",
        "prep_minutes",
        "cook_minutes",
        "storage_guidance",
        "reheating_guidance",
        "is_optimizer_eligible",
    ):
        val = getattr(payload, field_name)
        if val is not None:
            setattr(recipe, field_name, val)

    db.commit()
    db.refresh(recipe)
    return _serialize_recipe(recipe)


@router.delete("/recipes/{recipe_id}", status_code=204)
def delete_cookbook_recipe(
    recipe_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> None:
    recipe = db.get(Recipe, recipe_id)
    if recipe is None:
        raise AppError("not_found", "Recipe not found.", status_code=404)
    assert_owner(recipe.owner_user_id, current_user.id, "cookbook recipe")
    db.delete(recipe)
    db.commit()


@router.get("/collections", response_model=list[CollectionResponse])
def list_collections(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[CollectionResponse]:
    collections = db.scalars(
        select(RecipeCollection)
        .where(RecipeCollection.user_id == current_user.id)
        .options(selectinload(RecipeCollection.items))
        .order_by(RecipeCollection.name.asc())
    ).all()
    return [_serialize_collection(c) for c in collections]


@router.post("/collections", response_model=CollectionResponse, status_code=201)
def create_collection(
    payload: CollectionCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CollectionResponse:
    existing = db.scalar(
        select(RecipeCollection).where(
            RecipeCollection.user_id == current_user.id,
            RecipeCollection.name == payload.name,
        )
    )
    if existing is not None:
        raise AppError("duplicate_collection", "A collection with this name already exists.", status_code=409)

    col = RecipeCollection(
        user_id=current_user.id,
        name=payload.name,
        description=payload.description,
    )
    db.add(col)
    db.flush()
    for rid in dict.fromkeys(payload.recipe_ids):
        if db.get(Recipe, rid) is not None:
            db.add(RecipeCollectionItem(collection_id=col.id, recipe_id=rid))
    db.commit()
    loaded = db.scalar(
        select(RecipeCollection)
        .where(RecipeCollection.id == col.id)
        .options(selectinload(RecipeCollection.items))
    )
    return _serialize_collection(loaded)  # type: ignore[arg-type]


@router.patch("/collections/{collection_id}", response_model=CollectionResponse)
def patch_collection(
    collection_id: str,
    payload: CollectionPatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> CollectionResponse:
    col = db.scalar(
        select(RecipeCollection)
        .where(RecipeCollection.id == collection_id)
        .options(selectinload(RecipeCollection.items))
    )
    if col is None:
        raise AppError("not_found", "Collection not found.", status_code=404)
    assert_owner(col.user_id, current_user.id, "recipe collection")

    if payload.name is not None:
        col.name = payload.name
    if payload.description is not None:
        col.description = payload.description

    existing_ids = {i.recipe_id for i in col.items}
    for rid in payload.add_recipe_ids:
        if rid not in existing_ids and db.get(Recipe, rid) is not None:
            db.add(RecipeCollectionItem(collection_id=col.id, recipe_id=rid))
            existing_ids.add(rid)

    remove_set = set(payload.remove_recipe_ids)
    for item in list(col.items):
        if item.recipe_id in remove_set:
            db.delete(item)

    db.commit()
    loaded = db.scalar(
        select(RecipeCollection)
        .where(RecipeCollection.id == col.id)
        .options(selectinload(RecipeCollection.items))
    )
    return _serialize_collection(loaded)  # type: ignore[arg-type]


@router.delete("/collections/{collection_id}", status_code=204)
def delete_collection(
    collection_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> None:
    col = db.get(RecipeCollection, collection_id)
    if col is None:
        raise AppError("not_found", "Collection not found.", status_code=404)
    assert_owner(col.user_id, current_user.id, "recipe collection")
    db.delete(col)
    db.commit()
