-- FinBud: shared household custom categories (global for household members).
--
-- Paste this whole file into Supabase Dashboard -> SQL Editor -> Run, once.
-- Safe to run again (everything is idempotent).
--
-- Access rule: only signed-in people who belong to that household
-- (household_members) can read or write these rows, enforced by Row Level
-- Security. People outside the household see nothing and cannot write.
-- Both phones must be signed in to the same household for categories to
-- appear on both.

create table if not exists public.household_categories (
  household_id uuid not null references public.households (id) on delete cascade,
  kind text not null check (kind in ('expense', 'income', 'card_payment')),
  name text not null check (char_length(btrim(name)) > 0),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (household_id, kind, name)
);

-- Membership check used by the policy below (recreated harmlessly if the
-- main schema has not been applied yet).
create or replace function public.is_household_member(hid uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.household_members
    where household_id = hid
      and user_id = auth.uid()
  );
$$;

alter table public.household_categories enable row level security;

drop policy if exists household_categories_all on public.household_categories;
create policy household_categories_all on public.household_categories
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.household_categories
to authenticated;
grant execute on function public.is_household_member(uuid) to authenticated;

-- Realtime: other phones refresh as soon as a category is added/removed.
do $$
begin
  if not exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    execute 'create publication supabase_realtime';
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'household_categories'
  ) then
    execute 'alter publication supabase_realtime add table public.household_categories';
  end if;
end;
$$;
