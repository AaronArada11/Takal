from __future__ import annotations

from datetime import date, datetime

from pydantic import BaseModel, Field


class WeightLogCreateRequest(BaseModel):
    logged_on: date | None = None
    weight_kg: float = Field(gt=0, le=500)
    notes: str | None = None


class WeightLogResponse(BaseModel):
    id: str
    logged_on: date
    weight_kg: float
    notes: str | None = None
    created_at: datetime


class DailyNutritionProgressPoint(BaseModel):
    log_date: date
    consumed_calories: float
    consumed_protein_g: float
    target_calories: int
    target_protein_g: float
    remaining_calories: float
    remaining_protein_g: float


class NutritionProgressResponse(BaseModel):
    days: int
    points: list[DailyNutritionProgressPoint]
