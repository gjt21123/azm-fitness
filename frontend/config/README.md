# Build-time configuration

Files here are passed to Flutter with `--dart-define-from-file` and read by
`lib/core/config/app_config.dart`. They contain **no secret**.

## `development.json`

Points the app at the development Supabase project `<dev-project-ref>`
(`AZM`, `ap-northeast-2`), the project S06 applied the schema to and S08
applied the auth configuration to.

```bash
flutter run --dart-define-from-file=config/development.json
```

Without it — a plain `flutter run`, `flutter test`, `flutter build` — the app
runs on `MockBackend` (`AppConfig.fromEnvironment` falls back to mocks when any
of the three values is missing), so no build can point at a live project by
accident and the whole test suite stays hermetic.

### Why the key is in Git

`AZM_SUPABASE_PUBLISHABLE_KEY` is the project's **publishable** key
(`sb_publishable_…`). It is designed to be shipped inside the app binary and is
public by construction: it grants the `anon` role only, and every table it can
reach is behind the RLS policies S06 applied and S04 specified. It is not a
`service_role` key, a JWT signing key, a database password or an SMTP
credential; none of those exist anywhere in this repository (`AGENTS.md`,
"Ownership and change boundaries").

If a project ever needs a value that *is* secret, it does not go here — it goes
into the owner's environment or the CI secret store, and the file that names it
stays untracked.

## `staging.json` and `production.json` (placeholders)

S21P added both with the same three keys, so every environment is built the same
way. They are **TODO(owner) placeholders** until the projects exist: the URL and
key are not real, and the extra `AZM_CONFIG_STATUS` line says so (the app ignores
it). `.github/workflows/release.yml` refuses to build from a file that still
contains `TODO(owner)`, and a release build refuses the mock backend and
non-`https` URLs at launch (S19-F13). Creating the projects and filling these
files: `docs/runbooks/ENVIRONMENTS.md`.

```bash
flutter build appbundle --release --dart-define-from-file=config/staging.json
flutter build appbundle --release --dart-define-from-file=config/production.json
```

A release build also needs the upload key (`docs/runbooks/RELEASE_ANDROID.md`).

### Rotating the key

Rotate it in the Supabase dashboard (Settings → API keys), replace the value
here, and rebuild. Nothing else in the app reads it.
