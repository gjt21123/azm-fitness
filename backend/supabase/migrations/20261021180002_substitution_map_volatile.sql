-- FW1 lint forward-fix (the S06 20260902190011 pattern). 20261021180001 declared
-- private.substitution_map() `stable`, but it raises through private.api_error(), which is volatile;
-- `supabase db lint --linked --level warning` reports "routine is marked as STABLE, but expression is
-- VOLATILE". The function is called once per start RPC and never in an index or a planner-folded
-- expression, so `volatile` costs nothing. 20261021180001 is applied on development and is not edited.
alter function private.substitution_map(jsonb, uuid) volatile;
