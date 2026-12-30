from __future__ import annotations

from datetime import date

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from scripts.seed_data import seed_database


def test_seed_data_is_idempotent(db_session: Session) -> None:
    summary = seed_database(db_session)
    assert summary["created_ingredients"] == 0
    assert summary["created_recipes"] == 0
    assert summary["total_ingredients"] >= 40
    assert summary["total_recipes"] >= 25


def test_full_api_end_to_end_journey(client: TestClient) -> None:
    # 1. Health check
    health = client.get("/api/v1/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"

    # 2. Update profile & verify deterministic nutrition targets
    patch_prof = client.patch(
        "/api/v1/profile",
        json={
            "display_name": "Aaron",
            "sex": "male",
            "age": 28,
            "height_cm": 170.0,
            "weight_kg": 70.0,
            "activity_level": "moderately_active",
            "goal": "lose_weight",
            "weekly_budget_php": "2400.00",
            "meals_per_day": 3,
            "allergen_codes": ["peanut"],
        },
    )
    assert patch_prof.status_code == 200
    assert patch_prof.json()["allergens"] == ["peanut"]

    targets_resp = client.get("/api/v1/nutrition/targets")
    assert targets_resp.status_code == 200
    targets = targets_resp.json()
    assert targets["bmr"] == 1627.5
    assert targets["daily_calories"] == 2123

    # 3. Generate 7-day meal plan
    gen_resp = client.post(
        "/api/v1/meal-plans/generate",
        json={
            "week_start_date": "2026-12-28",
            "weekly_budget_php": "2400.00",
            "strict_budget": False,
        },
    )
    assert gen_resp.status_code == 201
    plan = gen_resp.json()
    assert len(plan["days"]) == 7
    assert plan["grocery_list_id"] is not None

    first_meal = plan["days"][0]["meals"][0]
    grocery_before = client.get(f"/api/v1/groceries/{plan['grocery_list_id']}").json()
    assert len(grocery_before["items"]) > 0

    # 4. Swap meal and verify grocery list recalculates
    swap_resp = client.post(
        f"/api/v1/meal-plans/{plan['id']}/swap-meal",
        json={"planned_meal_id": first_meal["id"]},
    )
    assert swap_resp.status_code == 200
    swapped_plan = swap_resp.json()
    assert swapped_plan["days"][0]["meals"][0]["recipe_id"] != first_meal["recipe_id"]

    grocery_after = client.get(f"/api/v1/groceries/{plan['grocery_list_id']}").json()
    assert len(grocery_after["items"]) > 0

    # 5. Log a meal and verify remaining calories/protein update
    today_iso = date.today().isoformat()
    log_resp = client.post(
        "/api/v1/food-logs",
        json={
            "log_date": today_iso,
            "slot": "lunch",
            "items": [
                {
                    "planned_meal_id": swapped_plan["days"][0]["meals"][1]["id"],
                    "quantity": 1.0,
                    "unit": "serving",
                }
            ],
        },
    )
    assert log_resp.status_code == 201
    logged = log_resp.json()
    assert logged["total_calories"] > 0

    balance_resp = client.get(f"/api/v1/food-logs?log_date={today_iso}")
    assert balance_resp.status_code == 200
    balance = balance_resp.json()
    assert balance["consumed_calories"] == logged["total_calories"]
    assert balance["remaining_calories"] == round(
        targets["daily_calories"] - logged["total_calories"], 2
    )

    # 6. Import recipe from TikTok caption, confirm it, and verify in personal cookbook
    import_resp = client.post(
        "/api/v1/recipe-imports",
        json={
            "source_url": "https://www.tiktok.com/@pinoyfit/video/998877",
            "raw_caption_text": (
                "High-Protein Garlic Chicken\n"
                "Serves: 2\n"
                "Ingredients:\n"
                "- 300 g manok\n"
                "- 4 cloves bawang\n"
                "- 2 tbsp toyo\n"
                "Steps:\n"
                "1. Saute bawang and manok.\n"
                "2. Glaze with toyo."
            ),
        },
    )
    assert import_resp.status_code == 201
    job = import_resp.json()
    assert job["source_platform"] == "tiktok"
    resolved_ings = [i for i in job["extracted_draft"]["ingredients"] if i["ingredient_id"]]
    assert len(resolved_ings) >= 2

    confirm_resp = client.post(
        f"/api/v1/recipe-imports/{job['id']}/confirm",
        json={
            "title": "High-Protein Garlic Chicken",
            "servings": 2.0,
            "ingredients": [
                {
                    "ingredient_id": i["ingredient_id"],
                    "quantity": i["quantity"],
                    "unit": i["unit"],
                    "grams": i["grams"],
                }
                for i in resolved_ings
            ],
            "steps": job["extracted_draft"]["steps"],
        },
    )
    assert confirm_resp.status_code == 200
    confirmed_job = confirm_resp.json()
    assert confirmed_job["status"] == "confirmed"
    confirmed_recipe_id = confirmed_job["confirmed_recipe_id"]
    assert confirmed_recipe_id is not None

    # Create cookbook collection and verify owner isolation
    col_resp = client.post(
        "/api/v1/cookbook/collections",
        json={"name": "TikTok High-Protein", "recipe_ids": [confirmed_recipe_id]},
    )
    assert col_resp.status_code == 201
    col_id = col_resp.json()["id"]

    other_user_headers = {"X-Dev-User-Id": "00000000-0000-0000-0000-000000000099"}
    forbidden_patch = client.patch(
        f"/api/v1/cookbook/collections/{col_id}",
        headers=other_user_headers,
        json={"name": "Hijacked"},
    )
    assert forbidden_patch.status_code == 403

    cookbook_resp = client.get("/api/v1/cookbook")
    assert cookbook_resp.status_code == 200
    assert any(r["id"] == confirmed_recipe_id for r in cookbook_resp.json()["recipes"])

    # 7. Weight & nutrition progress + profile export
    w_resp = client.post("/api/v1/progress/weight", json={"weight_kg": 69.5})
    assert w_resp.status_code == 201
    prog_resp = client.get("/api/v1/progress/nutrition?days=7")
    assert prog_resp.status_code == 200
    assert len(prog_resp.json()["points"]) == 7

    export_resp = client.get("/api/v1/profile/export")
    assert export_resp.status_code == 200
    export_data = export_resp.json()
    assert export_data["meal_plans_count"] >= 1
    assert export_data["food_logs_count"] >= 1
    assert export_data["cookbook_recipes_count"] >= 1
