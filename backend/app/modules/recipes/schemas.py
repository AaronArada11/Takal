from __future__ import annotations

from decimal import Decimal

from pydantic import BaseModel, Field


class IngredientNutrientOut(BaseModel):
    state: str
    calories_per_100g: float
    protein_g_per_100g: float
    carbs_g_per_100g: float | None = None
    fat_g_per_100g: float | None = None
    fiber_g_per_100g: float | None = None
    sodium_mg_per_100g: float | None = None
    provenance: str


class IngredientUnitOut(BaseModel):
    unit_name: str
    grams_per_unit: float
    is_local_unit: bool


class IngredientPriceOut(BaseModel):
    price_php: Decimal
    reference_grams: float
    region: str
    source: str
    is_estimated: bool


class IngredientResponse(BaseModel):
    id: str
    slug: str
    canonical_name: str
    filipino_name: str | None = None
    aliases: list[str]
    category: str
    canonical_unit: str
    standard_package_g: float | None = None
    standard_package_label: str | None = None
    allergen_codes: list[str]
    nutrients: list[IngredientNutrientOut] = Field(default_factory=list)
    units: list[IngredientUnitOut] = Field(default_factory=list)
    prices: list[IngredientPriceOut] = Field(default_factory=list)


class RecipeIngredientOut(BaseModel):
    ingredient_id: str
    canonical_name: str
    filipino_name: str | None = None
    quantity: float
    unit: str
    grams: float
    preparation_note: str | None = None


class RecipeStepOut(BaseModel):
    step_number: int
    instruction: str


class RecipeResponse(BaseModel):
    id: str
    slug: str
    title: str
    filipino_title: str | None = None
    description: str | None = None
    cuisine: str
    meal_types: list[str]
    prep_minutes: int
    cook_minutes: int
    servings: float
    is_batch_friendly: bool
    storage_guidance: str | None = None
    reheating_guidance: str | None = None
    source_type: str
    is_verified: bool
    is_optimizer_eligible: bool
    calories_per_serving: float | None = None
    protein_g_per_serving: float | None = None
    carbs_g_per_serving: float | None = None
    fat_g_per_serving: float | None = None
    estimated_cost_php_per_serving: Decimal | None = None
    allergen_codes: list[str] = Field(default_factory=list)
    ingredients: list[RecipeIngredientOut] = Field(default_factory=list)
    steps: list[RecipeStepOut] = Field(default_factory=list)


class RecipeCreateIngredientInput(BaseModel):
    ingredient_id: str
    quantity: float = Field(gt=0)
    unit: str = "g"
    grams: float | None = Field(default=None, gt=0)
    preparation_note: str | None = None


class RecipeCreateRequest(BaseModel):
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
    ingredients: list[RecipeCreateIngredientInput] = Field(min_length=1)
    steps: list[str] = Field(default_factory=list)
