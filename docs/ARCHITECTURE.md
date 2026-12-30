# Takal — System Architecture

> **Core philosophy:** *Know what to eat, how much to eat, and what to buy, every single week.*

## 1. System Overview

Takal is a Filipino-first meal planning, nutrition tracking, and personal cookbook platform composed of:
- **Native iOS App (`ios/Takal`)**: Swift 6, SwiftUI, SwiftData, Swift Charts, Keychain Services, offline-first persistence, and a native **Share Extension (`ios/TakalShareExtension`)** communicating via App Groups.
- **Modular Monolith Backend (`backend/`)**: FastAPI, Pydantic v2, SQLAlchemy 2.0, PostgreSQL (Supabase-hosted in production), Alembic migrations, deterministic nutrition engine, Google OR-Tools CP-SAT meal optimizer, provider-independent LLM adapter, grocery aggregator, and SSRF-hardened recipe import pipeline.

```mermaid
flowchart TB
    subgraph iOS["Native iOS App (Swift 6 / SwiftUI / SwiftData)"]
        Tabs["5-Tab Navigation: Today | Planner | Log | Grocery | You"]
        LocalDB["SwiftData Offline Store + Sync Queue"]
        LocalNut["Local Nutrition Parity Engine"]
        Keychain["Keychain Session Store"]
        ShareExt["iOS Share Extension (App Groups)"]
        ShareExt -->|"Shared URL / Caption"| Tabs
        Tabs <--> LocalDB
        Tabs --> LocalNut
        Tabs --> Keychain
    end

    subgraph Backend["FastAPI Modular Monolith (/api/v1)"]
        API["REST Routers + Auth Middleware"]
        NutEngine["Deterministic Nutrition Engine"]
        OptEngine["Hybrid Meal Planner (LLM Assist + OR-Tools CP-SAT)"]
        GrocEngine["Smart Grocery Aggregator + Pantry Deduction"]
        ImportPipe["Recipe Import Pipeline (JSON-LD + SSRF Guard + Prompt-Safe LLM)"]
        Cookbook["Personal Cookbook & Collections"]
        API --> NutEngine
        API --> OptEngine
        API --> GrocEngine
        API --> ImportPipe
        API --> Cookbook
        OptEngine --> NutEngine
        ImportPipe --> NutEngine
    end

    subgraph External["External Services"]
        SupabaseAuth["Supabase Auth (JWT / Sign in with Apple)"]
        Postgres[("PostgreSQL (Supabase / Docker)")]
        LLM["Provider-Independent LLM (Optional w/ Deterministic Fallback)"]
    end

    iOS <-->|"HTTPS JSON + Idempotency Keys"| API
    API --> SupabaseAuth
    Backend <--> Postgres
    OptEngine -.->|"Structured JSON (Optional)"| LLM
    ImportPipe -.->|"Untrusted Text Extraction"| LLM
```

## 2. Database Relationships

Normalized PostgreSQL schema with strict foreign keys, check constraints, numeric monetary precision (`NUMERIC(10, 2)`), immutable food-log nutrition snapshots, and recipe provenance/versioning.

```mermaid
erDiagram
    users ||--|| user_profiles : has
    users ||--o{ nutrition_targets : configures
    users ||--o{ user_allergens : declares
    allergens ||--o{ user_allergens : referenced_by
    nutrition_sources ||--o{ ingredient_nutrients : provides
    ingredients ||--o{ ingredient_nutrients : has
    ingredients ||--o{ ingredient_units : converts
    ingredients ||--o{ ingredient_prices : priced_by
    recipes ||--o{ recipe_ingredients : contains
    ingredients ||--o{ recipe_ingredients : used_in
    recipes ||--o{ recipe_steps : instructs
    recipes ||--o{ recipe_allergens : tagged_with
    recipes ||--o{ recipe_versions : snapshots
    users ||--o{ meal_plans : owns
    meal_plans ||--o{ meal_plan_days : schedules
    meal_plan_days ||--o{ planned_meals : assigns
    recipes ||--o{ planned_meals : references
    meal_plans ||--o{ meal_batches : prepares
    meal_batches ||--o{ batch_allocations : allocates
    users ||--o{ food_logs : records
    food_logs ||--o{ food_log_items : contains
    meal_plans ||--o| grocery_lists : generates
    grocery_lists ||--o{ grocery_items : lists
    users ||--o{ pantry_items : stocks
    users ||--o{ weight_logs : tracks
    users ||--o{ recipe_import_jobs : submits
    users ||--o{ recipe_collections : organizes
    recipe_collections ||--o{ recipe_collection_items : groups
```

## 3. Hybrid AI Meal Planning Pipeline

```mermaid
flowchart TD
    Profile["User Profile + Allergens + PHP Weekly Budget + Locked Meals"]
    Targets["Deterministic Nutrition Engine (Mifflin-St Jeor + TDEE + Protein Target)"]
    Filter["Hard Filter: Allergens, Dietary Exclusions, Kitchen Equipment, Verified Recipes"]
    Rank["Optional LLM Candidate Ranking (Structured JSON, No PII, Timeout + Fallback)"]
    Solver["OR-Tools CP-SAT Solver (Calories, Protein, Budget, Variety, Reuse, Batch Leftovers)"]
    Feasible{"Feasible?"}
    Validate["Deterministic Nutrition & Constraint Verification"]
    Plan["Persist 7-Day Meal Plan + Batch Allocations"]
    Grocery["Aggregate Grocery List - Pantry Deduction + Purchase Rounding"]
    Infeasible["Return Conflict Explanation + Limiting Factor + Closest Alternative"]

    Profile --> Targets --> Filter --> Rank --> Solver --> Feasible
    Feasible -- "Yes" --> Validate --> Plan --> Grocery
    Feasible -- "No" --> Infeasible
```

## 4. Offline-First Synchronization Flow

```mermaid
sequenceDiagram
    participant User
    participant SwiftUI as iOS Views
    participant SwiftData as SwiftData Local Store
    participant Queue as Sync Queue (Idempotency Key)
    participant API as FastAPI Backend

    User->>SwiftUI: Log meal / toggle grocery item / edit pantry
    SwiftUI->>SwiftData: Immediate local write (optimistic UI)
    SwiftUI->>Queue: Enqueue idempotent mutation
    alt Online
        Queue->>API: Send mutation with X-Idempotency-Key
        API-->>Queue: 200/201 Confirmed state
        Queue->>SwiftData: Mark synced & reconcile server timestamps
    else Offline
        Queue-->>SwiftUI: Surface subtle "Saved locally — pending sync" badge
        Note over Queue: Automatically flushes with exponential backoff when connectivity returns
    end
```

## 5. REST API v1 Contract (`/api/v1`)

| Domain | Endpoints |
| --- | --- |
| Health | `GET /health` |
| Profile & Targets | `GET /profile`, `PATCH /profile`, `GET /nutrition/targets`, `PUT /nutrition/targets`, `POST /nutrition/calculate` |
| Ingredients & Recipes | `GET /ingredients`, `GET /ingredients/{id}`, `GET /recipes`, `GET /recipes/{id}`, `POST /recipes` |
| Meal Plans | `POST /meal-plans/generate`, `GET /meal-plans`, `GET /meal-plans/{id}`, `POST /meal-plans/{id}/regenerate`, `POST /meal-plans/{id}/swap-meal`, `PATCH /meal-plans/{id}/meals/{meal_id}`, `POST /meal-plans/{id}/add-recipe` |
| Food Logs | `GET /food-logs`, `POST /food-logs`, `PATCH /food-logs/{id}`, `DELETE /food-logs/{id}` |
| Groceries & Pantry | `GET /groceries`, `GET /groceries/{id}`, `PATCH /groceries/{id}/items/{item_id}`, `POST /groceries/{id}/items`, `GET /pantry`, `POST /pantry`, `PATCH /pantry/{id}` |
| Progress | `GET /progress/weight`, `POST /progress/weight`, `GET /progress/nutrition` |
| Recipe Imports & Cookbook | `POST /recipe-imports`, `GET /recipe-imports/{id}`, `POST /recipe-imports/{id}/confirm`, `POST /recipe-imports/{id}/retry`, `DELETE /recipe-imports/{id}`, `GET /cookbook`, `POST /cookbook/recipes`, `PATCH /cookbook/recipes/{id}`, `DELETE /cookbook/recipes/{id}`, `GET /cookbook/collections`, `POST /cookbook/collections`, `PATCH /cookbook/collections/{id}`, `DELETE /cookbook/collections/{id}` |
| Privacy & Account | `GET /profile/export`, `DELETE /profile` |

## 6. Design System Tokens

| Token | Light Mode | Dark Mode | Role |
| --- | --- | --- | --- |
| `canvas` | `#F7F4EB` (Rice) | `#181D1A` (Deep Charcoal) | Screen background |
| `surface` | `#FFFFFF` | `#232A26` (Elevated Charcoal) | Cards, grouped sections |
| `surfaceSecondary` | `#EFECE1` | `#2C3530` | Input fields, subtle pills |
| `inkPrimary` | `#252C27` (Charcoal) | `#F7F4EB` (Rice) | Primary text (`13.01:1` / `15.53:1`) |
| `inkSecondary` | `#525C55` | `#B5C0B8` | Secondary labels |
| `accentPrimary` | `#315C45` (Malunggay) | `#A8BD98` (Pandan) | Primary CTA, active rings (`6.95:1` / `7.27:1`) |
| `accentSecondary` | `#A8BD98` (Pandan) | `#315C45` (Malunggay) | Secondary badges, protein indicator |
| `accentWarm` | `#D9A441` (Turmeric) | `#D9A441` (Turmeric) | Budget/energy fills (with Charcoal foreground) |
| `accentWarmText` | `#7D570B` (Deep Turmeric) | `#D9A441` (Turmeric) | Warm text/icons (`≥5.5:1` / `6.36:1`) |
