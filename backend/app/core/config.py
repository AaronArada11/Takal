from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "Takal API"
    app_env: str = "development"
    api_v1_prefix: str = "/api/v1"

    database_url: str = "sqlite:///./takal_dev.db"

    supabase_jwt_secret: str = "dev-secret-change-in-production"
    supabase_jwt_audience: str = "authenticated"

    dev_auth_bypass: bool = True
    dev_default_user_id: str = "00000000-0000-0000-0000-000000000001"
    dev_default_user_email: str = "dev@takal.ph"

    llm_provider: str = "openai_compatible"
    llm_api_key: str = ""
    llm_base_url: str = "https://api.openai.com/v1"
    llm_model: str = "gpt-4o-mini"
    llm_timeout_seconds: float = 12.0
    llm_max_retries: int = 2

    import_max_response_bytes: int = 1_048_576
    import_timeout_seconds: float = 8.0


@lru_cache
def get_settings() -> Settings:
    return Settings()
