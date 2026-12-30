from __future__ import annotations

import uuid
from datetime import UTC, date, datetime
from decimal import Decimal

from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base


def _uuid() -> str:
    return str(uuid.uuid4())


def _utcnow() -> datetime:
    return datetime.now(UTC)


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    email: Mapped[str] = mapped_column(String(255), unique=True, nullable=False, index=True)
    display_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    profile: Mapped[UserProfile | None] = relationship(
        back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    nutrition_targets: Mapped[list[NutritionTarget]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    allergens: Mapped[list[UserAllergen]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    meal_plans: Mapped[list[MealPlan]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    food_logs: Mapped[list[FoodLog]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    pantry_items: Mapped[list[PantryItem]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    weight_logs: Mapped[list[WeightLog]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    import_jobs: Mapped[list[RecipeImportJob]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    collections: Mapped[list[RecipeCollection]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    favorites: Mapped[list[FavoriteRecipe]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )


class UserProfile(Base):
    __tablename__ = "user_profiles"
    __table_args__ = (
        CheckConstraint("age IS NULL OR (age >= 13 AND age <= 120)", name="ck_profile_age"),
        CheckConstraint(
            "height_cm IS NULL OR (height_cm > 0 AND height_cm <= 300)", name="ck_profile_height"
        ),
        CheckConstraint(
            "weight_kg IS NULL OR (weight_kg > 0 AND weight_kg <= 500)", name="ck_profile_weight"
        ),
        CheckConstraint(
            "weekly_budget_php IS NULL OR weekly_budget_php >= 0", name="ck_profile_budget"
        ),
        CheckConstraint("meals_per_day >= 1 AND meals_per_day <= 6", name="ck_profile_meals"),
    )

    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    sex: Mapped[str] = mapped_column(String(16), default="male")
    age: Mapped[int | None] = mapped_column(Integer, nullable=True, default=28)
    height_cm: Mapped[float | None] = mapped_column(Float, nullable=True, default=170.0)
    weight_kg: Mapped[float | None] = mapped_column(Float, nullable=True, default=70.0)
    activity_level: Mapped[str] = mapped_column(String(32), default="moderately_active")
    goal: Mapped[str] = mapped_column(String(32), default="maintain_weight")
    dietary_preferences: Mapped[list[str]] = mapped_column(JSON, default=list)
    excluded_ingredients: Mapped[list[str]] = mapped_column(JSON, default=list)
    kitchen_equipment: Mapped[list[str]] = mapped_column(
        JSON, default=lambda: ["stove", "rice_cooker", "pan", "pot"]
    )
    weekly_budget_php: Mapped[Decimal | None] = mapped_column(
        Numeric(10, 2), nullable=True, default=Decimal("2500.00")
    )
    meals_per_day: Mapped[int] = mapped_column(Integer, default=3)
    region: Mapped[str] = mapped_column(String(64), default="Metro Manila")
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    user: Mapped[User] = relationship(back_populates="profile")


class NutritionTarget(Base):
    __tablename__ = "nutrition_targets"
    __table_args__ = (
        CheckConstraint("daily_calories > 0", name="ck_target_calories_pos"),
        CheckConstraint("daily_protein_g > 0", name="ck_target_protein_pos"),
        CheckConstraint("daily_carbs_g >= 0", name="ck_target_carbs_nonneg"),
        CheckConstraint("daily_fat_g >= 0", name="ck_target_fat_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    bmr: Mapped[float] = mapped_column(Float, nullable=False)
    tdee: Mapped[float] = mapped_column(Float, nullable=False)
    daily_calories: Mapped[int] = mapped_column(Integer, nullable=False)
    daily_protein_g: Mapped[float] = mapped_column(Float, nullable=False)
    daily_carbs_g: Mapped[float] = mapped_column(Float, nullable=False)
    daily_fat_g: Mapped[float] = mapped_column(Float, nullable=False)
    protein_g_per_kg: Mapped[float | None] = mapped_column(Float, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User] = relationship(back_populates="nutrition_targets")


class Allergen(Base):
    __tablename__ = "allergens"

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)


class UserAllergen(Base):
    __tablename__ = "user_allergens"
    __table_args__ = (UniqueConstraint("user_id", "allergen_id", name="uq_user_allergen"),)

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    allergen_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("allergens.id", ondelete="CASCADE"), nullable=False
    )

    user: Mapped[User] = relationship(back_populates="allergens")
    allergen: Mapped[Allergen] = relationship()


class NutritionSource(Base):
    __tablename__ = "nutrition_sources"

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)


class Ingredient(Base):
    __tablename__ = "ingredients"
    __table_args__ = (
        CheckConstraint(
            "standard_package_g IS NULL OR standard_package_g > 0", name="ck_ing_pkg_pos"
        ),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    slug: Mapped[str] = mapped_column(String(100), unique=True, nullable=False, index=True)
    canonical_name: Mapped[str] = mapped_column(String(160), nullable=False, index=True)
    filipino_name: Mapped[str | None] = mapped_column(String(160), nullable=True)
    aliases: Mapped[list[str]] = mapped_column(JSON, default=list)
    category: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    canonical_unit: Mapped[str] = mapped_column(String(16), default="g")
    standard_package_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    standard_package_label: Mapped[str | None] = mapped_column(String(80), nullable=True)
    allergen_codes: Mapped[list[str]] = mapped_column(JSON, default=list)
    is_pantry_staple: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    nutrients: Mapped[list[IngredientNutrient]] = relationship(
        back_populates="ingredient", cascade="all, delete-orphan"
    )
    units: Mapped[list[IngredientUnit]] = relationship(
        back_populates="ingredient", cascade="all, delete-orphan"
    )
    prices: Mapped[list[IngredientPrice]] = relationship(
        back_populates="ingredient", cascade="all, delete-orphan"
    )


class IngredientNutrient(Base):
    __tablename__ = "ingredient_nutrients"
    __table_args__ = (
        CheckConstraint("calories_per_100g >= 0", name="ck_nut_cal_nonneg"),
        CheckConstraint("protein_g_per_100g >= 0", name="ck_nut_prot_nonneg"),
        CheckConstraint("carbs_g_per_100g IS NULL OR carbs_g_per_100g >= 0", name="ck_nut_carbs"),
        CheckConstraint("fat_g_per_100g IS NULL OR fat_g_per_100g >= 0", name="ck_nut_fat"),
        CheckConstraint("fiber_g_per_100g IS NULL OR fiber_g_per_100g >= 0", name="ck_nut_fiber"),
        CheckConstraint(
            "sodium_mg_per_100g IS NULL OR sodium_mg_per_100g >= 0", name="ck_nut_sodium"
        ),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    ingredient_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="CASCADE"), nullable=False, index=True
    )
    source_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("nutrition_sources.id", ondelete="RESTRICT"), nullable=False
    )
    source_ref_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    state: Mapped[str] = mapped_column(String(16), default="raw")  # raw | cooked
    # Nullable nutrients distinguish missing (None) from verified zero (0.0)
    calories_per_100g: Mapped[float] = mapped_column(Float, nullable=False)
    protein_g_per_100g: Mapped[float] = mapped_column(Float, nullable=False)
    carbs_g_per_100g: Mapped[float | None] = mapped_column(Float, nullable=True)
    fat_g_per_100g: Mapped[float | None] = mapped_column(Float, nullable=True)
    fiber_g_per_100g: Mapped[float | None] = mapped_column(Float, nullable=True)
    sodium_mg_per_100g: Mapped[float | None] = mapped_column(Float, nullable=True)
    provenance: Mapped[str] = mapped_column(String(64), default="USDA_FDC")

    ingredient: Mapped[Ingredient] = relationship(back_populates="nutrients")
    source: Mapped[NutritionSource] = relationship()


class IngredientUnit(Base):
    __tablename__ = "ingredient_units"
    __table_args__ = (
        UniqueConstraint("ingredient_id", "unit_name", name="uq_ingredient_unit"),
        CheckConstraint("grams_per_unit > 0", name="ck_unit_grams_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    ingredient_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="CASCADE"), nullable=False, index=True
    )
    unit_name: Mapped[str] = mapped_column(String(40), nullable=False)
    grams_per_unit: Mapped[float] = mapped_column(Float, nullable=False)
    is_local_unit: Mapped[bool] = mapped_column(Boolean, default=False)

    ingredient: Mapped[Ingredient] = relationship(back_populates="units")


class IngredientPrice(Base):
    __tablename__ = "ingredient_prices"
    __table_args__ = (
        CheckConstraint("price_php >= 0", name="ck_price_php_nonneg"),
        CheckConstraint("reference_grams > 0", name="ck_price_ref_grams_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    ingredient_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="CASCADE"), nullable=False, index=True
    )
    price_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    reference_grams: Mapped[float] = mapped_column(Float, nullable=False)
    region: Mapped[str] = mapped_column(String(64), default="Metro Manila")
    source: Mapped[str] = mapped_column(String(80), default="ILLUSTRATIVE_PH_ESTIMATE")
    is_estimated: Mapped[bool] = mapped_column(Boolean, default=True)
    observed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    ingredient: Mapped[Ingredient] = relationship(back_populates="prices")


class Recipe(Base):
    __tablename__ = "recipes"
    __table_args__ = (
        CheckConstraint("servings > 0", name="ck_recipe_servings_pos"),
        CheckConstraint("prep_minutes >= 0", name="ck_recipe_prep_nonneg"),
        CheckConstraint("cook_minutes >= 0", name="ck_recipe_cook_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    slug: Mapped[str] = mapped_column(String(120), unique=True, nullable=False, index=True)
    owner_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False, index=True)
    filipino_title: Mapped[str | None] = mapped_column(String(200), nullable=True)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    cuisine: Mapped[str] = mapped_column(String(64), default="Filipino")
    meal_types: Mapped[list[str]] = mapped_column(
        JSON, default=lambda: ["lunch", "dinner"]
    )  # breakfast, lunch, dinner, snack
    dietary_tags: Mapped[list[str]] = mapped_column(JSON, default=list)
    required_equipment: Mapped[list[str]] = mapped_column(JSON, default=lambda: ["stove", "pan"])
    prep_minutes: Mapped[int] = mapped_column(Integer, default=15)
    cook_minutes: Mapped[int] = mapped_column(Integer, default=25)
    servings: Mapped[float] = mapped_column(Float, default=2.0)
    is_batch_friendly: Mapped[bool] = mapped_column(Boolean, default=True)
    storage_guidance: Mapped[str | None] = mapped_column(Text, nullable=True)
    reheating_guidance: Mapped[str | None] = mapped_column(Text, nullable=True)
    source_type: Mapped[str] = mapped_column(
        String(32), default="verified_catalog"
    )  # verified_catalog | user_created | imported
    source_url: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    is_optimizer_eligible: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    calories_per_serving: Mapped[float | None] = mapped_column(Float, nullable=True)
    protein_g_per_serving: Mapped[float | None] = mapped_column(Float, nullable=True)
    carbs_g_per_serving: Mapped[float | None] = mapped_column(Float, nullable=True)
    fat_g_per_serving: Mapped[float | None] = mapped_column(Float, nullable=True)
    estimated_cost_php_per_serving: Mapped[Decimal | None] = mapped_column(
        Numeric(10, 2), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    ingredients: Mapped[list[RecipeIngredient]] = relationship(
        back_populates="recipe", cascade="all, delete-orphan"
    )
    steps: Mapped[list[RecipeStep]] = relationship(
        back_populates="recipe",
        order_by="RecipeStep.step_number",
        cascade="all, delete-orphan",
    )
    allergens: Mapped[list[RecipeAllergen]] = relationship(
        back_populates="recipe", cascade="all, delete-orphan"
    )
    versions: Mapped[list[RecipeVersion]] = relationship(
        back_populates="recipe", cascade="all, delete-orphan"
    )


class RecipeIngredient(Base):
    __tablename__ = "recipe_ingredients"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="ck_ri_qty_pos"),
        CheckConstraint("grams > 0", name="ck_ri_grams_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False, index=True
    )
    ingredient_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    quantity: Mapped[float] = mapped_column(Float, nullable=False)
    unit: Mapped[str] = mapped_column(String(40), nullable=False)
    grams: Mapped[float] = mapped_column(Float, nullable=False)
    preparation_note: Mapped[str | None] = mapped_column(String(160), nullable=True)
    is_optional: Mapped[bool] = mapped_column(Boolean, default=False)

    recipe: Mapped[Recipe] = relationship(back_populates="ingredients")
    ingredient: Mapped[Ingredient] = relationship()


class RecipeStep(Base):
    __tablename__ = "recipe_steps"
    __table_args__ = (
        UniqueConstraint("recipe_id", "step_number", name="uq_recipe_step_num"),
        CheckConstraint("step_number >= 1", name="ck_step_num_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False, index=True
    )
    step_number: Mapped[int] = mapped_column(Integer, nullable=False)
    instruction: Mapped[str] = mapped_column(Text, nullable=False)

    recipe: Mapped[Recipe] = relationship(back_populates="steps")


class RecipeAllergen(Base):
    __tablename__ = "recipe_allergens"
    __table_args__ = (UniqueConstraint("recipe_id", "allergen_id", name="uq_recipe_allergen"),)

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False, index=True
    )
    allergen_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("allergens.id", ondelete="CASCADE"), nullable=False
    )

    recipe: Mapped[Recipe] = relationship(back_populates="allergens")
    allergen: Mapped[Allergen] = relationship()


class RecipeVersion(Base):
    __tablename__ = "recipe_versions"
    __table_args__ = (UniqueConstraint("recipe_id", "version_number", name="uq_recipe_version"),)

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False, index=True
    )
    version_number: Mapped[int] = mapped_column(Integer, nullable=False)
    snapshot: Mapped[dict] = mapped_column(JSON, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    recipe: Mapped[Recipe] = relationship(back_populates="versions")


class MealPlan(Base):
    __tablename__ = "meal_plans"
    __table_args__ = (
        CheckConstraint(
            "weekly_budget_php IS NULL OR weekly_budget_php >= 0", name="ck_mp_budget_nonneg"
        ),
        CheckConstraint(
            "estimated_total_cost_php >= 0", name="ck_mp_est_cost_nonneg"
        ),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    week_start_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    status: Mapped[str] = mapped_column(String(32), default="active")
    weekly_budget_php: Mapped[Decimal | None] = mapped_column(Numeric(10, 2), nullable=True)
    strict_budget: Mapped[bool] = mapped_column(Boolean, default=False)
    estimated_total_cost_php: Mapped[Decimal] = mapped_column(
        Numeric(10, 2), default=Decimal("0.00")
    )
    target_daily_calories: Mapped[int] = mapped_column(Integer, default=2000)
    target_daily_protein_g: Mapped[float] = mapped_column(Float, default=120.0)
    solver_metadata: Mapped[dict] = mapped_column(JSON, default=dict)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    user: Mapped[User] = relationship(back_populates="meal_plans")
    days: Mapped[list[MealPlanDay]] = relationship(
        back_populates="meal_plan",
        order_by="MealPlanDay.day_index",
        cascade="all, delete-orphan",
    )
    batches: Mapped[list[MealBatch]] = relationship(
        back_populates="meal_plan", cascade="all, delete-orphan"
    )
    grocery_list: Mapped[GroceryList | None] = relationship(
        back_populates="meal_plan", uselist=False, cascade="all, delete-orphan"
    )


class MealPlanDay(Base):
    __tablename__ = "meal_plan_days"
    __table_args__ = (
        UniqueConstraint("meal_plan_id", "day_index", name="uq_mp_day_index"),
        CheckConstraint("day_index >= 0 AND day_index <= 6", name="ck_mp_day_range"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    meal_plan_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("meal_plans.id", ondelete="CASCADE"), nullable=False, index=True
    )
    day_index: Mapped[int] = mapped_column(Integer, nullable=False)  # 0=Mon..6=Sun
    day_date: Mapped[date] = mapped_column(Date, nullable=False)

    meal_plan: Mapped[MealPlan] = relationship(back_populates="days")
    meals: Mapped[list[PlannedMeal]] = relationship(
        back_populates="meal_plan_day", cascade="all, delete-orphan"
    )


class PlannedMeal(Base):
    __tablename__ = "planned_meals"
    __table_args__ = (
        CheckConstraint("portion_multiplier > 0", name="ck_pm_portion_pos"),
        CheckConstraint("calories >= 0", name="ck_pm_cal_nonneg"),
        CheckConstraint("protein_g >= 0", name="ck_pm_prot_nonneg"),
        CheckConstraint("estimated_cost_php >= 0", name="ck_pm_cost_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    meal_plan_day_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("meal_plan_days.id", ondelete="CASCADE"), nullable=False, index=True
    )
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="RESTRICT"), nullable=False
    )
    slot: Mapped[str] = mapped_column(String(24), nullable=False)  # breakfast/lunch/dinner/snack
    portion_multiplier: Mapped[float] = mapped_column(Float, default=1.0)
    is_locked: Mapped[bool] = mapped_column(Boolean, default=False)
    is_leftover: Mapped[bool] = mapped_column(Boolean, default=False)
    calories: Mapped[float] = mapped_column(Float, default=0.0)
    protein_g: Mapped[float] = mapped_column(Float, default=0.0)
    carbs_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    fat_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    estimated_cost_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=Decimal("0.00"))

    meal_plan_day: Mapped[MealPlanDay] = relationship(back_populates="meals")
    recipe: Mapped[Recipe] = relationship()
    batch_allocation: Mapped[BatchAllocation | None] = relationship(
        back_populates="planned_meal", uselist=False, cascade="all, delete-orphan"
    )


class MealBatch(Base):
    __tablename__ = "meal_batches"
    __table_args__ = (
        CheckConstraint("total_servings > 0", name="ck_batch_servings_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    meal_plan_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("meal_plans.id", ondelete="CASCADE"), nullable=False, index=True
    )
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="RESTRICT"), nullable=False
    )
    cook_day_index: Mapped[int] = mapped_column(Integer, nullable=False)
    total_servings: Mapped[float] = mapped_column(Float, nullable=False)

    meal_plan: Mapped[MealPlan] = relationship(back_populates="batches")
    recipe: Mapped[Recipe] = relationship()
    allocations: Mapped[list[BatchAllocation]] = relationship(
        back_populates="batch", cascade="all, delete-orphan"
    )


class BatchAllocation(Base):
    __tablename__ = "batch_allocations"
    __table_args__ = (
        CheckConstraint("servings_allocated > 0", name="ck_alloc_servings_pos"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    batch_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("meal_batches.id", ondelete="CASCADE"), nullable=False, index=True
    )
    planned_meal_id: Mapped[str] = mapped_column(
        String(64),
        ForeignKey("planned_meals.id", ondelete="CASCADE"),
        nullable=False,
        unique=True,
    )
    servings_allocated: Mapped[float] = mapped_column(Float, nullable=False)
    is_leftover: Mapped[bool] = mapped_column(Boolean, default=False)

    batch: Mapped[MealBatch] = relationship(back_populates="allocations")
    planned_meal: Mapped[PlannedMeal] = relationship(back_populates="batch_allocation")


class FoodLog(Base):
    __tablename__ = "food_logs"

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    log_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    slot: Mapped[str] = mapped_column(String(24), default="lunch")
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User] = relationship(back_populates="food_logs")
    items: Mapped[list[FoodLogItem]] = relationship(
        back_populates="food_log", cascade="all, delete-orphan"
    )


class FoodLogItem(Base):
    """Immutable nutritional snapshot of a logged food/recipe at log time."""

    __tablename__ = "food_log_items"
    __table_args__ = (
        CheckConstraint("quantity > 0", name="ck_fli_qty_pos"),
        CheckConstraint("calories >= 0", name="ck_fli_cal_nonneg"),
        CheckConstraint("protein_g >= 0", name="ck_fli_prot_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    food_log_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("food_logs.id", ondelete="CASCADE"), nullable=False, index=True
    )
    recipe_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="SET NULL"), nullable=True
    )
    ingredient_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="SET NULL"), nullable=True
    )
    planned_meal_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("planned_meals.id", ondelete="SET NULL"), nullable=True
    )
    label: Mapped[str] = mapped_column(String(200), nullable=False)
    quantity: Mapped[float] = mapped_column(Float, default=1.0)
    unit: Mapped[str] = mapped_column(String(40), default="serving")
    calories: Mapped[float] = mapped_column(Float, nullable=False)
    protein_g: Mapped[float] = mapped_column(Float, nullable=False)
    carbs_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    fat_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    fiber_g: Mapped[float | None] = mapped_column(Float, nullable=True)
    sodium_mg: Mapped[float | None] = mapped_column(Float, nullable=True)
    logged_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    food_log: Mapped[FoodLog] = relationship(back_populates="items")


class GroceryList(Base):
    __tablename__ = "grocery_lists"
    __table_args__ = (
        CheckConstraint("consumed_cost_php >= 0", name="ck_gl_consumed_nonneg"),
        CheckConstraint("checkout_cost_php >= 0", name="ck_gl_checkout_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    meal_plan_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("meal_plans.id", ondelete="CASCADE"), nullable=True, unique=True
    )
    title: Mapped[str] = mapped_column(String(160), default="Weekly Grocery List")
    consumed_cost_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=Decimal("0.00"))
    checkout_cost_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=Decimal("0.00"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    meal_plan: Mapped[MealPlan | None] = relationship(back_populates="grocery_list")
    items: Mapped[list[GroceryItem]] = relationship(
        back_populates="grocery_list", cascade="all, delete-orphan"
    )


class GroceryItem(Base):
    __tablename__ = "grocery_items"
    __table_args__ = (
        CheckConstraint("required_grams >= 0", name="ck_gi_req_nonneg"),
        CheckConstraint("pantry_deducted_grams >= 0", name="ck_gi_pantry_nonneg"),
        CheckConstraint("purchase_grams >= 0", name="ck_gi_purch_nonneg"),
        CheckConstraint("consumed_cost_php >= 0", name="ck_gi_consumed_nonneg"),
        CheckConstraint("checkout_cost_php >= 0", name="ck_gi_checkout_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    grocery_list_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("grocery_lists.id", ondelete="CASCADE"), nullable=False, index=True
    )
    ingredient_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="SET NULL"), nullable=True
    )
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    category: Mapped[str] = mapped_column(String(64), default="Pantry & Dry Goods")
    required_grams: Mapped[float] = mapped_column(Float, default=0.0)
    pantry_deducted_grams: Mapped[float] = mapped_column(Float, default=0.0)
    net_needed_grams: Mapped[float] = mapped_column(Float, default=0.0)
    purchase_grams: Mapped[float] = mapped_column(Float, default=0.0)
    expected_remainder_grams: Mapped[float] = mapped_column(Float, default=0.0)
    display_quantity: Mapped[str] = mapped_column(String(80), default="")
    unit: Mapped[str] = mapped_column(String(32), default="g")
    consumed_cost_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=Decimal("0.00"))
    checkout_cost_php: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=Decimal("0.00"))
    is_purchased: Mapped[bool] = mapped_column(Boolean, default=False)
    is_manual: Mapped[bool] = mapped_column(Boolean, default=False)

    grocery_list: Mapped[GroceryList] = relationship(back_populates="items")
    ingredient: Mapped[Ingredient | None] = relationship()


class PantryItem(Base):
    __tablename__ = "pantry_items"
    __table_args__ = (
        CheckConstraint("quantity_grams >= 0", name="ck_pantry_qty_nonneg"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    ingredient_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("ingredients.id", ondelete="SET NULL"), nullable=True, index=True
    )
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    quantity_grams: Mapped[float] = mapped_column(Float, nullable=False)
    unit: Mapped[str] = mapped_column(String(32), default="g")
    expires_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    user: Mapped[User] = relationship(back_populates="pantry_items")
    ingredient: Mapped[Ingredient | None] = relationship()


class WeightLog(Base):
    __tablename__ = "weight_logs"
    __table_args__ = (
        CheckConstraint("weight_kg > 0 AND weight_kg <= 500", name="ck_weight_log_range"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    logged_on: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    weight_kg: Mapped[float] = mapped_column(Float, nullable=False)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User] = relationship(back_populates="weight_logs")


class FavoriteRecipe(Base):
    __tablename__ = "favorite_recipes"
    __table_args__ = (UniqueConstraint("user_id", "recipe_id", name="uq_user_favorite_recipe"),)

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User] = relationship(back_populates="favorites")
    recipe: Mapped[Recipe] = relationship()


class RecipeImportJob(Base):
    __tablename__ = "recipe_import_jobs"

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    source_url: Mapped[str | None] = mapped_column(String(1000), nullable=True)
    source_platform: Mapped[str] = mapped_column(String(32), default="website")
    raw_caption_text: Mapped[str | None] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(
        String(32), default="pending_review"
    )  # pending_review | confirmed | failed
    extracted_draft: Mapped[dict] = mapped_column(JSON, default=dict)
    field_confidence: Mapped[dict] = mapped_column(JSON, default=dict)
    error_message: Mapped[str | None] = mapped_column(Text, nullable=True)
    confirmed_recipe_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=_utcnow, onupdate=_utcnow
    )

    user: Mapped[User] = relationship(back_populates="import_jobs")
    confirmed_recipe: Mapped[Recipe | None] = relationship()


class RecipeCollection(Base):
    __tablename__ = "recipe_collections"
    __table_args__ = (UniqueConstraint("user_id", "name", name="uq_user_collection_name"),)

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    user: Mapped[User] = relationship(back_populates="collections")
    items: Mapped[list[RecipeCollectionItem]] = relationship(
        back_populates="collection", cascade="all, delete-orphan"
    )


class RecipeCollectionItem(Base):
    __tablename__ = "recipe_collection_items"
    __table_args__ = (
        UniqueConstraint("collection_id", "recipe_id", name="uq_collection_recipe"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True, default=_uuid)
    collection_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipe_collections.id", ondelete="CASCADE"), nullable=False
    )
    recipe_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("recipes.id", ondelete="CASCADE"), nullable=False
    )
    added_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow)

    collection: Mapped[RecipeCollection] = relationship(back_populates="items")
    recipe: Mapped[Recipe] = relationship()
