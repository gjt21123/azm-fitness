-- S11: make the proprietary-media half of S04-D14/S04-D15 enforceable instead of conventional.
--
-- The S06 `catalog` migration already pairs `storage_provider` with `license_kind`, `bucket_id`,
-- `object_path` and `placeholder_key`. Two rules from the accepted documents had no constraint:
--   * D-003 makes the AZM rights record a release gate, but `rights_reference` was free to be null
--     on an `azm_proprietary` asset;
--   * the access matrix fixes the object naming as `exercises/<slug>/<release_number>/<role>.<ext>`,
--     which nothing enforced, so a first proprietary upload could silently drift from the Storage
--     policy's expectations.
-- Both are trusted-admin write rules. No Data API role can write `media_assets` at all (S04-D03),
-- so no client-visible constraint is tightened and no contract changes.
--
-- Forward-only: the S06 chain is applied and immutable; this file adds constraints, it edits nothing.

alter table public.media_assets
  add constraint media_assets_rights_reference_length_ck
  check (rights_reference is null or char_length(rights_reference) between 1 and 200);

alter table public.media_assets
  add constraint media_assets_proprietary_rights_ck
  check (license_kind <> 'azm_proprietary' or rights_reference is not null);

alter table public.media_assets
  add constraint media_assets_object_path_convention_ck
  check (
    object_path is null
    or object_path ~ '^exercises/[a-z0-9]+(-[a-z0-9]+)*/[1-9][0-9]{0,8}/(primary_image|primary_video|thumbnail)\.(jpg|jpeg|png|webp|mp4)$');
