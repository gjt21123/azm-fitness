-- CNT3b, RFC-0009 M2 (§C.2, §C.3; D-056): the enum values the later CNT3b migrations and the v2 content need.
--
--   1. `public.workout_area` gains `forearm` and `glute`, the two body-focus tabs content 1.1.0 lacks (RFC-0007 Q-2
--      spelling: `glute`, so the BEP1 negative that refuses `glutes` still holds). The listing import validates the
--      area against the live enum, so its body needs no change.
--   2. `public.media_role` gains `poster` (RFC-0001 §E as amended by RFC-0009 §C.1 amendment 4). The value is used
--      by `exercise_media_slots` in M7 (20261029200006); `exercise_media` keeps exactly one development placeholder
--      per release (CNT3b-D02).
--
-- Both appends sit alone in this file because a new enum value cannot be used in the transaction that adds it.
-- Append-only: an enum value is never removed (RFC-0009 §H). Rollback/forward fix: a wrong value stays unused;
-- clients ignore values they do not know (data-access "Client-visible enum values").

alter type public.workout_area add value if not exists 'forearm';
alter type public.workout_area add value if not exists 'glute';
alter type public.media_role add value if not exists 'poster';
