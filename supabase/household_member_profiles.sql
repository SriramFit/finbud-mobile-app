alter table public.household_members
  add column if not exists display_name text,
  add column if not exists phone text,
  add column if not exists photo_storage_path text,
  add column if not exists updated_at timestamptz default now();

drop policy if exists household_members_update_self on public.household_members;
create policy household_members_update_self on public.household_members
  for update
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Create a Supabase Storage bucket named "profiles" (private) in Dashboard.
-- Suggested policy: authenticated household members can read/write objects
-- under their household folder prefix.
