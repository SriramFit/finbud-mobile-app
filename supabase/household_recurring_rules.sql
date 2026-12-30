-- FinBud: shared household recurring transaction rules.
--
-- Paste this whole file into Supabase Dashboard -> SQL Editor -> Run, once.
-- Safe to run again (idempotent).

create table if not exists public.household_recurring_rules (
  household_id uuid not null references public.households (id) on delete cascade,
  id text not null,
  member_id text not null,
  paid_by_member_id text,
  particulars text not null check (char_length(btrim(particulars)) > 0),
  type text not null check (type in ('income', 'expense', 'cardPayment')),
  account text not null check (account in ('bank', 'card')),
  amount_cents bigint not null check (amount_cents > 0),
  category text,
  note text,
  frequency text not null check (frequency in ('monthly', 'biweekly', 'weekly')),
  day_of_month integer not null check (day_of_month between 1 and 31),
  next_run_date date not null,
  last_generated_date date,
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  updated_by uuid references auth.users (id) on delete set null,
  primary key (household_id, id)
);

create index if not exists household_recurring_rules_next_run_idx
  on public.household_recurring_rules (household_id, next_run_date);
alter table public.household_recurring_rules add column if not exists deleted_at timestamptz;

alter table public.household_recurring_rules enable row level security;

drop policy if exists household_recurring_rules_all on public.household_recurring_rules;
create policy household_recurring_rules_all on public.household_recurring_rules
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

grant select, insert, update, delete on public.household_recurring_rules to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'household_recurring_rules'
    ) then
      execute 'alter publication supabase_realtime add table public.household_recurring_rules';
    end if;
  end if;
end;
$$;
