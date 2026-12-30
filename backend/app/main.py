from __future__ import annotations

from fastapi import APIRouter, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import get_settings
from app.core.errors import register_error_handlers
from app.modules.cookbook.router import router as cookbook_router
from app.modules.food_logs.router import router as food_logs_router
from app.modules.groceries.router import router as groceries_router
from app.modules.nutrition.router import router as nutrition_router
from app.modules.optimization.router import router as optimization_router
from app.modules.profile.router import router as profile_router
from app.modules.progress.router import router as progress_router
from app.modules.recipe_imports.router import router as recipe_imports_router
from app.modules.recipes.router import router as recipes_router


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(
        title=settings.app_name,
        version="0.1.0",
        description="Takal — Filipino-first intelligent meal planner, nutrition tracker, smart grocery list, and personal cookbook.",
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_error_handlers(app)

    api_v1 = APIRouter(prefix=settings.api_v1_prefix)

    @api_v1.get("/health", tags=["health"])
    def health_v1() -> dict[str, str]:
        return {"status": "ok", "service": "takal-backend"}

    api_v1.include_router(profile_router)
    api_v1.include_router(nutrition_router)
    api_v1.include_router(recipes_router)
    api_v1.include_router(optimization_router)
    api_v1.include_router(food_logs_router)
    api_v1.include_router(groceries_router)
    api_v1.include_router(progress_router)
    api_v1.include_router(recipe_imports_router)
    api_v1.include_router(cookbook_router)

    app.include_router(api_v1)

    @app.get("/health", tags=["health"])
    def health_root() -> dict[str, str]:
        return {"status": "ok", "service": "takal-backend"}

    return app


app = create_app()
