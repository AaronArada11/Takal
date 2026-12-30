from __future__ import annotations

from datetime import date, timedelta

from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.security import get_current_user
from app.db.models import FoodLog, User, WeightLog
from app.db.session import get_db
from app.modules.nutrition.router import get_or_create_active_target
from app.modules.progress.schemas import (
    DailyNutritionProgressPoint,
    NutritionProgressResponse,
    WeightLogCreateRequest,
    WeightLogResponse,
)

router = APIRouter(prefix="/progress", tags=["progress"])


@router.get("/weight", response_model=list[WeightLogResponse])
def list_weight_logs(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[WeightLogResponse]:
    rows = db.scalars(
        select(WeightLog)
        .where(WeightLog.user_id == current_user.id)
        .order_by(WeightLog.logged_on.asc())
    ).all()
    return [
        WeightLogResponse(
            id=r.id,
            logged_on=r.logged_on,
            weight_kg=r.weight_kg,
            notes=r.notes,
            created_at=r.created_at,
        )
        for r in rows
    ]


@router.post("/weight", response_model=WeightLogResponse, status_code=201)
def create_weight_log(
    payload: WeightLogCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> WeightLogResponse:
    row = WeightLog(
        user_id=current_user.id,
        logged_on=payload.logged_on or date.today(),
        weight_kg=payload.weight_kg,
        notes=payload.notes,
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return WeightLogResponse(
        id=row.id,
        logged_on=row.logged_on,
        weight_kg=row.weight_kg,
        notes=row.notes,
        created_at=row.created_at,
    )


@router.get("/nutrition", response_model=NutritionProgressResponse)
def get_nutrition_progress(
    days: int = Query(default=7, ge=1, le=90),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> NutritionProgressResponse:
    today = date.today()
    start_day = today - timedelta(days=days - 1)
    logs = db.scalars(
        select(FoodLog)
        .where(
            FoodLog.user_id == current_user.id,
            FoodLog.log_date >= start_day,
            FoodLog.log_date <= today,
        )
        .options(selectinload(FoodLog.items))
    ).all()

    by_date: dict[date, tuple[float, float]] = {}
    for log in logs:
        cals, prot = by_date.get(log.log_date, (0.0, 0.0))
        cals += sum(i.calories for i in log.items)
        prot += sum(i.protein_g for i in log.items)
        by_date[log.log_date] = (cals, prot)

    target = get_or_create_active_target(db, current_user)
    points: list[DailyNutritionProgressPoint] = []
    for offset in range(days):
        d = start_day + timedelta(days=offset)
        cals, prot = by_date.get(d, (0.0, 0.0))
        points.append(
            DailyNutritionProgressPoint(
                log_date=d,
                consumed_calories=round(cals, 2),
                consumed_protein_g=round(prot, 2),
                target_calories=target.daily_calories,
                target_protein_g=target.daily_protein_g,
                remaining_calories=round(target.daily_calories - cals, 2),
                remaining_protein_g=round(target.daily_protein_g - prot, 2),
            )
        )
    return NutritionProgressResponse(days=days, points=points)
