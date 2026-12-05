# Declarative schemas

Not used. `supabase db diff` needs the Docker-backed shadow database, which ADR-0006 excludes. Migrations under `../migrations/` are written by hand from `docs/architecture/DATA_MODEL.md`; drift is checked with `supabase migration list --linked`, `supabase db lint --linked` and `../tests/snapshot.sql`.
