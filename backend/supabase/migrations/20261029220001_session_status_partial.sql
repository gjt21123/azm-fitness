-- BEP2 M1 (RFC-0010 §C.2, §J; D-055, D-057): the session status `partial`.
--
-- Alone in its file: a value added by `alter type ... add value` cannot be used in the transaction that adds it,
-- and each migration file runs in one transaction (the CNT3b-D01 practice). M2 uses it.
--
-- Rollback/forward fix: PostgreSQL cannot remove an enum value in place; a reversal leaves it unused (RFC-0010 §J).
-- Seed/fixture impact: none. Development data: no row takes the value until a client quits after a completed set.

alter type public.session_status add value if not exists 'partial';
