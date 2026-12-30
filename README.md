# Takal

**Filipino-First Intelligent Meal Planner, Nutrition Tracker & Personal Cookbook**

> *Know what to eat, how much to eat, and what to buy, every single week.*

## Overview

Takal combines a native **iOS SwiftUI application** (`ios/`) with a **FastAPI + OR-Tools CP-SAT backend** (`backend/`) designed around Filipino cuisine, local measurements (`tasa`, `sandok`, `piraso`, `kutsara`, `kutsarita`), and Philippine peso (`₱`) weekly grocery budgets.

### Core Capabilities (MVP)
- **Deterministic Nutrition Engine**: Mifflin-St Jeor BMR, TDEE activity multipliers, safe adult calorie floors, customizable protein targets (g/day or g/kg), and shared backend/iOS calculation parity (`shared/nutrition_parity_fixtures.json`).
- **Hybrid AI + OR-Tools Weekly Meal Planner**: 7-day Monday–Sunday planning optimizing calories, protein, PHP weekly budget, meal variety, ingredient reuse, batch cooking/leftovers, and locked meals—with automatic deterministic fallback when no LLM provider is configured.
- **Filipino-First Food & Recipe Database**: Verified USDA-referenced Filipino staples (Chicken Adobo, Sinigang na Baboy/Bangus, Tinolang Manok, Tortang Talong, Ginisang Munggo, Pinakbet, Bistek Tagalog, Tapsilog, Tuna Pandesal, Ginisang Sardinas, Tokwa't Baboy, Arroz Caldo, and everyday international options) with Filipino/English ingredient aliases (`bawang`/`garlic`, `sibuyas`/`onion`, `manok`/`chicken`, `toyo`/`soy sauce`).
- **Daily Dashboard & Food Tracker**: Clear separation of planned vs. consumed nutrition, one-tap logging, custom/carinderia meal estimates, and immutable historical nutrition snapshots.
- **Smart Grocery List & Lightweight Pantry**: Aggregated weekly ingredients, leftover deduplication, pantry deductions, practical purchase rounding (e.g. `850 g needed · Buy 1 kg`), PHP budget tracking, and native iOS Share Sheet export.
- **Social Media & Web Recipe Import + Personal Cookbook**: Native iOS Share Extension (`TakalShareExtension`) via App Groups, SSRF-hardened URL fetcher, Schema.org JSON-LD parser, prompt-injection-safe LLM extraction fallback, field-level confidence review, and personal collections.
- **Cooking Mode**: Step-by-step large instructions, scaled ingredient checklist, built-in countdown timers, screen wake-lock, and post-cook portion logging.

## Brand Color Palette

| Token | Hex | Role |
| --- | --- | --- |
| **Malunggay** | `#315C45` | Primary brand accent (Light Mode CTA, rings) |
| **Pandan** | `#A8BD98` | Secondary botanical green (Dark Mode accent, protein pills) |
| **Rice** | `#F7F4EB` | Warm neutral Light Mode canvas / Dark Mode primary text |
| **Turmeric** | `#D9A441` / `#7D570B` | Warm budget/energy highlight (WCAG-adjusted text token on Rice) |
| **Charcoal** | `#252C27` / `#181D1A` | Primary Light Mode ink / Dark Mode surface |

## Repository Structure

```text
Takal/
├── backend/              # FastAPI modular monolith, SQLAlchemy 2.0, Alembic, OR-Tools CP-SAT, Pytest
├── ios/                  # Native Swift 6 / SwiftUI Xcode project (Takal, TakalShareExtension, Tests)
├── shared/               # Cross-platform nutrition parity fixtures
├── docs/                 # Architecture (Mermaid), Deployment, Privacy & Security
└── .github/workflows/    # CI workflows for Backend and iOS
```

## Quick Start

### 1. Backend (Local Development)

Requires `uv` (Python 3.12+ managed automatically) and optionally Docker for PostgreSQL.

```bash
cd backend
cp .env.example .env
uv sync
uv run pytest -v
uv run ruff check app tests scripts
uv run uvicorn app.main:app --reload
```

Or run with Docker Compose (FastAPI + PostgreSQL 16):

```bash
cd backend
docker compose up --build
```

Interactive OpenAPI docs are available at `http://localhost:8000/docs`.

### 2. Native iOS App

Requires Xcode 16+ / Xcode 26+ (iOS 18.0+ Simulator). Zero third-party Swift packages.

```bash
cd ios
open Takal.xcodeproj
```

Or run unit & UI tests from the command line:

```bash
cd ios
xcodebuild test \
  -project Takal.xcodeproj \
  -scheme Takal \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO
```

## Documentation

- [Architecture & Mermaid Diagrams](docs/ARCHITECTURE.md)
- [Deployment & Environment Guide](docs/DEPLOYMENT.md)
- [Privacy, Safety & Security](docs/PRIVACY.md)
