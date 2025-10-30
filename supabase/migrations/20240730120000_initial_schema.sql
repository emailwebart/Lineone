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
  select role into out_role
  from public.profiles
  where user_id = auth.uid();
  return out_role;
end$$;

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

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (user_id, role)
  values (new.id, 'viewer');
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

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
drop policy if exists "Allow authenticated users to read their own profile" on public.profiles;
create policy "Allow authenticated users to read their own profile" on public.profiles
for select using (auth.uid() = user_id);

drop policy if exists "Allow admin users to manage all profiles" on public.profiles;
create policy "Allow admin users to manage all profiles" on public.profiles
for all using (get_user_role() = 'admin') with check (get_user_role() = 'admin');

-- VENDORS, CLIENTS, PURCHASES, SALES (Standard CRUD)
create or replace function setup_entity_policies(entity_name text)
returns void as $$
begin
  execute format('
    drop policy if exists "Allow all users to view %1$s" on public.%1$s;
    create policy "Allow all users to view %1$s"
    on public.%1$s for select
    using ( get_user_role() in (''admin'', ''it'', ''viewer'') );

    drop policy if exists "Allow admin/it to insert %1$s" on public.%1$s;
    create policy "Allow admin/it to insert %1$s"
    on public.%1$s for insert
    with check ( get_user_role() in (''admin'', ''it'') );

    drop policy if exists "Allow admin/it to update %1$s" on public.%1$s;
    create policy "Allow admin/it to update %1$s"
    on public.%1$s for update
    using ( get_user_role() in (''admin'', ''it'') );

    drop policy if exists "Allow admin/it to delete %1$s" on public.%1$s;
    create policy "Allow admin/it to delete %1$s"
    on public.%1$s for delete
    using ( get_user_role() in (''admin'', ''it'') );
  ', entity_name);
end;
$$ language plpgsql;

select setup_entity_policies('vendors');
select setup_entity_policies('clients');
select setup_entity_policies('purchases');
select setup_entity_policies('sales');
select setup_entity_policies('attachments');

-- READ-ONLY for viewers
create or replace function setup_readonly_policies(entity_name text)
returns void as $$
begin
  execute format('
    drop policy if exists "Allow all users to view %1$s" on public.%1$s;
    create policy "Allow all users to view %1$s"
    on public.%1$s for select
    using ( get_user_role() in (''admin'', ''it'', ''viewer'') );
  ', entity_name);
end;
$$ language plpgsql;

select setup_readonly_policies('minute_pools');
select setup_readonly_policies('sale_allocations');

-- =========================
-- Seed Data (idempotent)
-- =========================

-- Currencies
insert into public.currencies (code, name) values
  ('USD','United States Dollar'),
  ('EUR','Euro'),
  ('INR','Indian Rupee')
on conflict (code) do nothing;

-- Vendors
insert into public.vendors (id, name, contact_email, currency_code) values
  ('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'VOIP International','contact@voip-intl.com','USD'),
  ('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', 'Global Tel','sales@globaltel.com','EUR'),
  ('c1d2e3f4-5a6b-7c8d-9e0f-a1b2c3d4e5f6', 'Asia Connect','support@asiaconnect.net','INR')
on conflict (id) do update set name = excluded.name, contact_email = excluded.contact_email, currency_code = excluded.currency_code;

-- Clients
insert into public.clients (id, name, contact_email, billing_currency_code) values
  ('b1d2e3f4-5a6b-7c8d-9e0f-a1b2c3d4e5f6', 'Enterprise Connect','billing@enterpriseconnect.com','USD'),
  ('c2d3e4f5-6b7c-8d9e-0f1a-b2c3d4e5f6a7', 'Innovate Solutions','accounts@innovatesolutions.com','USD'),
  ('d3e4f5a6-7b8c-9d0e-1f2a-b3c4d5e6f7b8', 'Startup Hub','payments@startuphub.io','INR')
on conflict (id) do update set name = excluded.name, contact_email = excluded.contact_email, billing_currency_code = excluded.billing_currency_code;


-- Purchases (idempotent via unique constraint)
insert into public.purchases (vendor_id, deal_date, minutes, rate_per_min, currency_code) values
  ('a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000, 0.0100, 'USD'),
  ('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', '2024-07-22', 20000, 0.0095, 'EUR'),
  ('c1d2e3f4-5a6b-7c8d-9e0f-a1b2c3d4e5f6', '2024-07-25', 50000, 0.7500, 'INR')
on conflict on constraint purchases_natural_uniq do nothing;

-- Sales (idempotent via unique constraint)
insert into public.sales (client_id, deal_date, minutes, rate_per_min, currency_code) values
  ('b1d2e3f4-5a6b-7c8d-9e0f-a1b2c3d4e5f6', '2024-07-26', 5000, 0.0250, 'USD'),
  ('c2d3e4f5-6b7c-8d9e-0f1a-b2c3d4e5f6a7', '2024-07-27', 12000, 0.0240, 'USD'),
  ('d3e4f5a6-7b8c-9d0e-1f2a-b3c4d5e6f7b8', '2024-07-28', 30000, 1.8000, 'INR')
on conflict on constraint sales_natural_uniq do nothing;

-- Optional FX rates (for USD consolidation in views)
insert into public.fx_rates (rate_date, from_code, to_code, rate) values
  ('2024-07-20','EUR','USD',1.10),
  ('2024-07-22','EUR','USD',1.11),
  ('2024-07-25','EUR','USD',1.09),
  ('2024-07-20','INR','USD',0.012),
  ('2024-07-25','INR','USD',0.012)
on conflict (rate_date, from_code, to_code) do update set rate = excluded.rate;
