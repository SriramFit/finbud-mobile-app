-- FinBud: shared household budgets (global for household members).
--
-- Paste this whole file into Supabase Dashboard -> SQL Editor -> Run, once.
-- Safe to run again (idempotent).

create table if not exists public.household_budgets (
  household_id uuid not null references public.households (id) on delete cascade,
  id text not null,
  member_id text,
  category text not null check (char_length(btrim(category)) > 0),
  monthly_limit_cents bigint not null check (monthly_limit_cents > 0),
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  updated_by uuid references auth.users (id) on delete set null,
  primary key (household_id, id)
);
alter table public.household_budgets add column if not exists deleted_at timestamptz;

alter table public.household_budgets enable row level security;

drop policy if exists household_budgets_all on public.household_budgets;
create policy household_budgets_all on public.household_budgets
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

grant select, insert, update, delete on public.household_budgets to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'household_budgets'
    ) then
      execute 'alter publication supabase_realtime add table public.household_budgets';
    end if;
  end if;
end;
$$;
