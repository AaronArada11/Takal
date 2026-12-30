from __future__ import annotations

from decimal import Decimal
from types import SimpleNamespace

import pytest
from hypothesis import given, settings
from hypothesis import strategies as st
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.models import GroceryItem, MealPlan, PantryItem, User
from app.modules.groceries.aggregator import (
    aggregate_meal_plan_needs,
    compute_purchase_rounding,
    sync_grocery_list_for_meal_plan,
)
from app.modules.optimization.service import generate_and_persist_meal_plan


def test_batch_leftover_deduplication_prevents_double_counting() -> None:
    chicken = SimpleNamespace(
        id="ing-chicken",
        canonical_name="Chicken Breast",
        category="Meat & Poultry",
        canonical_unit="g",
        standard_package_g=1000.0,
        standard_package_label="1 kg pack",
        prices=[SimpleNamespace(price_php=Decimal("235.00"), reference_grams=1000.0)],
    )
    recipe = SimpleNamespace(
        id="rec-adobo",
        servings=2.0,
        ingredients=[SimpleNamespace(ingredient_id="ing-chicken", grams=400.0, ingredient=chicken)],
    )
    # Two meals (1.0 serving cook + 1.0 serving leftover) allocated to one 2.0-serving batch
    m1 = SimpleNamespace(id="pm-1", recipe_id="rec-adobo", portion_multiplier=1.0, is_leftover=False)
    m2 = SimpleNamespace(id="pm-2", recipe_id="rec-adobo", portion_multiplier=1.0, is_leftover=True)
    batch = SimpleNamespace(
        recipe_id="rec-adobo",
        total_servings=2.0,
        allocations=[
            SimpleNamespace(planned_meal_id="pm-1", servings_allocated=1.0, is_leftover=False),
            SimpleNamespace(planned_meal_id="pm-2", servings_allocated=1.0, is_leftover=True),
        ],
    )

    needs = aggregate_meal_plan_needs(
        recipes_by_id={"rec-adobo": recipe},  # type: ignore[dict-item]
        batches=[batch],  # type: ignore[list-item]
        planned_meals=[m1, m2],  # type: ignore[list-item]
        pantry_by_ingredient_id={},
    )
    assert len(needs) == 1
    # Must be 400g (2.0 / 2.0 * 400g), NOT 800g!
    assert needs[0].required_grams == pytest.approx(400.0)


def test_pantry_deduction_and_package_rounding() -> None:
    # 1050g required - 200g pantry = 850g net -> rounds up to 1000g pack, 150g remainder
    pantry_ded, net, purchase, remainder, consumed_cost, checkout_cost, display = (
        compute_purchase_rounding(
            required_grams=1050.0,
            pantry_available_grams=200.0,
            standard_package_g=1000.0,
            price_php_per_gram=Decimal("0.20"),
            unit="g",
            package_label="1 kg pack",
        )
    )
    assert pantry_ded == 200.0
    assert net == 850.0
    assert purchase == 1000.0
    assert remainder == 150.0
    assert consumed_cost == Decimal("210.00")
    assert checkout_cost == Decimal("200.00")
    assert "1 kg pack" in display


def test_regeneration_preserves_manual_items_and_purchased_flags(db_session: Session) -> None:
    user = User(id="user-groc-1", email="groc@takal.ph")
    db_session.add(user)
    db_session.commit()

    plan: MealPlan = generate_and_persist_meal_plan(db_session, user=user)
    gl = sync_grocery_list_for_meal_plan(db_session, plan.id)
    db_session.commit()

    first_auto = next(i for i in gl.items if not i.is_manual)
    first_auto.is_purchased = True
    manual = GroceryItem(
        grocery_list_id=gl.id,
        name="Dishwashing Liquid",
        category="Pantry & Dry Goods",
        required_grams=250.0,
        net_needed_grams=250.0,
        purchase_grams=250.0,
        display_quantity="1 bottle",
        checkout_cost_php=Decimal("55.00"),
        is_manual=True,
    )
    db_session.add(manual)
    db_session.commit()

    # Add a pantry item and regenerate grocery list
    db_session.add(
        PantryItem(
            user_id=user.id,
            ingredient_id=first_auto.ingredient_id,
            name=first_auto.name,
            quantity_grams=50.0,
        )
    )
    db_session.commit()

    regenerated = sync_grocery_list_for_meal_plan(db_session, plan.id)
    db_session.commit()

    items = db_session.scalars(
        select(GroceryItem).where(GroceryItem.grocery_list_id == regenerated.id)
    ).all()
    assert any(i.is_manual and i.name == "Dishwashing Liquid" for i in items)
    matched_auto = next(i for i in items if i.ingredient_id == first_auto.ingredient_id)
    assert matched_auto.is_purchased is True
    assert matched_auto.pantry_deducted_grams > 0


@settings(max_examples=50)
@given(
    required=st.floats(min_value=0.0, max_value=5000.0, allow_nan=False, allow_infinity=False),
    pantry=st.floats(min_value=0.0, max_value=5000.0, allow_nan=False, allow_infinity=False),
    package_g=st.floats(min_value=50.0, max_value=2000.0, allow_nan=False, allow_infinity=False),
)
def test_property_purchase_rounding_invariants(
    required: float, pantry: float, package_g: float
) -> None:
    pantry_ded, net, purchase, remainder, consumed_cost, checkout_cost, _ = (
        compute_purchase_rounding(
            required_grams=required,
            pantry_available_grams=pantry,
            standard_package_g=package_g,
            price_php_per_gram=Decimal("0.15"),
        )
    )
    assert pantry_ded >= 0
    assert net >= 0
    assert purchase >= net - 0.02
    assert remainder == pytest.approx(max(0.0, purchase - net), abs=0.05)
    assert consumed_cost >= Decimal("0.00")
    assert checkout_cost >= Decimal("0.00")
