from __future__ import annotations

from decimal import Decimal

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import assert_owner, get_current_user
from app.db.models import MealPlan, MealPlanDay, PlannedMeal, Recipe, User
from app.db.session import get_db
from app.modules.groceries.aggregator import sync_grocery_list_for_meal_plan
from app.modules.optimization.schemas import (
    AddRecipeToPlanRequest,
    GenerateMealPlanRequest,
    MealBatchResponse,
    MealPlanDayResponse,
    MealPlanResponse,
    PatchPlannedMealRequest,
    PlannedMealResponse,
    SwapMealRequest,
)
from app.modules.optimization.service import generate_and_persist_meal_plan
from app.modules.optimization.solver import LockedMealSpec

router = APIRouter(prefix="/meal-plans", tags=["meal-plans"])


def _load_plan_full(db: Session, plan_id: str) -> MealPlan | None:
    return db.scalar(
        select(MealPlan)
        .where(MealPlan.id == plan_id)
        .options(
            selectinload(MealPlan.days)
            .selectinload(MealPlanDay.meals)
            .selectinload(PlannedMeal.recipe),
            selectinload(MealPlan.batches),
            selectinload(MealPlan.grocery_list),
        )
    )


def _serialize_plan(plan: MealPlan) -> MealPlanResponse:
    days_resp: list[MealPlanDayResponse] = []
    for day in sorted(plan.days, key=lambda d: d.day_index):
        meals_resp = [
            PlannedMealResponse(
                id=m.id,
                recipe_id=m.recipe_id,
                recipe_title=m.recipe.title if m.recipe else "",
                slot=m.slot,
                portion_multiplier=m.portion_multiplier,
                is_locked=m.is_locked,
                is_leftover=m.is_leftover,
                calories=m.calories,
                protein_g=m.protein_g,
                carbs_g=m.carbs_g,
                fat_g=m.fat_g,
                estimated_cost_php=m.estimated_cost_php,
            )
            for m in day.meals
        ]
        days_resp.append(
            MealPlanDayResponse(
                id=day.id,
                day_index=day.day_index,
                day_date=day.day_date,
                total_calories=round(sum(m.calories for m in day.meals), 2),
                total_protein_g=round(sum(m.protein_g for m in day.meals), 2),
                meals=meals_resp,
            )
        )

    return MealPlanResponse(
        id=plan.id,
        week_start_date=plan.week_start_date,
        status=plan.status,
        weekly_budget_php=plan.weekly_budget_php,
        strict_budget=plan.strict_budget,
        estimated_total_cost_php=plan.estimated_total_cost_php,
        target_daily_calories=plan.target_daily_calories,
        target_daily_protein_g=plan.target_daily_protein_g,
        grocery_list_id=plan.grocery_list.id if plan.grocery_list else None,
        solver_metadata=plan.solver_metadata or {},
        days=days_resp,
        batches=[
            MealBatchResponse(
                id=b.id,
                recipe_id=b.recipe_id,
                cook_day_index=b.cook_day_index,
                total_servings=b.total_servings,
            )
            for b in plan.batches
        ],
        created_at=plan.created_at,
    )


def _recalculate_plan_cost(plan: MealPlan) -> None:
    total = Decimal("0.00")
    for day in plan.days:
        for meal in day.meals:
            total += meal.estimated_cost_php
    plan.estimated_total_cost_php = total.quantize(Decimal("0.01"))


@router.post("/generate", response_model=MealPlanResponse, status_code=201)
def generate_meal_plan(
    payload: GenerateMealPlanRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = generate_and_persist_meal_plan(
        db,
        user=current_user,
        week_start_date=payload.week_start_date,
        weekly_budget_php=payload.weekly_budget_php,
        strict_budget=payload.strict_budget,
        meals_per_day=payload.meals_per_day,
        target_daily_calories=payload.target_daily_calories,
        target_daily_protein_g=payload.target_daily_protein_g,
    )
    return _serialize_plan(plan)


@router.get("", response_model=list[MealPlanResponse])
def list_meal_plans(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[MealPlanResponse]:
    plans = db.scalars(
        select(MealPlan)
        .where(MealPlan.user_id == current_user.id)
        .options(
            selectinload(MealPlan.days)
            .selectinload(MealPlanDay.meals)
            .selectinload(PlannedMeal.recipe),
            selectinload(MealPlan.batches),
            selectinload(MealPlan.grocery_list),
        )
        .order_by(MealPlan.created_at.desc())
    ).all()
    return [_serialize_plan(p) for p in plans]


@router.get("/{plan_id}", response_model=MealPlanResponse)
def get_meal_plan(
    plan_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = _load_plan_full(db, plan_id)
    if plan is None:
        raise AppError("not_found", "Meal plan not found.", status_code=404)
    assert_owner(plan.user_id, current_user.id, "meal plan")
    return _serialize_plan(plan)


@router.post("/{plan_id}/regenerate", response_model=MealPlanResponse)
def regenerate_meal_plan(
    plan_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = _load_plan_full(db, plan_id)
    if plan is None:
        raise AppError("not_found", "Meal plan not found.", status_code=404)
    assert_owner(plan.user_id, current_user.id, "meal plan")

    locked_specs: list[LockedMealSpec] = []
    for day in plan.days:
        for m in day.meals:
            if m.is_locked:
                locked_specs.append(
                    LockedMealSpec(
                        day_index=day.day_index,
                        slot=m.slot,
                        recipe_id=m.recipe_id,
                        portion_multiplier=m.portion_multiplier,
                    )
                )

    updated = generate_and_persist_meal_plan(
        db,
        user=current_user,
        week_start_date=plan.week_start_date,
        weekly_budget_php=plan.weekly_budget_php,
        strict_budget=plan.strict_budget,
        target_daily_calories=plan.target_daily_calories,
        target_daily_protein_g=plan.target_daily_protein_g,
        locked_meals=locked_specs,
        existing_plan=plan,
    )
    return _serialize_plan(updated)


@router.post("/{plan_id}/swap-meal", response_model=MealPlanResponse)
def swap_meal(
    plan_id: str,
    payload: SwapMealRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = _load_plan_full(db, plan_id)
    if plan is None:
        raise AppError("not_found", "Meal plan not found.", status_code=404)
    assert_owner(plan.user_id, current_user.id, "meal plan")

    target_meal: PlannedMeal | None = None
    for day in plan.days:
        for meal in day.meals:
            if meal.id == payload.planned_meal_id:
                target_meal = meal
                break
    if target_meal is None:
        raise AppError("not_found", "Planned meal not found in this plan.", status_code=404)

    if payload.new_recipe_id:
        new_recipe = db.get(Recipe, payload.new_recipe_id)
        if new_recipe is None:
            raise AppError("not_found", "Replacement recipe not found.", status_code=404)
    else:
        # Pick an alternative verified recipe for the same slot
        alternatives = db.scalars(
            select(Recipe).where(
                Recipe.is_verified.is_(True),
                Recipe.is_optimizer_eligible.is_(True),
                Recipe.id != target_meal.recipe_id,
            )
        ).all()
        matching = [r for r in alternatives if target_meal.slot in (r.meal_types or [])]
        pool = matching or alternatives
        if not pool:
            raise AppError("no_alternative", "No alternative recipe available.", status_code=404)
        new_recipe = pool[0]

    mult = payload.portion_multiplier or target_meal.portion_multiplier
    target_meal.recipe_id = new_recipe.id
    target_meal.portion_multiplier = mult
    target_meal.is_leftover = False
    target_meal.calories = round((new_recipe.calories_per_serving or 0.0) * mult, 2)
    target_meal.protein_g = round((new_recipe.protein_g_per_serving or 0.0) * mult, 2)
    target_meal.carbs_g = (
        None
        if new_recipe.carbs_g_per_serving is None
        else round(new_recipe.carbs_g_per_serving * mult, 2)
    )
    target_meal.fat_g = (
        None
        if new_recipe.fat_g_per_serving is None
        else round(new_recipe.fat_g_per_serving * mult, 2)
    )
    target_meal.estimated_cost_php = (
        (new_recipe.estimated_cost_php_per_serving or Decimal("0.00")) * Decimal(str(mult))
    ).quantize(Decimal("0.01"))

    if target_meal.batch_allocation is not None:
        db.delete(target_meal.batch_allocation)
    db.flush()

    _recalculate_plan_cost(plan)
    sync_grocery_list_for_meal_plan(db, plan.id)
    db.commit()
    refreshed = _load_plan_full(db, plan.id)
    return _serialize_plan(refreshed)  # type: ignore[arg-type]


@router.patch("/{plan_id}/meals/{meal_id}", response_model=MealPlanResponse)
def patch_planned_meal(
    plan_id: str,
    meal_id: str,
    payload: PatchPlannedMealRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = _load_plan_full(db, plan_id)
    if plan is None:
        raise AppError("not_found", "Meal plan not found.", status_code=404)
    assert_owner(plan.user_id, current_user.id, "meal plan")

    target_meal: PlannedMeal | None = None
    for day in plan.days:
        for meal in day.meals:
            if meal.id == meal_id:
                target_meal = meal
                break
    if target_meal is None:
        raise AppError("not_found", "Planned meal not found.", status_code=404)

    if payload.is_locked is not None:
        target_meal.is_locked = payload.is_locked
    if payload.portion_multiplier is not None:
        mult = payload.portion_multiplier
        rec = target_meal.recipe
        target_meal.portion_multiplier = mult
        target_meal.calories = round((rec.calories_per_serving or 0.0) * mult, 2)
        target_meal.protein_g = round((rec.protein_g_per_serving or 0.0) * mult, 2)
        target_meal.carbs_g = (
            None if rec.carbs_g_per_serving is None else round(rec.carbs_g_per_serving * mult, 2)
        )
        target_meal.fat_g = (
            None if rec.fat_g_per_serving is None else round(rec.fat_g_per_serving * mult, 2)
        )
        target_meal.estimated_cost_php = (
            (rec.estimated_cost_php_per_serving or Decimal("0.00")) * Decimal(str(mult))
        ).quantize(Decimal("0.01"))

    _recalculate_plan_cost(plan)
    sync_grocery_list_for_meal_plan(db, plan.id)
    db.commit()
    refreshed = _load_plan_full(db, plan.id)
    return _serialize_plan(refreshed)  # type: ignore[arg-type]


@router.post("/{plan_id}/add-recipe", response_model=MealPlanResponse, status_code=201)
def add_recipe_to_plan(
    plan_id: str,
    payload: AddRecipeToPlanRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> MealPlanResponse:
    plan = _load_plan_full(db, plan_id)
    if plan is None:
        raise AppError("not_found", "Meal plan not found.", status_code=404)
    assert_owner(plan.user_id, current_user.id, "meal plan")

    day_row = next((d for d in plan.days if d.day_index == payload.day_index), None)
    if day_row is None:
        raise AppError("not_found", "Meal plan day not found.", status_code=404)

    recipe = db.get(Recipe, payload.recipe_id)
    if recipe is None:
        raise AppError("not_found", "Recipe not found.", status_code=404)

    mult = payload.portion_multiplier
    pm = PlannedMeal(
        meal_plan_day_id=day_row.id,
        recipe_id=recipe.id,
        slot=payload.slot,
        portion_multiplier=mult,
        is_locked=payload.is_locked,
        is_leftover=False,
        calories=round((recipe.calories_per_serving or 0.0) * mult, 2),
        protein_g=round((recipe.protein_g_per_serving or 0.0) * mult, 2),
        carbs_g=(
            None
            if recipe.carbs_g_per_serving is None
            else round(recipe.carbs_g_per_serving * mult, 2)
        ),
        fat_g=(
            None if recipe.fat_g_per_serving is None else round(recipe.fat_g_per_serving * mult, 2)
        ),
        estimated_cost_php=(
            (recipe.estimated_cost_php_per_serving or Decimal("0.00")) * Decimal(str(mult))
        ).quantize(Decimal("0.01")),
    )
    db.add(pm)
    db.flush()
    _recalculate_plan_cost(plan)
    sync_grocery_list_for_meal_plan(db, plan.id)
    db.commit()
    refreshed = _load_plan_full(db, plan.id)
    return _serialize_plan(refreshed)  # type: ignore[arg-type]
