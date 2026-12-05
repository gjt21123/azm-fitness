-- AZM Storage: one private bucket for exercise media; objects are readable only when referenced by
-- a non-draft exercise release; no Data API write policy (S04-D14).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('exercise-media', 'exercise-media', false, 52428800, array['image/jpeg', 'image/png', 'image/webp', 'video/mp4'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- `db reset --linked` drops user-created entities but may keep policies on the platform-owned
-- storage.objects table, so the policy is recreated idempotently.
drop policy if exists exercise_media_select_released on storage.objects;
create policy exercise_media_select_released on storage.objects
  for select to authenticated using (
    bucket_id = 'exercise-media'
    and exists (
      select 1
      from public.media_assets ma
      join public.exercise_media em on em.media_asset_id = ma.id
      join public.exercise_releases r on r.id = em.exercise_release_id
      where ma.storage_provider = 'supabase_storage'
        and ma.bucket_id = storage.objects.bucket_id
        and ma.object_path = storage.objects.name
        and r.status <> 'draft'));

do $$
begin
  if not exists (select 1 from storage.buckets b where b.id = 'exercise-media' and b.public = false) then
    raise exception 'azm storage: exercise-media bucket missing or public';
  end if;
end $$;
