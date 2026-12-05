# Migrations

The chain applies in file order. Applied migrations are immutable and corrections are new files; the one
recorded exception is S11-D10 in `docs/architecture/DATA_MODEL.md`, which explains why file 13 was corrected
in place while it was still unmerged and development-only.

1. `baseline_security` — corrective removal of `ensure_rls`/`public.rls_auto_enable()`, default-privilege opt-out, `private` schema and helpers.
2. `enum_types`
3. `reference_data`
4. `identity`
5. `entitlements`
6. `catalog`
7. `programs_workouts`
8. `execution`
9. `rpcs`
10. `storage` (the object policy is dropped and recreated, because `db reset --linked` keeps policies on the platform-owned `storage.objects`)
11. `rpc_lint_fixes`: forward-fix redefinition of `start_workout` (record variable renamed away from the `r` alias reported by `db lint`) and `record_set_logs` (loop index declared); behaviour unchanged.
12. `media_rights` (S11): an `azm_proprietary` asset must carry a `rights_reference` of 1-200 characters, and `media_assets.object_path` must match the access matrix naming `exercises/<slug>/<release_number>/<role>.<ext>`.
13. `content_import` (S11): `private.import_exercise_catalog()`, the reviewed trusted-admin import for the frozen D-010 catalog, plus the private revoke sweep.
14. `program_import` (S14): `private.import_program_catalog()` and the four `private.*_canonical()` fingerprint helpers, the reviewed trusted-admin import for the frozen D-010 workouts and programs, plus the private revoke sweep.
15. `rpc_reconciliation` (S14): forward-fix redefinition of `enroll_in_program` (`ONBOARDING_INCOMPLETE.details.missing` uses the contract vocabulary) and `start_workout` (the access re-check accepts the enrollment's pinned release while it is `published` or `retired`); signatures, grants and `search_path` unchanged.

Apply only with `supabase db push` against the linked development project (ADR-0006); verify the link with `supabase projects list` first.
