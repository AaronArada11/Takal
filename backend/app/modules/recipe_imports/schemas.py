from __future__ import annotations

from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field


class RecipeImportCreateRequest(BaseModel):
    source_url: str | None = Field(default=None, max_length=1000)
    raw_caption_text: str | None = Field(default=None, max_length=20000)


class ConfirmIngredientItem(BaseModel):
    ingredient_id: str
    quantity: float = Field(gt=0)
    unit: str = "g"
    grams: float | None = Field(default=None, gt=0)
    preparation_note: str | None = None


class RecipeImportConfirmRequest(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    filipino_title: str | None = None
    description: str | None = None
    cuisine: str = "Filipino"
    meal_types: list[str] = Field(default_factory=lambda: ["lunch", "dinner"])
    servings: float = Field(default=2.0, gt=0)
    prep_minutes: int = Field(default=15, ge=0)
    cook_minutes: int = Field(default=25, ge=0)
    storage_guidance: str | None = None
    reheating_guidance: str | None = None
    ingredients: list[ConfirmIngredientItem] = Field(min_length=1)
    steps: list[str] = Field(default_factory=list)


class RecipeImportJobResponse(BaseModel):
    id: str
    source_url: str | None = None
    source_platform: str
    status: str
    extracted_draft: dict[str, Any]
    field_confidence: dict[str, str]
    error_message: str | None = None
    confirmed_recipe_id: str | None = None
    created_at: datetime
    updated_at: datetime
