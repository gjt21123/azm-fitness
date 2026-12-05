-- CNT3b, corrective follow-up to M7 (20261029200006): one select policy on public.media_assets.
--
-- M7 added `media_assets_select_slotted` beside the S06 `media_assets_select_released`. Two permissive policies for
-- the same role and action make the performance advisor raise `0006_multiple_permissive_policies`, because both are
-- evaluated for every row. This replaces them with one policy whose condition is exactly their OR, so the rows
-- `authenticated` can read are unchanged (T-060, T-273): an asset of a non-draft release's `exercise_media`, or an
-- asset bound by a slot of an exercise with a published release. `storage.objects` keeps its two policies, because
-- that table belongs to Storage and its existing policy name is asserted by P-008.
--
-- Rollback/forward fix: a corrective migration restoring the two policies (same rows, the advisor finding returns).

drop policy media_assets_select_released on public.media_assets;
drop policy media_assets_select_slotted on public.media_assets;

create policy media_assets_select_visible on public.media_assets
  for select to authenticated using (
    exists (
      select 1 from public.exercise_media em
      join public.exercise_releases r on r.id = em.exercise_release_id
      where em.media_asset_id = media_assets.id and r.status <> 'draft')
    or exists (
      select 1 from public.exercise_media_slots s
      join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
      where s.media_asset_id = media_assets.id));
