-- CW1a lint forward-fix (the FW1 20261021180002 pattern). 20261029120001 declared
-- private.custom_item_canonical() `stable`, but it raises through private.api_error(), which is volatile;
-- `supabase db lint --linked --level warning` reports "routine is marked as STABLE, but expression is
-- VOLATILE". The function is called once per payload item by the two custom-workout RPCs and never in an index
-- or a planner-folded expression, so `volatile` costs nothing. 20261029120001 is applied on development and is
-- not edited. Rollback/forward fix: none needed (a volatility marker only).
alter function private.custom_item_canonical(jsonb, integer, text) volatile;
