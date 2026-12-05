-- CNT3b, RFC-0009 M9 (§C.3.5, §C.3.6; RFC-0001 §F; D-056): one normalised search column per exercise translation.
--
--   1. `private.search_normalize(text)`: lower case; tashkīl (U+064B–U+065F, U+0670) and tatweel (U+0640) removed;
--      أ, إ and آ become ا; ى becomes ي; ة becomes ه; whitespace collapsed. A client applies the same rule to the
--      query (data-access 1.8.0), so "تمارين البطن" with or without diacritics, and "بلانك" through an alias, match.
--   2. `exercise_translations.search_text text not null default ''`: the normalised name, summary and search aliases.
--      It is written by a `before insert or update` trigger, i.e. by the import as it inserts the draft release's
--      translations (CNT3b-D08: a trigger rather than an import-body change, so the import's fingerprint and body
--      stay as CNT3a left them; the column is derived from fingerprinted fields). After publication the existing
--      release-child guard refuses any change, so the column is as immutable as the rest of the release.
--   3. Backfill of every existing translation, with the guard and the `updated_at`
--      trigger disabled only around that statement (CNT3a-D15), so no published row's metadata moves.
--
-- No index: about 700 rows at RFC-0009 scale; an `ilike` scan is cheaper than a trigram index (revisit above 5,000).
-- RLS and grants are the table's (rows of a non-draft release to `authenticated`; no client write).
-- Rollback/forward fix: a wrong normalisation gets a corrective migration replacing the function and re-running the
-- backfill the same way; the column stays.

create or replace function private.search_normalize(p_text text)
returns text
language sql
immutable
set search_path = ''
as $$
  select btrim(regexp_replace(
    translate(lower(regexp_replace(coalesce(p_text, ''), '[\u064B-\u065F\u0670\u0640]', '', 'g')), 'أإآىة', 'ااايه'),
    '\s+', ' ', 'g'))
$$;

create or replace function private.exercise_search_text(p_name text, p_summary text, p_aliases text[])
returns text
language sql
immutable
set search_path = ''
as $$
  select private.search_normalize(concat_ws(' ', p_name, p_summary, array_to_string(coalesce(p_aliases, '{}'::text[]), ' ')))
$$;

alter table public.exercise_translations add column search_text text not null default '';

create or replace function private.exercise_translation_search_text()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.search_text := private.exercise_search_text(new.name, new.summary, new.search_aliases);
  return new;
end $$;

-- Named after the guard, so on an update of a published release the guard (fired first, alphabetically) refuses.
create trigger trg_exercise_translations_search_text
  before insert or update on public.exercise_translations
  for each row execute function private.exercise_translation_search_text();

alter table public.exercise_translations disable trigger trg_exercise_translations_guard;
alter table public.exercise_translations disable trigger trg_exercise_translations_updated_at;
update public.exercise_translations t
set search_text = private.exercise_search_text(t.name, t.summary, t.search_aliases);
alter table public.exercise_translations enable trigger trg_exercise_translations_updated_at;
alter table public.exercise_translations enable trigger trg_exercise_translations_guard;

revoke all on function private.search_normalize(text) from public, anon, authenticated;
revoke all on function private.exercise_search_text(text, text, text[]) from public, anon, authenticated;
revoke all on function private.exercise_translation_search_text() from public, anon, authenticated;
