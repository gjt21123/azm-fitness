-- GENERATED FILE. Do not edit by hand.
-- Source:    backend/content/program-listings.v1.json (RFC-0009 M5)
-- Generator: node backend/scripts/programs.mjs build-v2
-- Content:   version 2.1.0, 38 listings, 19 families, 12 personal-plan templates
-- Digest:    sha256 34f7563f6e79bb9a1e2e985b5c8a60219aba9e683745e864c885d5e3b2f76d27
--
-- Stages the payload for private.import_program_listings() (migrations 20261029200004, 20261029230001); runs after 020.

drop table if exists pg_temp.azm_program_listing_manifest;
create temporary table azm_program_listing_manifest (manifest jsonb not null);
insert into azm_program_listing_manifest (manifest) values ('{"content_version":"2.1.0","change_note":"CNT5d: the 18 programme families of RFC-0009 §B.3 (12 themes, 26 releases). CNT6 (CNT5d-F03) moved the 18 CNT5a-c releases from pending_listings into listings after their shards merged, so all 26 are listed. Unapproved, coach review pending. PI1a (CNT5d-F04, 2.1.0): the 12 personal-plan templates of RFC-0010 §G.1 moved from blocked_listings into listings with their personal_level / personal_focus markers (migration 20261029230001); they are not in the programme list or search, only the \"Customised for you\" lookup reads them."}'::jsonb);

drop table if exists pg_temp.azm_program_listing_payload;
create temporary table azm_program_listing_payload (ordinal integer primary key, entry jsonb not null);
insert into azm_program_listing_payload (ordinal, entry) values
  (1, '{"program":"full-body-challenge","family_key":"full-body-challenge","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":1}'::jsonb),
  (2, '{"program":"full-body-challenge-intermediate","family_key":"full-body-challenge","level":"intermediate","focus":"full_body","map_style":"week_grid","sort_order":2}'::jsonb),
  (3, '{"program":"full-body-challenge-advanced","family_key":"full-body-challenge","level":"advanced","focus":"full_body","map_style":"week_grid","sort_order":3}'::jsonb),
  (4, '{"program":"core-burn-14-beginner","family_key":"core-burn-14","level":"beginner","focus":"core","map_style":"day_list","sort_order":4}'::jsonb),
  (5, '{"program":"core-burn-14-intermediate","family_key":"core-burn-14","level":"intermediate","focus":"core","map_style":"day_list","sort_order":5}'::jsonb),
  (6, '{"program":"upper-body-28","family_key":"upper-body-28","level":"intermediate","focus":"upper_body","map_style":"week_grid","sort_order":6}'::jsonb),
  (7, '{"program":"calisthenics-28","family_key":"calisthenics-28","level":"intermediate","focus":"full_body","map_style":"week_grid","sort_order":7}'::jsonb),
  (8, '{"program":"pelvic-floor-14","family_key":"pelvic-floor-14","level":"beginner","focus":"core","map_style":"week_grid","sort_order":8}'::jsonb),
  (9, '{"program":"core-30-beginner","family_key":"core-30","level":"beginner","focus":"core","map_style":"day_list","sort_order":9}'::jsonb),
  (10, '{"program":"core-30-intermediate","family_key":"core-30","level":"intermediate","focus":"core","map_style":"day_list","sort_order":10}'::jsonb),
  (11, '{"program":"dumbbell-30-beginner","family_key":"dumbbell-30","level":"beginner","focus":"full_body","map_style":"day_list","sort_order":11}'::jsonb),
  (12, '{"program":"dumbbell-30-intermediate","family_key":"dumbbell-30","level":"intermediate","focus":"full_body","map_style":"day_list","sort_order":12}'::jsonb),
  (13, '{"program":"lower-body-challenge","family_key":"lower-body-challenge","level":"beginner","focus":"lower_body","map_style":"week_grid","sort_order":13}'::jsonb),
  (14, '{"program":"lower-body-challenge-intermediate","family_key":"lower-body-challenge","level":"intermediate","focus":"lower_body","map_style":"week_grid","sort_order":14}'::jsonb),
  (15, '{"program":"posture-28","family_key":"posture-28","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":15}'::jsonb),
  (16, '{"program":"fat-loss-men-30-beginner","family_key":"fat-loss-men-30","level":"beginner","focus":"full_body","map_style":"day_list","sort_order":16}'::jsonb),
  (17, '{"program":"fat-loss-men-30-intermediate","family_key":"fat-loss-men-30","level":"intermediate","focus":"full_body","map_style":"day_list","sort_order":17}'::jsonb),
  (18, '{"program":"full-body-28","family_key":"full-body-28","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":18}'::jsonb),
  (19, '{"program":"fat-loss-women-28-beginner","family_key":"fat-loss-women-28","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":19}'::jsonb),
  (20, '{"program":"fat-loss-women-28-intermediate","family_key":"fat-loss-women-28","level":"intermediate","focus":"full_body","map_style":"week_grid","sort_order":20}'::jsonb),
  (21, '{"program":"home-start","family_key":"home-start","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":21}'::jsonb),
  (22, '{"program":"bodyweight-foundations","family_key":"bodyweight-foundations","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":22}'::jsonb),
  (23, '{"program":"fat-loss-circuits","family_key":"fat-loss-circuits","level":"intermediate","focus":"conditioning","map_style":"week_grid","sort_order":23}'::jsonb),
  (24, '{"program":"dumbbell-strength","family_key":"dumbbell-strength","level":"intermediate","focus":"full_body","map_style":"week_grid","sort_order":24}'::jsonb),
  (25, '{"program":"endurance-builder","family_key":"endurance-builder","level":"beginner","focus":"conditioning","map_style":"week_grid","sort_order":25}'::jsonb),
  (26, '{"program":"advanced-conditioning","family_key":"advanced-conditioning","level":"advanced","focus":"conditioning","map_style":"week_grid","sort_order":26}'::jsonb),
  (27, '{"program":"personal-plan-beginner-full-body","family_key":"personal-plan","level":"beginner","focus":"full_body","map_style":"week_grid","sort_order":27,"personal_level":"beginner","personal_focus":"full_body"}'::jsonb),
  (28, '{"program":"personal-plan-beginner-core","family_key":"personal-plan","level":"beginner","focus":"core","map_style":"week_grid","sort_order":28,"personal_level":"beginner","personal_focus":"core"}'::jsonb),
  (29, '{"program":"personal-plan-beginner-upper-body","family_key":"personal-plan","level":"beginner","focus":"upper_body","map_style":"week_grid","sort_order":29,"personal_level":"beginner","personal_focus":"upper_body"}'::jsonb),
  (30, '{"program":"personal-plan-beginner-lower-body","family_key":"personal-plan","level":"beginner","focus":"lower_body","map_style":"week_grid","sort_order":30,"personal_level":"beginner","personal_focus":"lower_body"}'::jsonb),
  (31, '{"program":"personal-plan-intermediate-full-body","family_key":"personal-plan","level":"intermediate","focus":"full_body","map_style":"week_grid","sort_order":31,"personal_level":"intermediate","personal_focus":"full_body"}'::jsonb),
  (32, '{"program":"personal-plan-intermediate-core","family_key":"personal-plan","level":"intermediate","focus":"core","map_style":"week_grid","sort_order":32,"personal_level":"intermediate","personal_focus":"core"}'::jsonb),
  (33, '{"program":"personal-plan-intermediate-upper-body","family_key":"personal-plan","level":"intermediate","focus":"upper_body","map_style":"week_grid","sort_order":33,"personal_level":"intermediate","personal_focus":"upper_body"}'::jsonb),
  (34, '{"program":"personal-plan-intermediate-lower-body","family_key":"personal-plan","level":"intermediate","focus":"lower_body","map_style":"week_grid","sort_order":34,"personal_level":"intermediate","personal_focus":"lower_body"}'::jsonb),
  (35, '{"program":"personal-plan-advanced-full-body","family_key":"personal-plan","level":"advanced","focus":"full_body","map_style":"week_grid","sort_order":35,"personal_level":"advanced","personal_focus":"full_body"}'::jsonb),
  (36, '{"program":"personal-plan-advanced-core","family_key":"personal-plan","level":"advanced","focus":"core","map_style":"week_grid","sort_order":36,"personal_level":"advanced","personal_focus":"core"}'::jsonb),
  (37, '{"program":"personal-plan-advanced-upper-body","family_key":"personal-plan","level":"advanced","focus":"upper_body","map_style":"week_grid","sort_order":37,"personal_level":"advanced","personal_focus":"upper_body"}'::jsonb),
  (38, '{"program":"personal-plan-advanced-lower-body","family_key":"personal-plan","level":"advanced","focus":"lower_body","map_style":"week_grid","sort_order":38,"personal_level":"advanced","personal_focus":"lower_body"}'::jsonb);

select * from private.import_program_listings(
  (select manifest from azm_program_listing_manifest),
  jsonb_build_object('listings', (select jsonb_agg(entry order by ordinal) from azm_program_listing_payload)),
  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'));
