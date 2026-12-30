from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, Field


class GroceryItemResponse(BaseModel):
    id: str
    ingredient_id: str | None = None
    name: str
    category: str
    required_grams: float
    pantry_deducted_grams: float
    net_needed_grams: float
    purchase_grams: float
    expected_remainder_grams: float
    display_quantity: str
    unit: str
    consumed_cost_php: Decimal
    checkout_cost_php: Decimal
    is_purchased: bool
    is_manual: bool


class GroceryListResponse(BaseModel):
    id: str
    meal_plan_id: str | None = None
    title: str
    consumed_cost_php: Decimal
    checkout_cost_php: Decimal
    items: list[GroceryItemResponse]
    updated_at: datetime


class GroceryItemPatchRequest(BaseModel):
    is_purchased: bool | None = None
    display_quantity: str | None = None
    purchase_grams: float | None = Field(default=None, ge=0)


class ManualGroceryItemCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    category: str = "Pantry & Dry Goods"
    display_quantity: str = "1 pack"
    purchase_grams: float = Field(default=100.0, ge=0)
    unit: str = "g"
    checkout_cost_php: Decimal = Field(default=Decimal("0.00"), ge=0)


class PantryItemCreateRequest(BaseModel):
    ingredient_id: str | None = None
    name: str = Field(min_length=1, max_length=160)
    quantity_grams: float = Field(ge=0)
    unit: str = "g"
    expires_on: date | None = None


class PantryItemPatchRequest(BaseModel):
    quantity_grams: float | None = Field(default=None, ge=0)
    unit: str | None = None
    expires_on: date | None = None


class PantryItemResponse(BaseModel):
    id: str
    ingredient_id: str | None = None
    name: str
    quantity_grams: float
    unit: str
    expires_on: date | None = None
    updated_at: datetime
