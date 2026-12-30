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
    RecipeImportJob,
    RecipeIngredient,
    RecipeStep,
    RecipeVersion,
    User,
)
from app.db.session import get_db
from app.modules.nutrition.engine import (
    IngredientAmount,
    NutrientProfilePer100g,
    calculate_recipe_nutrition,
    convert_to_grams,
)
from app.modules.recipe_imports.pipeline import run_import_pipeline
from app.modules.recipe_imports.schemas import (
    RecipeImportConfirmRequest,
    RecipeImportCreateRequest,
    RecipeImportJobResponse,
)

router = APIRouter(prefix="/recipe-imports", tags=["recipe-imports"])


def _serialize_job(job: RecipeImportJob) -> RecipeImportJobResponse:
    return RecipeImportJobResponse(
        id=job.id,
        source_url=job.source_url,
        source_platform=job.source_platform,
        status=job.status,
        extracted_draft=job.extracted_draft or {},
        field_confidence=job.field_confidence or {},
        error_message=job.error_message,
        confirmed_recipe_id=job.confirmed_recipe_id,
        created_at=job.created_at,
        updated_at=job.updated_at,
    )


@router.post("", response_model=RecipeImportJobResponse, status_code=201)
def create_import_job(
    payload: RecipeImportCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeImportJobResponse:
    if not payload.source_url and not payload.raw_caption_text:
        raise AppError(
            "invalid_import_request",
            "Provide either source_url or raw_caption_text.",
            status_code=400,
        )

    res = run_import_pipeline(
        db,
        source_url=payload.source_url,
        raw_caption_text=payload.raw_caption_text,
    )
    job = RecipeImportJob(
        user_id=current_user.id,
        source_url=payload.source_url,
        source_platform=res.source_platform,
        raw_caption_text=payload.raw_caption_text,
        status=res.status,
        extracted_draft=res.extracted_draft,
        field_confidence=res.field_confidence,
        error_message=res.error_message,
    )
    db.add(job)
    db.commit()
    db.refresh(job)
    return _serialize_job(job)


@router.get("/{job_id}", response_model=RecipeImportJobResponse)
def get_import_job(
    job_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeImportJobResponse:
    job = db.get(RecipeImportJob, job_id)
    if job is None:
        raise AppError("not_found", "Recipe import job not found.", status_code=404)
    assert_owner(job.user_id, current_user.id, "recipe import job")
    return _serialize_job(job)


@router.post("/{job_id}/retry", response_model=RecipeImportJobResponse)
def retry_import_job(
    job_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeImportJobResponse:
    job = db.get(RecipeImportJob, job_id)
    if job is None:
        raise AppError("not_found", "Recipe import job not found.", status_code=404)
    assert_owner(job.user_id, current_user.id, "recipe import job")

    res = run_import_pipeline(
        db,
        source_url=job.source_url,
        raw_caption_text=job.raw_caption_text,
    )
    job.source_platform = res.source_platform
    job.extracted_draft = res.extracted_draft
    job.field_confidence = res.field_confidence
    job.status = res.status
    job.error_message = res.error_message
    db.commit()
    db.refresh(job)
    return _serialize_job(job)


@router.post("/{job_id}/confirm", response_model=RecipeImportJobResponse)
def confirm_import_job(
    job_id: str,
    payload: RecipeImportConfirmRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> RecipeImportJobResponse:
    job = db.get(RecipeImportJob, job_id)
    if job is None:
        raise AppError("not_found", "Recipe import job not found.", status_code=404)
    assert_owner(job.user_id, current_user.id, "recipe import job")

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
    resolved_rows: list[tuple[Ingredient, float, str, float, str | None]] = []
    for item in payload.ingredients:
        ing = ing_by_id.get(item.ingredient_id)
        if ing is None:
            raise AppError(
                "ingredient_not_found",
                f"Ingredient '{item.ingredient_id}' not found.",
                status_code=400,
            )
        if not ing.nutrients:
            raise AppError(
                "missing_nutrients",
                f"Ingredient '{ing.canonical_name}' has no verified nutrient profile.",
                status_code=400,
            )
        unit_map = {u.unit_name: u.grams_per_unit for u in ing.units}
        grams = item.grams if item.grams is not None else convert_to_grams(item.quantity, item.unit, unit_map)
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
        resolved_rows.append((ing, item.quantity, item.unit, grams, item.preparation_note))

    nutrition = calculate_recipe_nutrition(amounts, payload.servings)
    slug = f"imported-{uuid.uuid4().hex[:10]}"

    recipe = Recipe(
        slug=slug,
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
        source_type="imported",
        source_url=job.source_url,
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

    for ing, qty, unit, grams, note in resolved_rows:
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
            snapshot={
                "title": recipe.title,
                "servings": recipe.servings,
                "calories_per_serving": recipe.calories_per_serving,
                "protein_g_per_serving": recipe.protein_g_per_serving,
            },
        )
    )

    job.status = "confirmed"
    job.confirmed_recipe_id = recipe.id
    job.field_confidence = {
        **(job.field_confidence or {}),
        "title": "user_confirmed",
        "ingredients": "user_confirmed",
        "steps": "user_confirmed",
    }
    db.commit()
    db.refresh(job)
    return _serialize_job(job)


@router.delete("/{job_id}", status_code=204)
def delete_import_job(
    job_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> None:
    job = db.get(RecipeImportJob, job_id)
    if job is None:
        raise AppError("not_found", "Recipe import job not found.", status_code=404)
    assert_owner(job.user_id, current_user.id, "recipe import job")
    db.delete(job)
    db.commit()
