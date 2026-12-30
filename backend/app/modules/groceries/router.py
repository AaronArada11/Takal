from __future__ import annotations

from decimal import Decimal

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.errors import AppError
from app.core.security import assert_owner, get_current_user
from app.db.models import GroceryItem, GroceryList, Ingredient, MealPlan, PantryItem, User
from app.db.session import get_db
from app.modules.groceries.aggregator import normalize_category, sync_grocery_list_for_meal_plan
from app.modules.groceries.schemas import (
    GroceryItemPatchRequest,
    GroceryItemResponse,
    GroceryListResponse,
    ManualGroceryItemCreateRequest,
    PantryItemCreateRequest,
    PantryItemPatchRequest,
    PantryItemResponse,
)

router = APIRouter(tags=["groceries"])


def _serialize_grocery_list(gl: GroceryList) -> GroceryListResponse:
    return GroceryListResponse(
        id=gl.id,
        meal_plan_id=gl.meal_plan_id,
        title=gl.title,
        consumed_cost_php=gl.consumed_cost_php,
        checkout_cost_php=gl.checkout_cost_php,
        updated_at=gl.updated_at,
        items=[
            GroceryItemResponse(
                id=i.id,
                ingredient_id=i.ingredient_id,
                name=i.name,
                category=i.category,
                required_grams=i.required_grams,
                pantry_deducted_grams=i.pantry_deducted_grams,
                net_needed_grams=i.net_needed_grams,
                purchase_grams=i.purchase_grams,
                expected_remainder_grams=i.expected_remainder_grams,
                display_quantity=i.display_quantity,
                unit=i.unit,
                consumed_cost_php=i.consumed_cost_php,
                checkout_cost_php=i.checkout_cost_php,
                is_purchased=i.is_purchased,
                is_manual=i.is_manual,
            )
            for i in gl.items
        ],
    )


@router.get("/groceries", response_model=list[GroceryListResponse])
def list_groceries(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[GroceryListResponse]:
    lists = db.scalars(
        select(GroceryList)
        .where(GroceryList.user_id == current_user.id)
        .options(selectinload(GroceryList.items))
        .order_by(GroceryList.created_at.desc())
    ).all()
    return [_serialize_grocery_list(gl) for gl in lists]


@router.get("/groceries/{grocery_id}", response_model=GroceryListResponse)
def get_grocery_list(
    grocery_id: str,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> GroceryListResponse:
    gl = db.scalar(
        select(GroceryList)
        .where(GroceryList.id == grocery_id)
        .options(selectinload(GroceryList.items))
    )
    if gl is None:
        raise AppError("not_found", "Grocery list not found.", status_code=404)
    assert_owner(gl.user_id, current_user.id, "grocery list")
    return _serialize_grocery_list(gl)


@router.patch("/groceries/{grocery_id}/items/{item_id}", response_model=GroceryItemResponse)
def patch_grocery_item(
    grocery_id: str,
    item_id: str,
    payload: GroceryItemPatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> GroceryItemResponse:
    gl = db.get(GroceryList, grocery_id)
    if gl is None:
        raise AppError("not_found", "Grocery list not found.", status_code=404)
    assert_owner(gl.user_id, current_user.id, "grocery list")

    item = db.get(GroceryItem, item_id)
    if item is None or item.grocery_list_id != gl.id:
        raise AppError("not_found", "Grocery item not found.", status_code=404)

    if payload.is_purchased is not None:
        item.is_purchased = payload.is_purchased
    if payload.display_quantity is not None:
        item.display_quantity = payload.display_quantity
    if payload.purchase_grams is not None:
        item.purchase_grams = payload.purchase_grams

    db.commit()
    db.refresh(item)
    return GroceryItemResponse(
        id=item.id,
        ingredient_id=item.ingredient_id,
        name=item.name,
        category=item.category,
        required_grams=item.required_grams,
        pantry_deducted_grams=item.pantry_deducted_grams,
        net_needed_grams=item.net_needed_grams,
        purchase_grams=item.purchase_grams,
        expected_remainder_grams=item.expected_remainder_grams,
        display_quantity=item.display_quantity,
        unit=item.unit,
        consumed_cost_php=item.consumed_cost_php,
        checkout_cost_php=item.checkout_cost_php,
        is_purchased=item.is_purchased,
        is_manual=item.is_manual,
    )


@router.post("/groceries/{grocery_id}/items", response_model=GroceryItemResponse, status_code=201)
def add_manual_grocery_item(
    grocery_id: str,
    payload: ManualGroceryItemCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> GroceryItemResponse:
    gl = db.get(GroceryList, grocery_id)
    if gl is None:
        raise AppError("not_found", "Grocery list not found.", status_code=404)
    assert_owner(gl.user_id, current_user.id, "grocery list")

    item = GroceryItem(
        grocery_list_id=gl.id,
        name=payload.name,
        category=normalize_category(payload.category),
        required_grams=payload.purchase_grams,
        pantry_deducted_grams=0.0,
        net_needed_grams=payload.purchase_grams,
        purchase_grams=payload.purchase_grams,
        expected_remainder_grams=0.0,
        display_quantity=payload.display_quantity,
        unit=payload.unit,
        consumed_cost_php=Decimal("0.00"),
        checkout_cost_php=payload.checkout_cost_php,
        is_purchased=False,
        is_manual=True,
    )
    db.add(item)
    gl.checkout_cost_php = (gl.checkout_cost_php + payload.checkout_cost_php).quantize(
        Decimal("0.01")
    )
    db.commit()
    db.refresh(item)
    return GroceryItemResponse(
        id=item.id,
        ingredient_id=item.ingredient_id,
        name=item.name,
        category=item.category,
        required_grams=item.required_grams,
        pantry_deducted_grams=item.pantry_deducted_grams,
        net_needed_grams=item.net_needed_grams,
        purchase_grams=item.purchase_grams,
        expected_remainder_grams=item.expected_remainder_grams,
        display_quantity=item.display_quantity,
        unit=item.unit,
        consumed_cost_php=item.consumed_cost_php,
        checkout_cost_php=item.checkout_cost_php,
        is_purchased=item.is_purchased,
        is_manual=item.is_manual,
    )


def _resync_latest_grocery_list(db: Session, user_id: str) -> None:
    latest_plan = db.scalar(
        select(MealPlan)
        .where(MealPlan.user_id == user_id)
        .order_by(MealPlan.created_at.desc())
    )
    if latest_plan is not None:
        sync_grocery_list_for_meal_plan(db, latest_plan.id)


@router.get("/pantry", response_model=list[PantryItemResponse])
def list_pantry(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> list[PantryItemResponse]:
    rows = db.scalars(
        select(PantryItem)
        .where(PantryItem.user_id == current_user.id)
        .order_by(PantryItem.name.asc())
    ).all()
    return [
        PantryItemResponse(
            id=r.id,
            ingredient_id=r.ingredient_id,
            name=r.name,
            quantity_grams=r.quantity_grams,
            unit=r.unit,
            expires_on=r.expires_on,
            updated_at=r.updated_at,
        )
        for r in rows
    ]


@router.post("/pantry", response_model=PantryItemResponse, status_code=201)
def add_pantry_item(
    payload: PantryItemCreateRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> PantryItemResponse:
    ing_id = payload.ingredient_id
    if ing_id is not None and db.get(Ingredient, ing_id) is None:
        raise AppError("not_found", "Referenced ingredient not found.", status_code=404)

    item = PantryItem(
        user_id=current_user.id,
        ingredient_id=ing_id,
        name=payload.name,
        quantity_grams=payload.quantity_grams,
        unit=payload.unit,
        expires_on=payload.expires_on,
    )
    db.add(item)
    db.flush()
    _resync_latest_grocery_list(db, current_user.id)
    db.commit()
    db.refresh(item)
    return PantryItemResponse(
        id=item.id,
        ingredient_id=item.ingredient_id,
        name=item.name,
        quantity_grams=item.quantity_grams,
        unit=item.unit,
        expires_on=item.expires_on,
        updated_at=item.updated_at,
    )


@router.patch("/pantry/{pantry_id}", response_model=PantryItemResponse)
def patch_pantry_item(
    pantry_id: str,
    payload: PantryItemPatchRequest,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
) -> PantryItemResponse:
    item = db.get(PantryItem, pantry_id)
    if item is None:
        raise AppError("not_found", "Pantry item not found.", status_code=404)
    assert_owner(item.user_id, current_user.id, "pantry item")

    if payload.quantity_grams is not None:
        item.quantity_grams = payload.quantity_grams
    if payload.unit is not None:
        item.unit = payload.unit
    if payload.expires_on is not None:
        item.expires_on = payload.expires_on

    db.flush()
    _resync_latest_grocery_list(db, current_user.id)
    db.commit()
    db.refresh(item)
    return PantryItemResponse(
        id=item.id,
        ingredient_id=item.ingredient_id,
        name=item.name,
        quantity_grams=item.quantity_grams,
        unit=item.unit,
        expires_on=item.expires_on,
        updated_at=item.updated_at,
    )
