# Takal — Privacy, Safety & Security

## 1. Health & Nutrition Safety Guardrails

- **Estimates, Not Medical Advice**: BMR (Mifflin-St Jeor) and TDEE activity multipliers are mathematical estimates for eligible adults. Takal communicates this clearly in onboarding and profile settings and supports manual target overrides.
- **No Extreme Restriction**: Automated calorie targets apply safe lower floors and never suggest skipping meals or extreme compensatory deficits after an unplanned meal.
- **Non-Shaming Language**: Exceeding a daily calorie target displays accurate remaining values (including negative numbers) without punitive alerts or alarmist styling.
- **Hard Allergy & Exclusion Enforcement**: Known food allergies and explicit dietary exclusions are enforced as hard constraints in the OR-Tools CP-SAT optimizer and offline generator; they are never silently relaxed.

## 2. Data Privacy (Philippine Data Privacy Act & Apple App Store)

- **Sensitive Personal Data**: Weight history, nutrition logs, dietary restrictions, and allergen profiles are treated as sensitive personal information.
- **Minimal LLM Exposure**: Personally identifiable information (name, email, user ID, exact body weight history) is never sent to LLM providers. Meal ranking receives only anonymized nutritional targets and candidate recipe IDs.
- **User Ownership & Portability**:
  - Imported and user-created recipes are private by default (`visibility = private`).
  - Users can export their data (`GET /api/v1/profile/export` and native iOS Share Sheet export) and delete their account (`DELETE /api/v1/profile`).
- **On-Device Security**: Session tokens are stored in iOS Keychain Services, never `UserDefaults`.

## 3. Backend & Recipe Import Security

- **Authentication & Authorization**: Production mode verifies Supabase JWTs server-side and enforces per-user ownership on all private records. PostgreSQL schemas are designed to pair cleanly with Supabase Row Level Security (RLS).
- **SSRF Protection**: URL recipe imports validate schemes (`http`/`https` only), resolve DNS, and reject loopback, private RFC1918, link-local, cloud metadata (`169.254.169.254`), and oversized responses.
- **Prompt Injection Defense**: Untrusted captions, transcripts, and scraped HTML are isolated as quoted data payloads and validated strictly against Pydantic schemas; the extraction LLM cannot invoke tools, read credentials, or overwrite deterministic nutrition calculations.
- **Copyright & Attribution**: Takal preserves original creator attribution and source URLs, prioritizes public Schema.org JSON-LD metadata, never bypasses paywalls/authentication, and never downloads or permanently stores third-party social videos.

## 4. Known Limitations & Future Roadmap

- **Food Composition Provenance**: MVP seed nutrition values are grounded in USDA FoodData Central public reference data (`USDA_FDC`), and Metro Manila PHP ingredient prices are explicitly labeled as illustrative estimates (`ILLUSTRATIVE_PH_ESTIMATE`). Full DOST-FNRI Philippine Food Composition Table ingestion is planned once dataset licensing/export is arranged.
- **Social Media Restrictions**: Platforms that restrict automated metadata access gracefully fall back to preserving the source URL and letting the user paste captions/transcripts or edit a draft manually.
- **Deferred Post-MVP Features**: Conversational AI chat, camera food recognition, barcode/receipt scanning, HealthKit, Apple Watch, Widgets/Live Activities, shared household accounts, real-time supermarket pricing, and monetization/subscriptions.
