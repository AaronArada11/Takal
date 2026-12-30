from __future__ import annotations

from datetime import UTC, datetime

from fastapi import APIRouter, Depends
from sqlalchemy import func, select
from sqlalchemy.orm import Session, selectinload

from app.core.security import get_current_user
from app.db.models import (
    Allergen,
    FoodLog,
    MealPlan,
    NutritionTarget,
    PantryItem,
    Recipe,
    User,
    UserAllergen,
    UserProfile,
    WeightLog,
)
from app.db.session import get_db
from app.modules.nutrition.engine import calculate_nutrition_targets
from app.modules.profile.schemas import (
    ProfileExportResponse,
    ProfilePatchRequest,
    ProfileResponse,
)

router = APIRouter(prefix="/profile", tags=["profile"])


def _get_or_create_profile(db: Session, user: User) -> UserProfile:
    profile = db.get(UserProfile, user.id)
    if profile is None:
        profile = UserProfile(user_id=user.id)
        db.add(profile)
        db.commit()
        db.refresh(profile)
    return profile


def _serialize_profile(db: Session, user: User, profile: UserProfile) -> ProfileResponse:
    ua_rows = db.scalars(
        select(UserAllergen)
        .where(UserAllergen.user_id == user.id)
        .options(selectinload(UserAllergen.allergen))
    ).all()
    allergen_codes = sorted(ua.allergen.code for ua in ua_rows if ua.allergen)
    return ProfileResponse(
        user_id=user.id,
        email=user.email,
        display_name=user.display_name,
        sex=profile.sex,
        age=profile.age,
        height_cm=profile.height_cm,
        weight_kg=profile.weight_kg,
        activity_level=profile.activity_level,
        goal=profile.goal,
        dietary_preferences=list(profile.dietary_preferences or []),
        excluded_ingredients=list(profile.excluded_ingredients or []),
        kitchen_equipment=list(profile.kitchen_equipment or []),
        allergens=allergen_codes,
        weekly_budget_php=profile.weekly_budget_php,
        meals_per_day=profile.meals_per_day,
        region=profile.region,
        updated_at=profile.updated_at,
    )


@router.get("", response_model=ProfileResponse)
def get_profile(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ProfileResponse:
    profile = _get_or_create_profile(db, current_user)
    return _serialize_profile(db, current_user, profile)


@router.patch("", response_model=ProfileResponse)
def patch_profile(
    payload: ProfilePatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ProfileResponse:
    profile = _get_or_create_profile(db, current_user)

    if payload.display_name is not None:
        current_user.display_name = payload.display_name

    nutrition_recalc_needed = False
    for field_name in (
        "sex",
        "age",
        "height_cm",
        "weight_kg",
        "activity_level",
        "goal",
    ):
        val = getattr(payload, field_name)
        if val is not None:
            setattr(profile, field_name, val)
            nutrition_recalc_needed = True

    for field_name in (
        "dietary_preferences",
        "excluded_ingredients",
        "kitchen_equipment",
        "weekly_budget_php",
        "meals_per_day",
        "region",
    ):
        val = getattr(payload, field_name)
        if val is not None:
            setattr(profile, field_name, val)

    if payload.allergen_codes is not None:
        existing_uas = db.scalars(
            select(UserAllergen).where(UserAllergen.user_id == current_user.id)
        ).all()
        for ua in existing_uas:
            db.delete(ua)
        db.flush()
        for code in dict.fromkeys(c.strip().lower() for c in payload.allergen_codes if c.strip()):
            allergen = db.scalar(select(Allergen).where(Allergen.code == code))
            if allergen is None:
                allergen = Allergen(code=code, name=code.replace("_", " ").title())
                db.add(allergen)
                db.flush()
            db.add(UserAllergen(user_id=current_user.id, allergen_id=allergen.id))

    if nutrition_recalc_needed:
        computed = calculate_nutrition_targets(
            sex=profile.sex or "male",
            weight_kg=profile.weight_kg or 70.0,
            height_cm=profile.height_cm or 170.0,
            age=profile.age or 28,
            activity_level=profile.activity_level or "moderately_active",
            goal=profile.goal or "maintain_weight",
        )
        old_targets = db.scalars(
            select(NutritionTarget).where(
                NutritionTarget.user_id == current_user.id,
                NutritionTarget.is_active.is_(True),
            )
        ).all()
        for t in old_targets:
            t.is_active = False
        db.add(
            NutritionTarget(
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
        )

    db.commit()
    db.refresh(profile)
    return _serialize_profile(db, current_user, profile)


@router.get("/export", response_model=ProfileExportResponse)
def export_profile_data(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> ProfileExportResponse:
    profile = _get_or_create_profile(db, current_user)
    targets = db.scalars(
        select(NutritionTarget).where(NutritionTarget.user_id == current_user.id)
    ).all()
    ua_rows = db.scalars(
        select(UserAllergen)
        .where(UserAllergen.user_id == current_user.id)
        .options(selectinload(UserAllergen.allergen))
    ).all()

    return ProfileExportResponse(
        exported_at=datetime.now(UTC),
        user={
            "id": current_user.id,
            "email": current_user.email,
            "display_name": current_user.display_name,
        },
        profile={
            "sex": profile.sex,
            "age": profile.age,
            "height_cm": profile.height_cm,
            "weight_kg": profile.weight_kg,
            "activity_level": profile.activity_level,
            "goal": profile.goal,
            "weekly_budget_php": str(profile.weekly_budget_php) if profile.weekly_budget_php is not None else None,
            "meals_per_day": profile.meals_per_day,
            "region": profile.region,
        },
        nutrition_targets=[
            {
                "daily_calories": t.daily_calories,
                "daily_protein_g": t.daily_protein_g,
                "daily_carbs_g": t.daily_carbs_g,
                "daily_fat_g": t.daily_fat_g,
                "is_active": t.is_active,
            }
            for t in targets
        ],
        allergens=[ua.allergen.code for ua in ua_rows if ua.allergen],
        meal_plans_count=db.scalar(
            select(func.count(MealPlan.id)).where(MealPlan.user_id == current_user.id)
        )
        or 0,
        food_logs_count=db.scalar(
            select(func.count(FoodLog.id)).where(FoodLog.user_id == current_user.id)
        )
        or 0,
        pantry_items_count=db.scalar(
            select(func.count(PantryItem.id)).where(PantryItem.user_id == current_user.id)
        )
        or 0,
        weight_logs_count=db.scalar(
            select(func.count(WeightLog.id)).where(WeightLog.user_id == current_user.id)
        )
        or 0,
        cookbook_recipes_count=db.scalar(
            select(func.count(Recipe.id)).where(Recipe.owner_user_id == current_user.id)
        )
        or 0,
    )


@router.delete("", status_code=204)
def delete_account(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> None:
    db.delete(current_user)
    db.commit()
