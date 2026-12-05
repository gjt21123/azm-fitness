-- GENERATED FILE. Do not edit by hand.
-- Source:    backend/content/free-workouts.v1.json (RFC-0003 free-workout listings)
-- Generator: node backend/scripts/programs.mjs build (merged v2)
-- Verify:    node backend/scripts/programs.mjs check
-- Content:   version 2.0.0, frozen 2026-10-29 (D-036 (RFC-0003, accepted with the recommended answers 1-9)), 70 listings, 6 premium
-- Digest:    sha256 6b3c15ae1d17485ec57bb543469871fbbb339124efb6e81e5499be4c3e97c583
--
-- This file only stages the payload; every rule and every write lives in
-- private.import_free_workout_listings() (migrations 20261021180001_free_workouts.sql and
-- 20261024120004_free_workout_area.sql, which added `area`).
-- It runs after ./020_programs_workouts.sql because every listing names a published workout.
-- Set azm.import_dry_run to analyse without writing.

drop table if exists pg_temp.azm_listing_manifest;
create temporary table azm_listing_manifest (manifest jsonb not null);
insert into azm_listing_manifest (manifest) values ('{"content_version":"2.0.0","frozen_on":"2026-10-29","decision":"D-036 (RFC-0003, accepted with the recommended answers 1-9)","program_catalog":"2.0.0","change_note":"CNT5d (RFC-0009 §B.2, §B.4, §C.3.2; D-056): lists the 38 standalone and 6 body-focus (forearm, glute) workouts of programs/cnt5d.v2.json, free (D-044), and gives every listing its topics (M4); program_catalog follows the merged v2 catalog. Earlier: CNT1 added the 15 level x area workouts; FW1 listed the 11 launch workouts. Unapproved, coach review pending."}'::jsonb);

drop table if exists pg_temp.azm_listing_entries;
create temporary table azm_listing_entries (ordinal integer primary key, entry jsonb not null);
insert into azm_listing_entries (ordinal, entry) values
  (1, '{"workout":"full-body-a","focus":"full_body","difficulty":"beginner","sort_order":1,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (2, '{"workout":"full-body-b","focus":"full_body","difficulty":"beginner","sort_order":2,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (3, '{"workout":"lower-body-basics","focus":"lower_body","difficulty":"beginner","sort_order":1,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (4, '{"workout":"upper-body-bodyweight","focus":"upper_body","difficulty":"intermediate","sort_order":1,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (5, '{"workout":"core-foundations","focus":"core","difficulty":"intermediate","sort_order":1,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (6, '{"workout":"full-body-circuit","focus":"full_body","difficulty":"intermediate","sort_order":1,"entitlement":"premium","area":null,"topics":["fat_burn","hiit"]}'::jsonb),
  (7, '{"workout":"cardio-circuit","focus":"conditioning","difficulty":"intermediate","sort_order":1,"entitlement":"premium","area":null,"topics":["fat_burn","hiit"]}'::jsonb),
  (8, '{"workout":"endurance-intervals","focus":"conditioning","difficulty":"intermediate","sort_order":2,"entitlement":"premium","area":null,"topics":["fat_burn","hiit"]}'::jsonb),
  (9, '{"workout":"dumbbell-lower","focus":"lower_body","difficulty":"intermediate","sort_order":1,"entitlement":"premium","area":null,"topics":["muscle_building"]}'::jsonb),
  (10, '{"workout":"dumbbell-upper","focus":"upper_body","difficulty":"intermediate","sort_order":2,"entitlement":"premium","area":null,"topics":["muscle_building"]}'::jsonb),
  (11, '{"workout":"kettlebell-conditioning","focus":"conditioning","difficulty":"advanced","sort_order":1,"entitlement":"premium","area":null,"topics":["fat_burn","hiit"]}'::jsonb),
  (12, '{"workout":"abs-beginner","focus":"core","difficulty":"beginner","sort_order":1,"entitlement":null,"area":"abs","topics":["keep_fit"]}'::jsonb),
  (13, '{"workout":"abs-intermediate","focus":"core","difficulty":"intermediate","sort_order":2,"entitlement":null,"area":"abs","topics":["keep_fit"]}'::jsonb),
  (14, '{"workout":"abs-advanced","focus":"core","difficulty":"advanced","sort_order":1,"entitlement":null,"area":"abs","topics":["keep_fit"]}'::jsonb),
  (15, '{"workout":"chest-beginner","focus":"upper_body","difficulty":"beginner","sort_order":1,"entitlement":null,"area":"chest","topics":["muscle_building"]}'::jsonb),
  (16, '{"workout":"chest-intermediate","focus":"upper_body","difficulty":"intermediate","sort_order":3,"entitlement":null,"area":"chest","topics":["muscle_building"]}'::jsonb),
  (17, '{"workout":"chest-advanced","focus":"upper_body","difficulty":"advanced","sort_order":1,"entitlement":null,"area":"chest","topics":["muscle_building"]}'::jsonb),
  (18, '{"workout":"arm-beginner","focus":"upper_body","difficulty":"beginner","sort_order":2,"entitlement":null,"area":"arm","topics":["muscle_building"]}'::jsonb),
  (19, '{"workout":"arm-intermediate","focus":"upper_body","difficulty":"intermediate","sort_order":4,"entitlement":null,"area":"arm","topics":["muscle_building"]}'::jsonb),
  (20, '{"workout":"arm-advanced","focus":"upper_body","difficulty":"advanced","sort_order":2,"entitlement":null,"area":"arm","topics":["muscle_building"]}'::jsonb),
  (21, '{"workout":"shoulder-back-beginner","focus":"upper_body","difficulty":"beginner","sort_order":3,"entitlement":null,"area":"shoulder_back","topics":["muscle_building"]}'::jsonb),
  (22, '{"workout":"shoulder-back-intermediate","focus":"upper_body","difficulty":"intermediate","sort_order":5,"entitlement":null,"area":"shoulder_back","topics":["muscle_building"]}'::jsonb),
  (23, '{"workout":"shoulder-back-advanced","focus":"upper_body","difficulty":"advanced","sort_order":3,"entitlement":null,"area":"shoulder_back","topics":["muscle_building"]}'::jsonb),
  (24, '{"workout":"leg-beginner","focus":"lower_body","difficulty":"beginner","sort_order":2,"entitlement":null,"area":"leg","topics":["muscle_building"]}'::jsonb),
  (25, '{"workout":"leg-intermediate","focus":"lower_body","difficulty":"intermediate","sort_order":2,"entitlement":null,"area":"leg","topics":["muscle_building"]}'::jsonb),
  (26, '{"workout":"leg-advanced","focus":"lower_body","difficulty":"advanced","sort_order":1,"entitlement":null,"area":"leg","topics":["muscle_building"]}'::jsonb),
  (27, '{"workout":"upper-body-stretch","focus":"upper_body","difficulty":"beginner","sort_order":4,"entitlement":null,"area":null,"topics":["stretch"]}'::jsonb),
  (28, '{"workout":"lower-back-care","focus":"core","difficulty":"beginner","sort_order":2,"entitlement":null,"area":null,"topics":["mobility","keep_fit"]}'::jsonb),
  (29, '{"workout":"morning-mobility","focus":"full_body","difficulty":"beginner","sort_order":3,"entitlement":null,"area":null,"topics":["mobility","warm_up"]}'::jsonb),
  (30, '{"workout":"warm-up-before-training","focus":"full_body","difficulty":"beginner","sort_order":4,"entitlement":null,"area":null,"topics":["warm_up"]}'::jsonb),
  (31, '{"workout":"full-body-stretch","focus":"full_body","difficulty":"beginner","sort_order":5,"entitlement":null,"area":null,"topics":["stretch"]}'::jsonb),
  (32, '{"workout":"lower-body-stretch","focus":"lower_body","difficulty":"beginner","sort_order":3,"entitlement":null,"area":null,"topics":["stretch"]}'::jsonb),
  (33, '{"workout":"neck-shoulder-release","focus":"upper_body","difficulty":"beginner","sort_order":5,"entitlement":null,"area":null,"topics":["stretch","mobility"]}'::jsonb),
  (34, '{"workout":"bedtime-stretch","focus":"full_body","difficulty":"beginner","sort_order":6,"entitlement":null,"area":null,"topics":["stretch"]}'::jsonb),
  (35, '{"workout":"shoulder-tension-release","focus":"upper_body","difficulty":"beginner","sort_order":6,"entitlement":null,"area":null,"topics":["mobility","keep_fit"]}'::jsonb),
  (36, '{"workout":"knee-friendly-mobility","focus":"lower_body","difficulty":"beginner","sort_order":4,"entitlement":null,"area":null,"topics":["mobility"]}'::jsonb),
  (37, '{"workout":"core-finisher-3","focus":"core","difficulty":"beginner","sort_order":3,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (38, '{"workout":"abs-four-moves","focus":"core","difficulty":"beginner","sort_order":4,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (39, '{"workout":"core-burn-beginner","focus":"core","difficulty":"beginner","sort_order":5,"entitlement":null,"area":null,"topics":["fat_burn","keep_fit"]}'::jsonb),
  (40, '{"workout":"core-burn-intermediate","focus":"core","difficulty":"intermediate","sort_order":3,"entitlement":null,"area":null,"topics":["fat_burn","keep_fit"]}'::jsonb),
  (41, '{"workout":"core-burn-advanced","focus":"core","difficulty":"advanced","sort_order":2,"entitlement":null,"area":null,"topics":["fat_burn","keep_fit"]}'::jsonb),
  (42, '{"workout":"core-hiit-advanced","focus":"core","difficulty":"advanced","sort_order":3,"entitlement":null,"area":null,"topics":["hiit","fat_burn"]}'::jsonb),
  (43, '{"workout":"arms-no-push-ups","focus":"upper_body","difficulty":"beginner","sort_order":7,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (44, '{"workout":"arms-in-10","focus":"upper_body","difficulty":"intermediate","sort_order":6,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (45, '{"workout":"arm-circuit","focus":"upper_body","difficulty":"intermediate","sort_order":7,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (46, '{"workout":"triceps-in-7","focus":"upper_body","difficulty":"beginner","sort_order":8,"entitlement":null,"area":null,"topics":["muscle_building","fat_burn"]}'::jsonb),
  (47, '{"workout":"broader-shoulders-beginner","focus":"upper_body","difficulty":"beginner","sort_order":9,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (48, '{"workout":"broader-shoulders-intermediate","focus":"upper_body","difficulty":"intermediate","sort_order":8,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (49, '{"workout":"broader-shoulders-advanced","focus":"upper_body","difficulty":"advanced","sort_order":4,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (50, '{"workout":"dumbbell-core","focus":"core","difficulty":"intermediate","sort_order":4,"entitlement":null,"area":null,"topics":["muscle_building","keep_fit"]}'::jsonb),
  (51, '{"workout":"legs-no-jumping","focus":"lower_body","difficulty":"beginner","sort_order":5,"entitlement":null,"area":null,"topics":["keep_fit","muscle_building"]}'::jsonb),
  (52, '{"workout":"quad-builder","focus":"lower_body","difficulty":"intermediate","sort_order":3,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (53, '{"workout":"glute-builder","focus":"lower_body","difficulty":"intermediate","sort_order":4,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (54, '{"workout":"glute-shaping","focus":"lower_body","difficulty":"beginner","sort_order":6,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (55, '{"workout":"tabata-quick","focus":"conditioning","difficulty":"intermediate","sort_order":3,"entitlement":null,"area":null,"topics":["hiit","fat_burn"]}'::jsonb),
  (56, '{"workout":"fat-burn-no-jumping","focus":"conditioning","difficulty":"beginner","sort_order":1,"entitlement":null,"area":null,"topics":["fat_burn","keep_fit"]}'::jsonb),
  (57, '{"workout":"chest-blast","focus":"upper_body","difficulty":"advanced","sort_order":5,"entitlement":null,"area":null,"topics":["muscle_building","hiit"]}'::jsonb),
  (58, '{"workout":"plank-ladder","focus":"core","difficulty":"intermediate","sort_order":5,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (59, '{"workout":"move-more","focus":"full_body","difficulty":"beginner","sort_order":7,"entitlement":null,"area":null,"topics":["keep_fit"]}'::jsonb),
  (60, '{"workout":"gentle-daily-movement","focus":"full_body","difficulty":"beginner","sort_order":8,"entitlement":null,"area":null,"topics":["keep_fit","mobility"]}'::jsonb),
  (61, '{"workout":"posture-daily","focus":"upper_body","difficulty":"beginner","sort_order":10,"entitlement":null,"area":null,"topics":["mobility","keep_fit"]}'::jsonb),
  (62, '{"workout":"dumbbell-full-body","focus":"full_body","difficulty":"intermediate","sort_order":2,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (63, '{"workout":"band-full-body","focus":"full_body","difficulty":"beginner","sort_order":9,"entitlement":null,"area":null,"topics":["muscle_building","keep_fit"]}'::jsonb),
  (64, '{"workout":"dumbbell-arms-shoulders","focus":"upper_body","difficulty":"intermediate","sort_order":9,"entitlement":null,"area":null,"topics":["muscle_building"]}'::jsonb),
  (65, '{"workout":"forearm-beginner","focus":"upper_body","difficulty":"beginner","sort_order":11,"entitlement":null,"area":"forearm","topics":["muscle_building"]}'::jsonb),
  (66, '{"workout":"forearm-intermediate","focus":"upper_body","difficulty":"intermediate","sort_order":10,"entitlement":null,"area":"forearm","topics":["muscle_building"]}'::jsonb),
  (67, '{"workout":"forearm-advanced","focus":"upper_body","difficulty":"advanced","sort_order":6,"entitlement":null,"area":"forearm","topics":["muscle_building"]}'::jsonb),
  (68, '{"workout":"glute-beginner","focus":"lower_body","difficulty":"beginner","sort_order":7,"entitlement":null,"area":"glute","topics":["muscle_building","keep_fit"]}'::jsonb),
  (69, '{"workout":"glute-intermediate","focus":"lower_body","difficulty":"intermediate","sort_order":5,"entitlement":null,"area":"glute","topics":["muscle_building"]}'::jsonb),
  (70, '{"workout":"glute-advanced","focus":"lower_body","difficulty":"advanced","sort_order":2,"entitlement":null,"area":"glute","topics":["muscle_building"]}'::jsonb);

select * from private.import_free_workout_listings(
  (select manifest from azm_listing_manifest),
  jsonb_build_object('listings', (select jsonb_agg(entry order by ordinal) from azm_listing_entries)),
  coalesce(current_setting('azm.import_dry_run', true), 'off') in ('on', 'true', '1'));
