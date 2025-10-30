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

-- Function and trigger to create a profile for a new user.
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

-- =========================
-- Reporting Views
-- =========================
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

drop view if exists public.client_pnl;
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

drop view if exists public.daily_gross_profit;
create or replace view public.daily_gross_profit as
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

drop view if exists public.daily_summary;
create or replace view public.daily_summary as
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
drop policy if exists "Allow authenticated users to view their own profile" on public.profiles;
create policy "Allow authenticated users to view their own profile" on public.profiles
for select using (auth.uid() = user_id);

drop policy if exists "Admins can view all profiles" on public.profiles;
create policy "Admins can view all profiles" on public.profiles
for select using (public.get_user_role() = 'admin');

drop policy if exists "Admins can insert profiles" on public.profiles;
create policy "Admins can insert profiles" on public.profiles
for insert with check (public.get_user_role() = 'admin');

drop policy if exists "Admins can update profiles" on public.profiles;
create policy "Admins can update profiles" on public.profiles
for update using (public.get_user_role() = 'admin');


-- VENDORS
drop policy if exists "Allow read access to all authenticated users" on public.vendors;
create policy "Allow read access to all authenticated users" on public.vendors
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists "Admins and IT can create vendors" on public.vendors;
create policy "Admins and IT can create vendors" on public.vendors
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can update vendors" on public.vendors;
create policy "Admins and IT can update vendors" on public.vendors
for update using (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can delete vendors" on public.vendors;
create policy "Admins and IT can delete vendors" on public.vendors
for delete using (public.get_user_role() in ('admin','it'));


-- CLIENTS
drop policy if exists "Allow read access to all authenticated users" on public.clients;
create policy "Allow read access to all authenticated users" on public.clients
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists "Admins and IT can create clients" on public.clients;
create policy "Admins and IT can create clients" on public.clients
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can update clients" on public.clients;
create policy "Admins and IT can update clients" on public.clients
for update using (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can delete clients" on public.clients;
create policy "Admins and IT can delete clients" on public.clients
for delete using (public.get_user_role() in ('admin','it'));


-- PURCHASES
drop policy if exists "Allow read access to all authenticated users" on public.purchases;
create policy "Allow read access to all authenticated users" on public.purchases
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists "Admins and IT can create purchases" on public.purchases;
create policy "Admins and IT can create purchases" on public.purchases
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can delete purchases" on public.purchases;
create policy "Admins and IT can delete purchases" on public.purchases
for delete using (public.get_user_role() in ('admin','it'));


-- SALES
drop policy if exists "Allow read access to all authenticated users" on public.sales;
create policy "Allow read access to all authenticated users" on public.sales
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists "Admins and IT can create sales" on public.sales;
create policy "Admins and IT can create sales" on public.sales
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can delete sales" on public.sales;
create policy "Admins and IT can delete sales" on public.sales
for delete using (public.get_user_role() in ('admin','it'));


-- MINUTE POOLS (read-only in app)
drop policy if exists "Allow read access to all authenticated users" on public.minute_pools;
create policy "Allow read access to all authenticated users" on public.minute_pools
for select using (public.get_user_role() in ('admin','it','viewer'));


-- SALE ALLOCATIONS (read-only in app)
drop policy if exists "Allow read access to all authenticated users" on public.sale_allocations;
create policy "Allow read access to all authenticated users" on public.sale_allocations
for select using (public.get_user_role() in ('admin','it','viewer'));


-- ATTACHMENTS
drop policy if exists "Allow read access to all authenticated users" on public.attachments;
create policy "Allow read access to all authenticated users" on public.attachments
for select using (public.get_user_role() in ('admin','it','viewer'));

drop policy if exists "Admins and IT can create attachments" on public.attachments;
create policy "Admins and IT can create attachments" on public.attachments
for insert with check (public.get_user_role() in ('admin','it'));

drop policy if exists "Admins and IT can delete attachments" on public.attachments;
create policy "Admins and IT can delete attachments" on public.attachments
for delete using (public.get_user_role() in ('admin','it'));


-- =========================
-- Storage Policies
-- =========================
-- These policies are best managed in the Supabase Dashboard under Storage -> Policies
-- This section is left here for documentation purposes.
--
-- Example Policies:
--
-- CREATE POLICY "Allow read access to authenticated users"
-- ON storage.objects FOR SELECT
-- USING ( bucket_id = 'lineone-ops' AND auth.role() = 'authenticated' );
--
-- CREATE POLICY "Allow insert for admins and IT"
-- ON storage.objects FOR INSERT
-- WITH CHECK ( bucket_id = 'lineone-ops' AND get_user_role() IN ('admin', 'it') );
--
-- CREATE POLICY "Allow updates for admins and IT"
-- ON storage.objects FOR UPDATE
-- USING ( bucket_id = 'lineone-ops' AND get_user_role() IN ('admin', 'it') );
--
-- CREATE POLICY "Allow deletes for admins and IT"
-- ON storage.objects FOR DELETE
-- USING ( bucket_id = 'lineone-ops' AND get_user_role() IN ('admin', 'it') );


-- =========================
-- Seed Data (idempotent)
-- =========================

-- Currencies
insert into public.currencies (code, name) values
  ('USD','United States Dollar'),
  ('EUR','Euro'),
  ('INR','Indian Rupee')
on conflict (code) do update set name = excluded.name;

-- Vendors
insert into public.vendors (name, contact_email, currency_code) values
  ('VOIP International','contact@voip-intl.com','USD'),
  ('Global Tel','sales@globaltel.com','EUR'),
  ('Asia Connect','support@asiaconnect.net','INR')
on conflict (name) do update set contact_email = excluded.contact_email, currency_code = excluded.currency_code;

-- Clients
insert into public.clients (name, contact_email, billing_currency_code) values
  ('Enterprise Connect','billing@enterpriseconnect.com','USD'),
  ('Innovate Solutions','accounts@innovatesolutions.com','USD'),
  ('Startup Hub','payments@startuphub.io','INR')
on conflict (name) do update set contact_email = excluded.contact_email, billing_currency_code = excluded.billing_currency_code;


-- Purchases (name -> id lookup; prevent dup via natural constraint)
with p as (
  select * from (values
    ('VOIP International'::text, date '2024-07-20', 10000.00::numeric, 0.0100::numeric, 'USD'::text, 'Standard morning purchase.'),
    ('Global Tel',               date '2024-07-22', 20000.00,           0.0095,          'EUR',        'Deal with European provider.'),
    ('Asia Connect',             date '2024-07-25', 50000.00,           0.7500,          'INR',        'Bulk purchase for local termination.')
  ) as t(vendor_name, deal_date, minutes, rate_per_min, currency_code, notes)
)
insert into public.purchases (vendor_id, deal_date, minutes, rate_per_min, currency_code, notes)
select v.id, p.deal_date, p.minutes, p.rate_per_min, p.currency_code, p.notes
from p
join public.vendors v on v.name = p.vendor_name
on conflict on constraint purchases_natural_uniq do nothing;

-- Sales (name -> id lookup; prevent dup via natural constraint)
with s as (
  select * from (values
    ('Enterprise Connect'::text, date '2024-07-26',  5000.00::numeric, 0.0250::numeric, 'USD'::text, 'Initial sale to new enterprise client.'),
    ('Innovate Solutions',       date '2024-07-27', 12000.00,          0.0240,          'USD',       'Follow-up sale for Innovate Solutions.'),
    ('Startup Hub',              date '2024-07-28', 30000.00,          1.8000,          'INR',       'Large volume for Startup Hub local traffic.')
  ) as t(client_name, deal_date, minutes, rate_per_min, currency_code, notes)
)
insert into public.sales (client_id, deal_date, minutes, rate_per_min, currency_code, notes)
select c.id, s.deal_date, s.minutes, s.rate_per_min, s.currency_code, s.notes
from s
join public.clients c on c.name = s.client_name
on conflict on constraint sales_natural_uniq do nothing;

-- Optional FX rates (for USD consolidation in views)
insert into public.fx_rates (rate_date, from_code, to_code, rate) values
  ('2024-07-20','EUR','USD',1.10),
  ('2024-07-22','EUR','USD',1.11),
  ('2024-07-25','EUR','USD',1.09),
  ('2024-07-20','INR','USD',0.012),
  ('2024-07-25','INR','USD',0.012)
on conflict (rate_date, from_code, to_code) do update set rate = excluded.rate;
