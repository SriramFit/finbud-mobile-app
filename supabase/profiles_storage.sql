insert into storage.buckets (id, name, public)
values ('profiles', 'profiles', false)
on conflict (id) do nothing;

drop policy if exists "profiles_read_household" on storage.objects;
create policy "profiles_read_household" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'profiles'
    and public.is_household_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "profiles_insert_household" on storage.objects;
create policy "profiles_insert_household" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'profiles'
    and public.is_household_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "profiles_update_household" on storage.objects;
create policy "profiles_update_household" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'profiles'
    and public.is_household_member(((storage.foldername(name))[1])::uuid)
  )
  with check (
    bucket_id = 'profiles'
    and public.is_household_member(((storage.foldername(name))[1])::uuid)
  );

drop policy if exists "profiles_delete_household" on storage.objects;
create policy "profiles_delete_household" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'profiles'
    and public.is_household_member(((storage.foldername(name))[1])::uuid)
  );
