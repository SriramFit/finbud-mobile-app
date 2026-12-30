-- Family Accounts — shared household schema for Supabase.
-- Paste this whole file into Supabase → SQL Editor → Run. It is safe to run
-- again: tables, indexes, policies and functions are all recreated cleanly.
--
-- Model: one household → many signed-in people → shared members (Priya, Sri)
-- and ledger entries. The app assumes one household per account.

create table if not exists public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.household_members (
  household_id uuid not null references public.households (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  email text not null default '',
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id)
);

create table if not exists public.household_invites (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  email text not null,
  invited_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  accepted_at timestamptz
);

create unique index if not exists household_invites_email_key
  on public.household_invites (household_id, lower(email));

create table if not exists public.members (
  household_id uuid not null references public.households (id) on delete cascade,
  id text not null,
  name text not null,
  color bigint not null default 4279138915,
  opening_bank_cents bigint not null default 0,
  opening_card_cents bigint not null default 0,
  opening_date date not null,
  sort_order integer not null default 0,
  archived boolean not null default false,
  email text,
  shared_with_household boolean not null default true,
  created_by_email text,
  updated_at timestamptz not null default now(),
  primary key (household_id, id)
);

create table if not exists public.entries (
  household_id uuid not null references public.households (id) on delete cascade,
  id text not null,
  member_id text not null,
  paid_by_member_id text,
  date date not null,
  particulars text not null,
  type text not null check (type in ('income', 'expense', 'cardPayment')),
  account text not null check (account in ('bank', 'card')),
  amount_cents bigint not null check (amount_cents > 0),
  category text,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (household_id, id),
  constraint entries_member_fk foreign key (household_id, member_id)
    references public.members (household_id, id) on delete cascade
);

create index if not exists entries_household_date_idx
  on public.entries (household_id, date desc);
create index if not exists household_members_user_idx
  on public.household_members (user_id);
-- One shared household per user/account to prevent duplicate ledgers.
create unique index if not exists household_members_one_per_user
  on public.household_members (user_id);

-- Custom categories are household-level (not per-person or per-device), so a
-- category added on one phone appears on the other. Built-in categories live
-- in the app and are never stored here.
create table if not exists public.household_categories (
  household_id uuid not null references public.households (id) on delete cascade,
  kind text not null check (kind in ('expense', 'income', 'card_payment')),
  name text not null check (char_length(btrim(name)) > 0),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (household_id, kind, name)
);

-- Monthly budgets are household-level so both devices see the same limits.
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

-- Audit log for security-sensitive actions. Clients cannot insert directly.
create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  household_id uuid references public.households(id) on delete set null,
  actor_user_id uuid references auth.users(id) on delete set null,
  actor_email text not null default '',
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists audit_logs_household_created_idx
  on public.audit_logs (household_id, created_at desc);

alter table public.audit_logs enable row level security;
drop policy if exists audit_logs_read on public.audit_logs;
create policy audit_logs_read on public.audit_logs
  for select using (household_id is not null and public.is_household_member(household_id));

create or replace function public.log_audit(
  p_household_id uuid,
  p_action text,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.audit_logs (household_id, actor_user_id, actor_email, action, details)
  values (
    p_household_id,
    auth.uid(),
    lower(coalesce(auth.jwt() ->> 'email', '')),
    p_action,
    coalesce(p_details, '{}'::jsonb)
  );
end;
$$;

-- Keep updated_at fresh so a later sync can tell which row is newer.
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists members_touch on public.members;
create trigger members_touch
  before update on public.members
  for each row execute function public.touch_updated_at();

drop trigger if exists entries_touch on public.entries;
create trigger entries_touch
  before update on public.entries
  for each row execute function public.touch_updated_at();

-- Membership check used by every policy. SECURITY DEFINER so the lookup itself
-- is not blocked by household_members' own policy.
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

alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.household_invites enable row level security;
alter table public.members enable row level security;
alter table public.entries enable row level security;
alter table public.household_categories enable row level security;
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
  updated_by uuid references auth.users (id) on delete set null,
  primary key (household_id, id)
);
create index if not exists household_recurring_rules_next_run_idx
  on public.household_recurring_rules (household_id, next_run_date);

alter table public.household_budgets enable row level security;
alter table public.household_recurring_rules enable row level security;

drop policy if exists households_read on public.households;
create policy households_read on public.households
  for select using (owner_id = auth.uid() or public.is_household_member(id));

drop policy if exists households_insert on public.households;
create policy households_insert on public.households
  for insert with check (owner_id = auth.uid());

drop policy if exists households_update on public.households;
create policy households_update on public.households
  for update using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

drop policy if exists households_delete on public.households;
create policy households_delete on public.households
  for delete using (owner_id = auth.uid());

drop policy if exists household_members_read on public.household_members;
create policy household_members_read on public.household_members
  for select using (public.is_household_member(household_id));

drop policy if exists household_members_leave on public.household_members;
create policy household_members_leave on public.household_members
  for delete using (user_id = auth.uid());

drop policy if exists household_invites_read on public.household_invites;
create policy household_invites_read on public.household_invites
  for select using (public.is_household_member(household_id));

drop policy if exists members_all on public.members;
create policy members_all on public.members
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

drop policy if exists entries_all on public.entries;
create policy entries_all on public.entries
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

drop policy if exists household_categories_all on public.household_categories;
create policy household_categories_all on public.household_categories
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

drop policy if exists household_recurring_rules_all on public.household_recurring_rules;
create policy household_recurring_rules_all on public.household_recurring_rules
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

drop policy if exists household_budgets_all on public.household_budgets;
create policy household_budgets_all on public.household_budgets
  for all using (public.is_household_member(household_id))
  with check (public.is_household_member(household_id));

grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on
  public.households,
  public.household_members,
  public.household_invites,
  public.members,
  public.entries,
  public.household_categories,
  public.household_budgets,
  public.household_recurring_rules
to authenticated;

-- Create the caller's household and make them its owner.
create or replace function public.create_household(p_name text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_name text := coalesce(nullif(trim(p_name), ''), 'Our household');
  v_existing uuid;
  v_invite boolean;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select household_id into v_existing
  from public.household_members
  where user_id = auth.uid()
  limit 1;
  if v_existing is not null then
    raise exception 'You are already in a household. Use it or accept an invite instead of creating another.';
  end if;

  select exists (
    select 1 from public.household_invites
    where lower(email) = v_email and accepted_at is null
  ) into v_invite;
  if v_invite then
    raise exception 'You have a pending invitation. Accept it to join the shared household instead of creating a new one.';
  end if;

  insert into public.households (name, owner_id)
  values (v_name, auth.uid())
  returning id into v_id;

  insert into public.household_members (household_id, user_id, email, role)
  values (v_id, auth.uid(), v_email, 'owner');

  return v_id;
end;
$$;

-- Invite a Gmail address to the caller's household. Re-inviting refreshes the
-- pending invitation instead of duplicating it.
create or replace function public.create_invite(p_email text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
  v_id uuid;
  v_email text := lower(trim(p_email));
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;
  if v_email = '' or position('@' in v_email) = 0 then
    raise exception 'Enter a valid email address';
  end if;

  select household_id into v_household
  from public.household_members
  where user_id = auth.uid()
  order by joined_at
  limit 1;

  if v_household is null then
    raise exception 'Create or join a household first';
  end if;

  insert into public.household_invites (household_id, email, invited_by)
  values (v_household, v_email, auth.uid())
  on conflict (household_id, lower(email)) do update
    set invited_by = excluded.invited_by,
        created_at = now(),
        accepted_at = null
  returning id into v_id;

  return v_id;
end;
$$;

-- Invitations addressed to the signed-in email.
create or replace function public.my_invites()
returns table (
  invite_id uuid,
  household_id uuid,
  household_name text,
  invited_by_email text,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    i.id,
    i.household_id,
    h.name,
    coalesce(u.email, ''),
    i.created_at
  from public.household_invites i
  join public.households h on h.id = i.household_id
  left join auth.users u on u.id = i.invited_by
  where lower(i.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
    and i.accepted_at is null
  order by i.created_at desc;
$$;

-- Join the household behind an invitation sent to this exact email address.
-- If the invitee is already an owner/member of another household, merge that
-- household's ledger (member profiles/entries) into the inviter's household so
-- the inviter's household becomes the final shared ledger for both.
create or replace function public.accept_invite(p_invite_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
  v_email text;
  v_user_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_existing uuid;
  r record;
  v_target_member_id text;
  v_new_member_id text;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select household_id, lower(email)
  into v_household, v_email
  from public.household_invites
  where id = p_invite_id
    and accepted_at is null;

  if v_household is null then
    raise exception 'This invitation is no longer available';
  end if;
  if v_email <> v_user_email then
    raise exception 'This invitation belongs to a different email address';
  end if;

  select household_id into v_existing
  from public.household_members
  where user_id = auth.uid()
  limit 1;

  if v_existing is not null and v_existing <> v_household then
    -- Merge invitee's existing household into inviter's (target) household.
    create temporary table if not exists _member_map (
      source_id text primary key,
      target_id text not null
    ) on commit drop;
    truncate _member_map;

    for r in
      select id, name, color, opening_bank_cents, opening_card_cents,
             opening_date, sort_order, archived, email, shared_with_household, created_by_email
      from public.members
      where household_id = v_existing
      order by sort_order, id
    loop
      v_target_member_id := null;
      if r.email is not null and trim(r.email) <> '' then
        select id into v_target_member_id
        from public.members
        where household_id = v_household
          and lower(email) = lower(r.email)
        limit 1;
      end if;

      if v_target_member_id is not null then
        insert into _member_map(source_id, target_id)
        values (r.id, v_target_member_id)
        on conflict (source_id) do nothing;
      else
        v_new_member_id := r.id;
        if exists (
          select 1 from public.members
          where household_id = v_household and id = v_new_member_id
        ) then
          v_new_member_id := r.id || '-m' || substr(md5(v_existing::text || r.id), 1, 6);
        end if;
        insert into public.members (
          household_id, id, name, color, opening_bank_cents, opening_card_cents,
          opening_date, sort_order, archived, email, shared_with_household, created_by_email
        ) values (
          v_household, v_new_member_id, r.name, r.color, r.opening_bank_cents,
          r.opening_card_cents, r.opening_date, r.sort_order, r.archived, r.email, r.shared_with_household, r.created_by_email
        );
        insert into _member_map(source_id, target_id)
        values (r.id, v_new_member_id)
        on conflict (source_id) do nothing;
      end if;
    end loop;

    update public.entries e
    set household_id = v_household,
        member_id = m.target_id
    from _member_map m
    where e.household_id = v_existing
      and e.member_id = m.source_id;

    delete from public.household_members
    where household_id = v_existing and user_id = auth.uid();
    delete from public.households where id = v_existing;
  end if;

  insert into public.household_members (household_id, user_id, email, role)
  values (v_household, auth.uid(), v_user_email, 'member')
  on conflict (household_id, user_id) do nothing;

  update public.household_invites
  set accepted_at = now()
  where id = p_invite_id;

  perform public.log_audit(v_household, 'invite.accept', jsonb_build_object('invite_id', p_invite_id));
end;
$$;

-- Non-owners can leave; owners should disconnect or delete the project data.
create or replace function public.leave_household()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
  v_is_owner boolean;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select household_id into v_household
  from public.household_members
  where user_id = auth.uid()
  order by joined_at
  limit 1;

  if v_household is null then
    return;
  end if;

  select (owner_id = auth.uid()) into v_is_owner
  from public.households
  where id = v_household;

  if v_is_owner then
    raise exception 'The owner cannot leave the household. Disconnect instead.';
  end if;

  delete from public.household_members
  where household_id = v_household
    and user_id = auth.uid();

  perform public.log_audit(v_household, 'household.leave', '{}'::jsonb);
end;
$$;

-- Atomic full-ledger upload. Used when creating a household, loading the
-- sample month, erasing everything, and seeding an empty household.
create or replace function public.replace_ledger(p_members jsonb, p_entries jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select household_id into v_household
  from public.household_members
  where user_id = auth.uid()
  order by joined_at
  limit 1;

  if v_household is null then
    raise exception 'Create or join a household first';
  end if;

  delete from public.entries where household_id = v_household;
  delete from public.members where household_id = v_household;

  insert into public.members (
    household_id, id, name, color,
    opening_bank_cents, opening_card_cents, opening_date, sort_order, archived,
    email, shared_with_household, created_by_email
  )
  select
    v_household,
    m ->> 'id',
    m ->> 'name',
    coalesce((m ->> 'color')::bigint, 4279138915),
    coalesce((m ->> 'opening_bank_cents')::bigint, 0),
    coalesce((m ->> 'opening_card_cents')::bigint, 0),
    (m ->> 'opening_date')::date,
    coalesce((m ->> 'sort_order')::int, 0),
    coalesce((m ->> 'archived')::boolean, false),
    nullif(m ->> 'email', ''),
    coalesce((m ->> 'shared_with_household')::boolean, true),
    nullif(m ->> 'created_by_email', '')
  from jsonb_array_elements(coalesce(p_members, '[]'::jsonb)) as m;

  insert into public.entries (
    household_id, id, member_id, paid_by_member_id, date, particulars,
    type, account, amount_cents, category, note, created_at
  )
  select
    v_household,
    e ->> 'id',
    e ->> 'member_id',
    nullif(e ->> 'paid_by_member_id', ''),
    (e ->> 'date')::date,
    e ->> 'particulars',
    e ->> 'type',
    e ->> 'account',
    (e ->> 'amount_cents')::bigint,
    nullif(e ->> 'category', ''),
    nullif(e ->> 'note', ''),
    coalesce((e ->> 'created_at')::timestamptz, now())
  from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) as e;

  perform public.log_audit(v_household, 'ledger.replace', jsonb_build_object(
    'members', jsonb_array_length(coalesce(p_members, '[]'::jsonb)),
    'entries', jsonb_array_length(coalesce(p_entries, '[]'::jsonb))
  ));
end;
$$;

grant execute on function public.is_household_member(uuid) to authenticated;
grant execute on function public.create_household(text) to authenticated;
grant execute on function public.create_invite(text) to authenticated;
grant execute on function public.my_invites() to authenticated;
grant execute on function public.accept_invite(uuid) to authenticated;
grant execute on function public.leave_household() to authenticated;
grant execute on function public.log_audit(uuid, text, jsonb) to authenticated;
revoke all on function public.log_audit(uuid, text, jsonb) from public, anon;

-- Decline an invitation addressed to the signed-in email.
create or replace function public.decline_invite(p_invite_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_household uuid;
begin
  if auth.uid() is null then
    raise exception 'Sign in first';
  end if;

  select household_id into v_household
  from public.household_invites
  where id = p_invite_id
    and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''));

  delete from public.household_invites
  where id = p_invite_id
    and lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''));

  if v_household is not null then
    perform public.log_audit(v_household, 'invite.decline', jsonb_build_object('invite_id', p_invite_id));
  end if;
end;
$$;

grant execute on function public.decline_invite(uuid) to authenticated;

-- Enable the row-change stream used to refresh other devices immediately.
-- Keep the default replica identity so DELETE events do not expose full old
-- ledger rows; inserts and updates still carry the household filter.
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
      and tablename = 'entries'
  ) then
    execute 'alter publication supabase_realtime add table public.entries';
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'members'
  ) then
    execute 'alter publication supabase_realtime add table public.members';
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'household_categories'
  ) then
    execute 'alter publication supabase_realtime add table public.household_categories';
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'household_budgets'
  ) then
    execute 'alter publication supabase_realtime add table public.household_budgets';
  end if;
  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'household_recurring_rules'
  ) then
    execute 'alter publication supabase_realtime add table public.household_recurring_rules';
  end if;
end;
$$;

-- Remove insecure legacy function (it allowed confirming arbitrary emails).
revoke all on function public.confirm_user(text) from public, anon, authenticated;
revoke all on function public.confirm_user(uuid) from public, anon, authenticated;
drop function if exists public.confirm_user(text);
drop function if exists public.confirm_user(uuid);
