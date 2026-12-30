-- FinBud: add receipt storage path to entries table (idempotent)
alter table if exists public.entries
  add column if not exists receipt_storage_path text;
