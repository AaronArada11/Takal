# Takal — Deployment & Environment Guide

## 1. Environment Variables (`backend/.env`)

Never commit real secrets. Copy `backend/.env.example` to `backend/.env` for local development.

| Variable | Required in Prod | Default (Local) | Description |
| --- | --- | --- | --- |
| `DATABASE_URL` | Yes | `sqlite:///./takal_local.db` | PostgreSQL connection string (`postgresql+psycopg://...`) |
| `SUPABASE_JWT_SECRET` | Yes | `""` | Supabase JWT secret for verifying Bearer tokens |
| `DEV_AUTH_BYPASS` | Must be `false` | `true` | Allows `X-Dev-User-Id` header in local dev/CI only |
| `LLM_PROVIDER` | No | `none` | Optional provider (`openai_compatible` or `none` for deterministic fallback) |
| `LLM_API_KEY` | No | `""` | Server-side LLM API key (never exposed to iOS) |
| `LLM_BASE_URL` | No | `https://api.openai.com/v1` | OpenAI-compatible endpoint base URL |
| `LLM_MODEL` | No | `gpt-4o-mini` | Model name for structured JSON ranking/extraction |
| `CORS_ORIGINS` | Yes | `*` | Allowed origins in production |

## 2. Database Migrations & Seeding

Run Alembic migrations against your PostgreSQL / Supabase database before starting the API:

```bash
cd backend
uv run alembic upgrade head
uv run python -m scripts.seed_data
```

The seed script is idempotent and safe to re-run.

## 3. Container Deployment (Docker / AWS / Cloud Run / Fly.io)

Build and run the production container:

```bash
cd backend
docker build -t takal-api:latest .
docker run -p 8000:8000 --env-file .env takal-api:latest
```

Health check endpoint: `GET /api/v1/health`.

## 4. iOS Build & TestFlight Preparation

1. Open `ios/Takal.xcodeproj` in Xcode.
2. Select your Apple Developer Team in **Signing & Capabilities** for both `Takal` and `TakalShareExtension`.
3. Enable **App Groups** (`group.com.takal.shared`) and **Sign in with Apple** capabilities on your Apple Developer portal.
4. Configure the production API base URL in your Release build configuration (`TAKAL_API_BASE_URL`).
5. Archive via **Product → Archive** and upload to App Store Connect / TestFlight.

> **Note:** Signed release archives and TestFlight uploads require an active Apple Developer Program account and provisioning profiles and are not executed automatically in local CI.
