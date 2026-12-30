from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
from typing import Any

from pydantic import BaseModel, Field


class GenerateMealPlanRequest(BaseModel):
    week_start_date: date | None = None
    weekly_budget_php: Decimal | None = Field(default=None, ge=0)
    strict_budget: bool = False
    meals_per_day: int | None = Field(default=None, ge=1, le=4)
    target_daily_calories: int | None = Field(default=None, gt=0)
    target_daily_protein_g: float | None = Field(default=None, gt=0)


class PlannedMealResponse(BaseModel):
    id: str
    recipe_id: str
    recipe_title: str
    slot: str
    portion_multiplier: float
    is_locked: bool
    is_leftover: bool
    calories: float
    protein_g: float
    carbs_g: float | None = None
    fat_g: float | None = None
    estimated_cost_php: Decimal


class MealPlanDayResponse(BaseModel):
    id: str
    day_index: int
    day_date: date
    total_calories: float
    total_protein_g: float
    meals: list[PlannedMealResponse]


class MealBatchResponse(BaseModel):
    id: str
    recipe_id: str
    cook_day_index: int
    total_servings: float


class MealPlanResponse(BaseModel):
    id: str
    week_start_date: date
    status: str
    weekly_budget_php: Decimal | None = None
    strict_budget: bool
    estimated_total_cost_php: Decimal
    target_daily_calories: int
    target_daily_protein_g: float
    grocery_list_id: str | None = None
    solver_metadata: dict[str, Any] = Field(default_factory=dict)
    days: list[MealPlanDayResponse]
    batches: list[MealBatchResponse]
    created_at: datetime


class SwapMealRequest(BaseModel):
    planned_meal_id: str
    new_recipe_id: str | None = None
    portion_multiplier: float | None = Field(default=None, gt=0, le=3.0)


class PatchPlannedMealRequest(BaseModel):
    is_locked: bool | None = None
    portion_multiplier: float | None = Field(default=None, gt=0, le=3.0)


class AddRecipeToPlanRequest(BaseModel):
    day_index: int = Field(ge=0, le=6)
    slot: str = "snack"
    recipe_id: str
    portion_multiplier: float = Field(default=1.0, gt=0, le=3.0)
    is_locked: bool = True
