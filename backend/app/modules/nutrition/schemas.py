from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field

SexType = Literal["male", "female"]
ActivityLevelType = Literal[
    "sedentary",
    "lightly_active",
    "moderately_active",
    "very_active",
    "extra_active",
]
GoalType = Literal["lose_weight", "maintain_weight", "gain_weight", "build_muscle"]


class NutritionCalculateRequest(BaseModel):
    sex: SexType
    weight_kg: float = Field(gt=0, le=500)
    height_cm: float = Field(gt=0, le=300)
    age: int = Field(ge=13, le=120)
    activity_level: ActivityLevelType
    goal: GoalType
    protein_g_per_kg: float | None = Field(default=None, ge=1.2, le=2.2)


class NutritionTargetUpdateRequest(BaseModel):
    daily_calories: int | None = Field(default=None, gt=0, le=10000)
    daily_protein_g: float | None = Field(default=None, gt=0, le=500)
    protein_g_per_kg: float | None = Field(default=None, ge=1.2, le=2.2)


class NutritionTargetResponse(BaseModel):
    id: str | None = None
    bmr: float
    tdee: float
    daily_calories: int
    daily_protein_g: float
    daily_carbs_g: float
    daily_fat_g: float
    protein_g_per_kg: float | None = None
    created_at: datetime | None = None
