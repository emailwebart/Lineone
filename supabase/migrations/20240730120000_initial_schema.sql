-- ============================================================
-- Lineone Ops - Complete Schema + RLS + Idempotent Seed
-- Safe to re-run (idempotent)
-- ============================================================

-- Extensions (for gen_random_uuid)
create extension if not exists pgcrypto;

-- =========================
-- Types
-- =========================
do $$
begin
  if not exists (select 1 from pg_type where typname = 'user_role') then
    create type public.user_role as enum ('admin','it','viewer');
  end if;
  if not exists (select 1 from pg_type where typname = 'attachment_entity') then
    create type public.attachment_entity as enum ('purchase','sale');
  end if;
end$$;

-- =========================
-- Core Tables
-- =========================
create table if not exists public.currencies (
  code text primary key,
  name text not null
);

create table if not exists public.fx_rates (
  rate_date date not null,
  from_code text not null references public.currencies(code),
  to_code   text not null references public.currencies(code),
  rate numeric(18,8) not null check (rate > 0),
  primary key (rate_date, from_code, to_code)
);

create table if not exists public.vendors (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  contact_email text,
  currency_code text not null references public.currencies(code) default 'USD',
  created_at timestamptz not null default now()
);

create table if not exists public.clients (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  contact_email text,
  billing_currency_code text not null references public.currencies(code) default 'USD',
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role public.user_role not null default 'viewer',
  created_at timestamptz not null default now()
);

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(),
  vendor_id uuid not null references public.vendors(id),
  deal_date date not null,
  minutes numeric(18,4) not null check (minutes > 0),
  rate_per_min numeric(18,6) not null check (rate_per_min >= 0),
  currency_code text not null references public.currencies(code) default 'USD',
  notes text,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id),
  amount numeric(28,8) generated always as (minutes * rate_per_min) stored
);

create table if not exists public.minute_pools (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null unique references public.purchases(id) on delete cascade,
  vendor_id uuid not null references public.vendors(id),
  minutes_purchased numeric(18,4) not null,
  minutes_remaining numeric(18,4) not null,
  created_at timestamptz not null default now()
);

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.clients(id),
  deal_date date not null,
  minutes numeric(18,4) not null check (minutes > 0),
  rate_per_min numeric(18,6) not null check (rate_per_min >= 0),
  currency_code text not null references public.currencies(code) default 'USD',
  notes text,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id),
  amount numeric(28,8) generated always as (minutes * rate_per_min) stored
);

create table if not exists public.sale_allocations (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  pool_id uuid not null references public.minute_pools(id),
  minutes_allocated numeric(18,4) not null check (minutes_allocated > 0),
  unique (sale_id, pool_id)
);

create table if not exists public.attachments (
  id uuid primary key default gen_random_uuid(),
  entity_type public.attachment_entity not null,
  entity_id uuid not null,
  storage_key text not null,
  uploaded_at timestamptz not null default now(),
  uploaded_by uuid references auth.users(id)
);

create table if not exists public.event_log (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  actor uuid references auth.users(id),
  action text not null,
  entity_type text,
  entity_id uuid,
  meta jsonb
);

-- Natural uniqueness for idempotent seeds
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'purchases_natural_uniq'
  ) then
    alter table public.purchases
      add constraint purchases_natural_uniq
      unique (vendor_id, deal_date, minutes, rate_per_min, currency_code);
  end if;

  if not exists (
    select 1 from pg_constraint where conname = 'sales_natural_uniq'
  ) then
    alter table public.sales
      add constraint sales_natural_uniq
      unique (client_id, deal_date, minutes, rate_per_min, currency_code);
  end if;
end$$;

-- Indexes for reporting speed
create index if not exists idx_purchases_deal_date on public.purchases (deal_date);
create index if not exists idx_sales_deal_date on public.sales (deal_date);
create index if not exists idx_purchases_vendor on public.purchases (vendor_id);
create index if not exists idx_sales_client on public.sales (client_id);

-- =========================
-- Functions & Triggers
-- =========================
create or replace function public.get_user_role()
returns public.user_role
language plpgsql
security definer
as $$
declare out_role public.user_role;
begin
  -- Switch to security definer so we can read the profiles table
  set role postgres;
  select role into out_role
  from public.profiles
  where user_id = auth.uid();
  reset role;
  return out_role;
end$$;

-- Function to create a profile for a new user
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
as $$
begin
  insert into public.profiles (user_id, role)
  values (new.id, 'viewer');
  return new;
end;
$$;

-- Trigger to call the function when a new user is added to auth.users
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- Idempotent: create minute pool after purchase (skip if exists)
create or replace function public.create_minute_pool_on_purchase()
returns trigger
language plpgsql
as $$
begin
  insert into public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
  values (new.id, new.vendor_id, new.minutes, new.minutes, new.created_at)
  on conflict (purchase_id) do nothing;
  return new;
end$$;

drop trigger if exists trg_purchase_make_pool on public.purchases;
create trigger trg_purchase_make_pool
after insert on public.purchases
for each row execute function public.create_minute_pool_on_purchase();

-- Deplete pool; prevent oversell
create or replace function public.handle_sale_allocation()
returns trigger
language plpgsql
as $$
declare remaining numeric(18,4);
begin
  select minutes_remaining into remaining
  from public.minute_pools
  where id = new.pool_id
  for update;

  if remaining is null then
    raise exception 'Pool % not found', new.pool_id;
  end if;

  if remaining < new.minutes_allocated then
    raise exception 'Insufficient minutes in pool % (remaining=%, requested=%)',
      new.pool_id, remaining, new.minutes_allocated;
  end if;

  update public.minute_pools
  set minutes_remaining = minutes_remaining - new.minutes_allocated
  where id = new.pool_id;

  return new;
end$$;

drop trigger if exists trg_allocation_deplete on public.sale_allocations;
create trigger trg_allocation_deplete
before insert on public.sale_allocations
for each row execute function public.handle_sale_allocation();

-- =========================
-- Reporting Views
-- =========================
drop view if exists public.daily_summary;
drop view if exists public.daily_gross_profit;
drop view if exists public.client_pnl;
drop view if exists public.vendor_pnl;

create view public.vendor_pnl as
select
  p.vendor_id,
  v.name,
  date(p.deal_date) as day,
  sum(p.minutes) as minutes_bought,
  sum(p.amount) as total_cost,
  case when sum(p.minutes) = 0 then null else sum(p.amount)/sum(p.minutes) end as avg_cost_per_min
from public.purchases p
join public.vendors v on v.id = p.vendor_id
group by p.vendor_id, v.name, date(p.deal_date);

create view public.client_pnl as
select
  s.client_id,
  c.name,
  date(s.deal_date) as day,
  sum(s.minutes) as minutes_sold,
  sum(s.amount) as revenue,
  case when sum(s.minutes) = 0 then null else sum(s.amount)/sum(s.minutes) end as avg_sell_rate
from public.sales s
join public.clients c on c.id = s.client_id
group by s.client_id, c.name, date(s.deal_date);

create view public.daily_gross_profit as
with ds as (
  select
    s.id as sale_id,
    s.deal_date,
    sa.minutes_allocated,
    p.rate_per_min as cost_per_min,
    s.rate_per_min as sale_rate_per_min,
    (select rate from public.fx_rates
      where from_code = p.currency_code and to_code = 'USD' and rate_date <= s.deal_date
      order by rate_date desc limit 1) as purchase_fx_rate,
    (select rate from public.fx_rates
      where from_code = s.currency_code and to_code = 'USD' and rate_date <= s.deal_date
      order by rate_date desc limit 1) as sale_fx_rate
  from public.sales s
  join public.sale_allocations sa on sa.sale_id = s.id
  join public.minute_pools mp on mp.id = sa.pool_id
  join public.purchases p on p.id = mp.purchase_id
),
calc as (
  select
    deal_date,
    (minutes_allocated * cost_per_min * coalesce(purchase_fx_rate, 1)) as cogs_usd,
    (minutes_allocated * sale_rate_per_min * coalesce(sale_fx_rate, 1)) as revenue_usd
  from ds
)
select
  date(deal_date) as day,
  sum(revenue_usd) as revenue,
  sum(cogs_usd) as cogs,
  sum(revenue_usd - cogs_usd) as gross_profit
from calc
group by date(deal_date)
order by day desc;

create view public.daily_summary as
with sales_summary as (
  select
    date(deal_date) as day,
    count(distinct client_id) as clients_served,
    sum(minutes) as minutes_sold,
    sum(amount * coalesce((select rate from public.fx_rates
                           where from_code = currency_code and to_code = 'USD' and rate_date <= deal_date
                           order by rate_date desc limit 1), 1)) as revenue_native
  from public.sales
  group by date(deal_date)
),
purchases_summary as (
  select
    date(deal_date) as day,
    count(distinct vendor_id) as vendors_used,
    sum(minutes) as minutes_purchased,
    sum(amount * coalesce((select rate from public.fx_rates
                           where from_code = currency_code and to_code = 'USD' and rate_date <= deal_date
                           order by rate_date desc limit 1), 1)) as total_cogs_native
  from public.purchases
  group by date(deal_date)
)
select
  coalesce(ss.day, ps.day) as day,
  ss.clients_served,
  ps.vendors_used,
  ss.minutes_sold,
  ps.minutes_purchased,
  ss.revenue_native,
  ps.total_cogs_native
from sales_summary ss
full outer join purchases_summary ps on ps.day = ss.day
order by day desc;

-- =========================
-- Row Level Security (RLS)
-- =========================

alter table public.profiles enable row level security;
alter table public.vendors enable row level security;
alter table public.clients enable row level security;
alter table public.purchases enable row level security;
alter table public.sales enable row level security;
alter table public.minute_pools enable row level security;
alter table public.sale_allocations enable row level security;
alter table public.attachments enable row level security;

-- PROFILES
drop policy if exists profiles_self_view on public.profiles;
create policy profiles_self_view on public.profiles
for select using (auth.uid() = user_id);

drop policy if exists profiles_admin_view on public.profiles;
create policy profiles_admin_view on public.profiles
for select using (public.get_user_role() = 'admin');

drop policy if exists profiles_admin_insert on public.profiles;
create policy profiles_admin_insert on public.profiles
for insert with check (public.get_user_role() = 'admin');

drop policy if exists profiles_admin_update on public.profiles;
create policy profiles_admin_update on public.profiles
for update using (public.get_user_role() = 'admin');


-- VENDORS
drop policy if exists vendors_select on public.vendors;
create policy vendors_select on public.vendors
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists vendors_insert on public.vendors;
create policy vendors_insert on public.vendors
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists vendors_update on public.vendors;
create policy vendors_update on public.vendors
for update using (public.get_user_role() in ('admin','it'));

drop policy if exists vendors_delete on public.vendors;
create policy vendors_delete on public.vendors
for delete using (public.get_user_role() in ('admin','it'));


-- CLIENTS
drop policy if exists clients_select on public.clients;
create policy clients_select on public.clients
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists clients_insert on public.clients;
create policy clients_insert on public.clients
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists clients_update on public.clients;
create policy clients_update on public.clients
for update using (public.get_user_role() in ('admin','it'));

drop policy if exists clients_delete on public.clients;
create policy clients_delete on public.clients
for delete using (public.get_user_role() in ('admin','it'));


-- PURCHASES
drop policy if exists purchases_select on public.purchases;
create policy purchases_select on public.purchases
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists purchases_insert on public.purchases;
create policy purchases_insert on public.purchases
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists purchases_delete on public.purchases;
create policy purchases_delete on public.purchases
for delete using (public.get_user_role() in ('admin','it'));


-- SALES
drop policy if exists sales_select on public.sales;
create policy sales_select on public.sales
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists sales_insert on public.sales;
create policy sales_insert on public.sales
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists sales_delete on public.sales;
create policy sales_delete on public.sales
for delete using (public.get_user_role() in ('admin','it'));


-- MINUTE POOLS (read-only in app)
drop policy if exists pools_select on public.minute_pools;
create policy pools_select on public.minute_pools
for select using (public.get_user_role() in ('admin','it','viewer'));


-- SALE ALLOCATIONS (read-only in app)
drop policy if exists sale_alloc_select on public.sale_allocations;
create policy sale_alloc_select on public.sale_allocations
for select using (public.get_user_role() in ('admin','it','viewer'));


-- ATTACHMENTS
drop policy if exists attachments_select on public.attachments;
create policy attachments_select on public.attachments
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists attachments_insert on public.attachments;
create policy attachments_insert on public.attachments
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists attachments_delete on public.attachments;
create policy attachments_delete on public.attachments
for delete using (public.get_user_role() in ('admin','it'));


-- =========================
-- Storage policies
-- =========================
-- NOTE: Requires a private bucket named 'lineone-ops' in Supabase Storage.
set role supabase_storage_admin;

drop policy if exists lineone_read on storage.objects;
create policy lineone_read
on storage.objects for select
using (bucket_id = 'lineone-ops');

drop policy if exists lineone_write on storage.objects;
create policy lineone_write
on storage.objects for all
using (bucket_id = 'lineone-ops' and public.get_user_role() in ('admin','it'))
with check (bucket_id = 'lineone-ops' and public.get_user_role() in ('admin','it'));

reset role;
