-- AZM enum types (docs/architecture/DATA_MODEL.md, "Enum types").
-- Values are append-only after release; renaming or removing a value needs a forward migration and an RFC note.

create type public.locale_code as enum ('ar', 'en');
create type public.unit_system as enum ('metric', 'imperial');
create type public.fitness_level as enum ('beginner', 'intermediate', 'advanced');
create type public.release_status as enum ('draft', 'published', 'retired');
create type public.translation_source_kind as enum ('authored', 'translated', 'imported');
create type public.media_kind as enum ('image', 'video');
create type public.media_role as enum ('primary_image', 'primary_video', 'thumbnail');
create type public.storage_provider as enum ('supabase_storage', 'bundled_placeholder');
create type public.media_license_kind as enum ('azm_proprietary', 'development_placeholder');
create type public.equipment_requirement as enum ('required', 'optional');
create type public.muscle_role as enum ('primary', 'secondary');
create type public.block_kind as enum ('warmup', 'straight', 'circuit', 'cooldown');
create type public.target_kind as enum ('reps', 'duration', 'distance');
create type public.enrollment_status as enum ('active', 'completed', 'abandoned');
create type public.session_status as enum ('active', 'completed', 'abandoned');
create type public.set_completion_state as enum ('completed', 'skipped');
create type public.legal_document_kind as enum ('terms', 'privacy', 'health_notice', 'age_eligibility');
create type public.entitlement_source_type as enum ('manual_admin', 'promotion', 'billing_provider');
