# AZM — عزم

**AZM** is a bilingual (Arabic-first, English) home-workout app for Android and iOS, built with
Flutter and Supabase. It has guided programmes, free workouts, custom workouts, local reminders,
progress tracking and Health Connect sync, with full right-to-left support.

**عزم** تطبيق تمارين منزلية ثنائي اللغة (العربية أولاً ثم الإنجليزية) لأندرويد وiOS، مبني بـ Flutter
وSupabase: برامج موجّهة، تمارين حرة ومخصصة، تذكيرات محلية، متابعة التقدم، ومزامنة Health Connect،
مع دعم كامل للاتجاه من اليمين إلى اليسار.

## Repository layout

```text
frontend/            Flutter app (Android + iOS), unit, widget, golden and integration tests
backend/supabase/    SQL migrations, RLS policies, RPCs, Edge Functions, pgTAP tests
backend/content/     Exercise and programme catalogue (versioned JSON)
contracts/           Versioned frontend/backend contracts
docs/product/        Scope and decisions
docs/architecture/   Architecture overview, data model, ADRs and RFCs, threat model
docs/design/         UI contract, design tokens, 3D media pipeline (Blender, CC0 assets)
```

## Running the app

The app runs fully offline on an in-memory mock backend when no Supabase config is given:

```bash
cd frontend
flutter pub get
flutter run          # mock backend
flutter test
```

To run against your own Supabase project, apply `backend/supabase/migrations`, fill in
`frontend/config/development.json` with your project URL and **publishable** key, then:

```bash
flutter run --dart-define-from-file=config/development.json
```

## Design principles

- Arabic RTL and English LTR are both first-class; every user-visible string is localised.
- Every exposed table has RLS with positive and negative pgTAP tests.
- User writes are idempotent; workouts resume after the app is killed.
- Published workout and programme content is immutable and versioned.

## Licence

MIT — see [LICENSE](LICENSE). Fonts are OFL; the 3D exercise media is built from CC0 assets
([provenance](docs/design/art-pilot-3d/LICENSES.md)).
