from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Any

from pydantic import BaseModel, Field


class ProfileResponse(BaseModel):
    user_id: str
    email: str
    display_name: str | None = None
    sex: str
    age: int | None = None
    height_cm: float | None = None
    weight_kg: float | None = None
    activity_level: str
    goal: str
    dietary_preferences: list[str]
    excluded_ingredients: list[str]
    kitchen_equipment: list[str]
    allergens: list[str]
    weekly_budget_php: Decimal | None = None
    meals_per_day: int
    region: str
    updated_at: datetime


class ProfilePatchRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=120)
    sex: str | None = None
    age: int | None = Field(default=None, ge=13, le=120)
    height_cm: float | None = Field(default=None, gt=0, le=300)
    weight_kg: float | None = Field(default=None, gt=0, le=500)
    activity_level: str | None = None
    goal: str | None = None
    dietary_preferences: list[str] | None = None
    excluded_ingredients: list[str] | None = None
    kitchen_equipment: list[str] | None = None
    allergen_codes: list[str] | None = None
    weekly_budget_php: Decimal | None = Field(default=None, ge=0)
    meals_per_day: int | None = Field(default=None, ge=1, le=6)
    region: str | None = None


class ProfileExportResponse(BaseModel):
    exported_at: datetime
    user: dict[str, Any]
    profile: dict[str, Any]
    nutrition_targets: list[dict[str, Any]]
    allergens: list[str]
    meal_plans_count: int
    food_logs_count: int
    pantry_items_count: int
    weight_logs_count: int
    cookbook_recipes_count: int
