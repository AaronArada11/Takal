from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import get_current_user
from app.db.models import NutritionTarget, User, UserProfile
from app.db.session import get_db
from app.modules.nutrition.engine import calculate_nutrition_targets
from app.modules.nutrition.schemas import (
    NutritionCalculateRequest,
    NutritionTargetResponse,
    NutritionTargetUpdateRequest,
)

router = APIRouter(prefix="/nutrition", tags=["nutrition"])


def get_or_create_active_target(db: Session, user: User) -> NutritionTarget:
    target = db.scalar(
        select(NutritionTarget)
        .where(NutritionTarget.user_id == user.id, NutritionTarget.is_active.is_(True))
        .order_by(NutritionTarget.created_at.desc())
    )
    if target is not None:
        return target

    profile = db.get(UserProfile, user.id)
    if profile is None:
        profile = UserProfile(user_id=user.id)
        db.add(profile)
        db.flush()

    computed = calculate_nutrition_targets(
        sex=profile.sex or "male",
        weight_kg=profile.weight_kg or 70.0,
        height_cm=profile.height_cm or 170.0,
        age=profile.age or 28,
        activity_level=profile.activity_level or "moderately_active",
        goal=profile.goal or "maintain_weight",
    )
    target = NutritionTarget(
        user_id=user.id,
        bmr=computed.bmr,
        tdee=computed.tdee,
        daily_calories=computed.daily_calories,
        daily_protein_g=computed.daily_protein_g,
        daily_carbs_g=computed.daily_carbs_g,
        daily_fat_g=computed.daily_fat_g,
        protein_g_per_kg=computed.protein_g_per_kg,
        is_active=True,
    )
    db.add(target)
    db.commit()
    db.refresh(target)
    return target


@router.post("/calculate", response_model=NutritionTargetResponse)
def calculate_nutrition(payload: NutritionCalculateRequest) -> NutritionTargetResponse:
    res = calculate_nutrition_targets(
        sex=payload.sex,
        weight_kg=payload.weight_kg,
        height_cm=payload.height_cm,
        age=payload.age,
        activity_level=payload.activity_level,
        goal=payload.goal,
        protein_g_per_kg=payload.protein_g_per_kg,
    )
    return NutritionTargetResponse(
        bmr=res.bmr,
        tdee=res.tdee,
        daily_calories=res.daily_calories,
        daily_protein_g=res.daily_protein_g,
        daily_carbs_g=res.daily_carbs_g,
        daily_fat_g=res.daily_fat_g,
        protein_g_per_kg=res.protein_g_per_kg,
    )


@router.get("/targets", response_model=NutritionTargetResponse)
def get_nutrition_targets(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> NutritionTargetResponse:
    target = get_or_create_active_target(db, current_user)
    return NutritionTargetResponse(
        id=target.id,
        bmr=target.bmr,
        tdee=target.tdee,
        daily_calories=target.daily_calories,
        daily_protein_g=target.daily_protein_g,
        daily_carbs_g=target.daily_carbs_g,
        daily_fat_g=target.daily_fat_g,
        protein_g_per_kg=target.protein_g_per_kg,
        created_at=target.created_at,
    )


@router.put("/targets", response_model=NutritionTargetResponse)
def update_nutrition_targets(
    payload: NutritionTargetUpdateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> NutritionTargetResponse:
    profile = db.get(UserProfile, current_user.id)
    if profile is None:
        profile = UserProfile(user_id=current_user.id)
        db.add(profile)
        db.flush()

    computed = calculate_nutrition_targets(
        sex=profile.sex or "male",
        weight_kg=profile.weight_kg or 70.0,
        height_cm=profile.height_cm or 170.0,
        age=profile.age or 28,
        activity_level=profile.activity_level or "moderately_active",
        goal=profile.goal or "maintain_weight",
        protein_g_per_kg=payload.protein_g_per_kg,
        override_protein_g=payload.daily_protein_g,
        override_calories=payload.daily_calories,
    )

    existing_targets = db.scalars(
        select(NutritionTarget).where(
            NutritionTarget.user_id == current_user.id, NutritionTarget.is_active.is_(True)
        )
    ).all()
    for t in existing_targets:
        t.is_active = False

    new_target = NutritionTarget(
        user_id=current_user.id,
        bmr=computed.bmr,
        tdee=computed.tdee,
        daily_calories=computed.daily_calories,
        daily_protein_g=computed.daily_protein_g,
        daily_carbs_g=computed.daily_carbs_g,
        daily_fat_g=computed.daily_fat_g,
        protein_g_per_kg=computed.protein_g_per_kg,
        is_active=True,
    )
    db.add(new_target)
    db.commit()
    db.refresh(new_target)

    return NutritionTargetResponse(
        id=new_target.id,
        bmr=new_target.bmr,
        tdee=new_target.tdee,
        daily_calories=new_target.daily_calories,
        daily_protein_g=new_target.daily_protein_g,
        daily_carbs_g=new_target.daily_carbs_g,
        daily_fat_g=new_target.daily_fat_g,
        protein_g_per_kg=new_target.protein_g_per_kg,
        created_at=new_target.created_at,
    )
