-- Additive migration: formalize conflict resolution (last-write-wins by updated_at + soft deletes).
-- Safe to rerun.

alter table public.members add column if not exists updated_at timestamptz not null default now();
alter table public.members add column if not exists deleted_at timestamptz;

alter table public.entries add column if not exists updated_at timestamptz not null default now();
alter table public.entries add column if not exists deleted_at timestamptz;

alter table public.household_categories add column if not exists updated_at timestamptz not null default now();
alter table public.household_categories add column if not exists deleted_at timestamptz;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists members_touch_updated_at on public.members;
create trigger members_touch_updated_at before update on public.members
for each row execute function public.touch_updated_at();

drop trigger if exists entries_touch_updated_at on public.entries;
create trigger entries_touch_updated_at before update on public.entries
for each row execute function public.touch_updated_at();

drop trigger if exists household_categories_touch_updated_at on public.household_categories;
create trigger household_categories_touch_updated_at before update on public.household_categories
for each row execute function public.touch_updated_at();
