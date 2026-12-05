# ADR-0003: Immutable published content releases

- Status: Accepted
- Proposed: 2026-08-31
- Accepted: 2026-09-01 (S03)

## Context

If an editor changes a published program or workout in place, enrolled users and historical sessions silently change meaning.

## Decision

Separate stable identities (`programs`, `workouts`, `exercises`) from numbered releases. Draft releases may change; publishing freezes the release and its children. Enrollment and sessions reference exact releases/snapshots.

Commercial access policy is not part of the immutable content release. Free/Premium requirements live in separate explicit relations so access can change without rewriting training content or history.

## Consequences

- History remains reproducible and safe.
- Editing creates more rows and requires publish workflow/guards.
- Typos in published content are corrected with a new release, not an in-place mutation.
