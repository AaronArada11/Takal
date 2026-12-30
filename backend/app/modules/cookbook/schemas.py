from __future__ import annotations

from datetime import datetime
from decimal import Decimal

from pydantic import BaseModel, Field


class CookbookIngredientInput(BaseModel):
    ingredient_id: str
    quantity: float = Field(gt=0)
    unit: str = "g"
    grams: float | None = Field(default=None, gt=0)
    preparation_note: str | None = None


class CookbookRecipeCreateRequest(BaseModel):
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
    ingredients: list[CookbookIngredientInput] = Field(min_length=1)
    steps: list[str] = Field(default_factory=list)


class CookbookRecipePatchRequest(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)
    description: str | None = None
    servings: float | None = Field(default=None, gt=0)
    prep_minutes: int | None = Field(default=None, ge=0)
    cook_minutes: int | None = Field(default=None, ge=0)
    storage_guidance: str | None = None
    reheating_guidance: str | None = None
    is_optimizer_eligible: bool | None = None


class CookbookRecipeSummary(BaseModel):
    id: str
    title: str
    filipino_title: str | None = None
    cuisine: str
    source_type: str
    servings: float
    calories_per_serving: float | None = None
    protein_g_per_serving: float | None = None
    estimated_cost_php_per_serving: Decimal | None = None
    is_optimizer_eligible: bool
    created_at: datetime


class CollectionCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    description: str | None = None
    recipe_ids: list[str] = Field(default_factory=list)


class CollectionPatchRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=120)
    description: str | None = None
    add_recipe_ids: list[str] = Field(default_factory=list)
    remove_recipe_ids: list[str] = Field(default_factory=list)


class CollectionResponse(BaseModel):
    id: str
    name: str
    description: str | None = None
    recipe_ids: list[str]
    created_at: datetime


class CookbookOverviewResponse(BaseModel):
    recipes: list[CookbookRecipeSummary]
    collections: list[CollectionResponse]
