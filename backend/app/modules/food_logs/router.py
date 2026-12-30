from __future__ import annotations

from datetime import date

from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import assert_owner, get_current_user
from app.db.models import FoodLog, FoodLogItem, Ingredient, PlannedMeal, Recipe, User
from app.db.session import get_db
from app.modules.food_logs.schemas import (
    DailyBalanceSummary,
    FoodLogCreateRequest,
    FoodLogItemResponse,
    FoodLogPatchRequest,
    FoodLogResponse,
)
from app.modules.nutrition.engine import calculate_daily_balance, convert_to_grams
from app.modules.nutrition.router import get_or_create_active_target

router = APIRouter(prefix="/food-logs", tags=["food-logs"])


def _serialize_log(log: FoodLog) -> FoodLogResponse:
    items_out = [
        FoodLogItemResponse(
            id=i.id,
            recipe_id=i.recipe_id,
            ingredient_id=i.ingredient_id,
            planned_meal_id=i.planned_meal_id,
            label=i.label,
            quantity=i.quantity,
            unit=i.unit,
            calories=i.calories,
            protein_g=i.protein_g,
            carbs_g=i.carbs_g,
            fat_g=i.fat_g,
            logged_at=i.logged_at,
        )
        for i in log.items
    ]
    return FoodLogResponse(
        id=log.id,
        log_date=log.log_date,
        slot=log.slot,
        notes=log.notes,
        total_calories=round(sum(i.calories for i in log.items), 2),
        total_protein_g=round(sum(i.protein_g for i in log.items), 2),
        items=items_out,
        created_at=log.created_at,
    )


@router.get("", response_model=DailyBalanceSummary)
def get_food_logs(
    log_date: date | None = Query(default=None),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> DailyBalanceSummary:
    target_day = log_date or date.today()
    logs = db.scalars(
        select(FoodLog)
        .where(FoodLog.user_id == current_user.id, FoodLog.log_date == target_day)
        .options(selectinload(FoodLog.items))
        .order_by(FoodLog.created_at.asc())
    ).all()

    consumed_cal = sum(item.calories for log in logs for item in log.items)
    consumed_prot = sum(item.protein_g for log in logs for item in log.items)
    target = get_or_create_active_target(db, current_user)
    bal = calculate_daily_balance(
        target_calories=float(target.daily_calories),
        target_protein_g=float(target.daily_protein_g),
        consumed_calories=consumed_cal,
        consumed_protein_g=consumed_prot,
    )
    return DailyBalanceSummary(
        log_date=target_day,
        target_calories=bal.target_calories,
        target_protein_g=bal.target_protein_g,
        consumed_calories=round(bal.consumed_calories, 2),
        consumed_protein_g=round(bal.consumed_protein_g, 2),
        remaining_calories=round(bal.remaining_calories, 2),
        remaining_protein_g=round(bal.remaining_protein_g, 2),
        logs=[_serialize_log(log) for log in logs],
    )


@router.post("", response_model=FoodLogResponse, status_code=201)
def create_food_log(
    payload: FoodLogCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> FoodLogResponse:
    log = FoodLog(
        user_id=current_user.id,
        log_date=payload.log_date or date.today(),
        slot=payload.slot,
        notes=payload.notes,
    )
    db.add(log)
    db.flush()

    for item in payload.items:
        label = item.label
        cal = item.calories
        prot = item.protein_g
        carbs = item.carbs_g
        fat = item.fat_g

        if item.planned_meal_id:
            pm = db.get(PlannedMeal, item.planned_meal_id)
            if pm is None:
                raise AppError("not_found", "Planned meal not found.", status_code=404)
            rec = db.get(Recipe, pm.recipe_id)
            label = label or (rec.title if rec else "Planned Meal")
            cal = pm.calories if cal is None else cal
            prot = pm.protein_g if prot is None else prot
            carbs = pm.carbs_g if carbs is None else carbs
            fat = pm.fat_g if fat is None else fat
        elif item.recipe_id:
            rec = db.get(Recipe, item.recipe_id)
            if rec is None:
                raise AppError("not_found", "Recipe not found.", status_code=404)
            label = label or rec.title
            cal = (rec.calories_per_serving or 0.0) * item.quantity if cal is None else cal
            prot = (rec.protein_g_per_serving or 0.0) * item.quantity if prot is None else prot
            carbs = (
                None
                if rec.carbs_g_per_serving is None
                else rec.carbs_g_per_serving * item.quantity
            ) if carbs is None else carbs
            fat = (
                None
                if rec.fat_g_per_serving is None
                else rec.fat_g_per_serving * item.quantity
            ) if fat is None else fat
        elif item.ingredient_id:
            ing = db.scalar(
                select(Ingredient)
                .where(Ingredient.id == item.ingredient_id)
                .options(selectinload(Ingredient.nutrients), selectinload(Ingredient.units))
            )
            if ing is None or not ing.nutrients:
                raise AppError("not_found", "Ingredient not found.", status_code=404)
            label = label or ing.canonical_name
            unit_map = {u.unit_name: u.grams_per_unit for u in ing.units}
            grams = convert_to_grams(item.quantity, item.unit, unit_map)
            nut = ing.nutrients[0]
            cal = (grams / 100.0) * nut.calories_per_100g if cal is None else cal
            prot = (grams / 100.0) * nut.protein_g_per_100g if prot is None else prot
            carbs = (
                None if nut.carbs_g_per_100g is None else (grams / 100.0) * nut.carbs_g_per_100g
            ) if carbs is None else carbs
            fat = (
                None if nut.fat_g_per_100g is None else (grams / 100.0) * nut.fat_g_per_100g
            ) if fat is None else fat

        if not label or cal is None or prot is None:
            raise AppError(
                "invalid_log_item",
                "Each food log item requires a recipe_id, ingredient_id, planned_meal_id, or explicit label/calories/protein_g.",
                status_code=400,
            )

        db.add(
            FoodLogItem(
                food_log_id=log.id,
                recipe_id=item.recipe_id,
                ingredient_id=item.ingredient_id,
                planned_meal_id=item.planned_meal_id,
                label=label,
                quantity=item.quantity,
                unit=item.unit,
                calories=round(float(cal), 2),
                protein_g=round(float(prot), 2),
                carbs_g=None if carbs is None else round(float(carbs), 2),
                fat_g=None if fat is None else round(float(fat), 2),
            )
        )

    db.commit()
    loaded = db.scalar(
        select(FoodLog).where(FoodLog.id == log.id).options(selectinload(FoodLog.items))
    )
    return _serialize_log(loaded)  # type: ignore[arg-type]


@router.patch("/{log_id}", response_model=FoodLogResponse)
def patch_food_log(
    log_id: str,
    payload: FoodLogPatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> FoodLogResponse:
    log = db.scalar(
        select(FoodLog).where(FoodLog.id == log_id).options(selectinload(FoodLog.items))
    )
    if log is None:
        raise AppError("not_found", "Food log not found.", status_code=404)
    assert_owner(log.user_id, current_user.id, "food log")

    if payload.slot is not None:
        log.slot = payload.slot
    if payload.notes is not None:
        log.notes = payload.notes

    db.commit()
    db.refresh(log)
    return _serialize_log(log)


@router.delete("/{log_id}", status_code=204)
def delete_food_log(
    log_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> None:
    log = db.get(FoodLog, log_id)
    if log is None:
        raise AppError("not_found", "Food log not found.", status_code=404)
    assert_owner(log.user_id, current_user.id, "food log")
    db.delete(log)
    db.commit()
