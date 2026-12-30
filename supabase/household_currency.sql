alter table public.households
  add column if not exists currency_code text;
