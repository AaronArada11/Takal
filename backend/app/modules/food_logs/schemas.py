from __future__ import annotations

from datetime import date, datetime

from pydantic import BaseModel, Field


class FoodLogItemCreateRequest(BaseModel):
    recipe_id: str | None = None
    ingredient_id: str | None = None
    planned_meal_id: str | None = None
    label: str | None = Field(default=None, max_length=200)
    quantity: float = Field(default=1.0, gt=0)
    unit: str = "serving"
    calories: float | None = Field(default=None, ge=0)
    protein_g: float | None = Field(default=None, ge=0)
    carbs_g: float | None = Field(default=None, ge=0)
    fat_g: float | None = Field(default=None, ge=0)


class FoodLogCreateRequest(BaseModel):
    log_date: date | None = None
    slot: str = "lunch"
    notes: str | None = None
    items: list[FoodLogItemCreateRequest] = Field(min_length=1)


class FoodLogPatchRequest(BaseModel):
    slot: str | None = None
    notes: str | None = None


class FoodLogItemResponse(BaseModel):
    id: str
    recipe_id: str | None = None
    ingredient_id: str | None = None
    planned_meal_id: str | None = None
    label: str
    quantity: float
    unit: str
    calories: float
    protein_g: float
    carbs_g: float | None = None
    fat_g: float | None = None
    logged_at: datetime


class FoodLogResponse(BaseModel):
    id: str
    log_date: date
    slot: str
    notes: str | None = None
    total_calories: float
    total_protein_g: float
    items: list[FoodLogItemResponse]
    created_at: datetime


class DailyBalanceSummary(BaseModel):
    log_date: date
    target_calories: float
    target_protein_g: float
    consumed_calories: float
    consumed_protein_g: float
    remaining_calories: float
    remaining_protein_g: float
    logs: list[FoodLogResponse]
