-- Types
-- =================================================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
        CREATE TYPE public.user_role AS ENUM ('admin', 'it', 'viewer');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'attachment_entity') THEN
        CREATE TYPE public.attachment_entity AS ENUM ('purchase', 'sale');
    END IF;
END$$;


-- Tables
-- =================================================================
CREATE TABLE IF NOT EXISTS public.currencies (
    code TEXT PRIMARY KEY NOT NULL,
    name TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS public.fx_rates (
    rate_date DATE NOT NULL,
    from_code TEXT NOT NULL REFERENCES public.currencies(code),
    to_code TEXT NOT NULL REFERENCES public.currencies(code),
    rate NUMERIC(12, 6) NOT NULL,
    PRIMARY KEY (rate_date, from_code, to_code)
);

CREATE TABLE IF NOT EXISTS public.vendors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_email TEXT,
    currency_code TEXT NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.clients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_email TEXT,
    billing_currency_code TEXT NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.profiles (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role user_role NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 2) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by UUID REFERENCES auth.users(id),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED
);

CREATE TABLE IF NOT EXISTS public.sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.clients(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 2) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_by UUID REFERENCES auth.users(id),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED
);

CREATE TABLE IF NOT EXISTS public.minute_pools (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    purchase_id UUID NOT NULL UNIQUE REFERENCES public.purchases(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    minutes_purchased NUMERIC(12, 2) NOT NULL,
    minutes_remaining NUMERIC(12, 2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.sale_allocations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    pool_id UUID NOT NULL REFERENCES public.minute_pools(id),
    minutes_allocated NUMERIC(12, 2) NOT NULL
);

CREATE TABLE IF NOT EXISTS public.attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type attachment_entity NOT NULL,
    entity_id UUID NOT NULL,
    storage_key TEXT NOT NULL,
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    uploaded_by UUID REFERENCES auth.users(id)
);

CREATE TABLE IF NOT EXISTS public.event_log (
    id BIGINT PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
    created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
    actor UUID REFERENCES auth.users(id),
    action TEXT NOT NULL,
    entity_type TEXT,
    entity_id UUID,
    meta JSONB
);

-- Functions
-- =================================================================
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS user_role AS $$
DECLARE
  user_role_output public.user_role;
BEGIN
  SELECT role INTO user_role_output FROM public.profiles WHERE user_id = auth.uid();
  RETURN user_role_output;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
  VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.created_at);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER AS $$
DECLARE
    pool_minutes_remaining NUMERIC;
BEGIN
    -- Get current remaining minutes from the referenced pool
    SELECT minutes_remaining INTO pool_minutes_remaining
    FROM public.minute_pools
    WHERE id = NEW.pool_id;

    -- Check if there are enough minutes
    IF pool_minutes_remaining < NEW.minutes_allocated THEN
        RAISE EXCEPTION 'Insufficient minutes in pool %: trying to allocate %, but only % available.', NEW.pool_id, NEW.minutes_allocated, pool_minutes_remaining;
    END IF;

    -- Update the minute pool
    UPDATE public.minute_pools
    SET minutes_remaining = minutes_remaining - NEW.minutes_allocated
    WHERE id = NEW.pool_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;


-- Triggers
-- =================================================================
DROP TRIGGER IF EXISTS after_purchase_create_pool ON public.purchases;
CREATE TRIGGER after_purchase_create_pool
AFTER INSERT ON public.purchases
FOR EACH ROW EXECUTE FUNCTION public.create_minute_pool_on_purchase();

DROP TRIGGER IF EXISTS before_sale_allocation_update_pool ON public.sale_allocations;
CREATE TRIGGER before_sale_allocation_update_pool
BEFORE INSERT ON public.sale_allocations
FOR EACH ROW EXECUTE FUNCTION public.handle_sale_allocation();


-- Views
-- =================================================================
DROP VIEW IF EXISTS public.vendor_pnl;
DROP VIEW IF EXISTS public.client_pnl;
DROP VIEW IF EXISTS public.daily_gross_profit;
DROP VIEW IF EXISTS public.daily_summary;

CREATE VIEW public.vendor_pnl AS
SELECT
  p.vendor_id,
  v.name,
  DATE(p.deal_date) AS day,
  SUM(p.minutes) AS minutes_bought,
  SUM(p.amount) AS total_cost,
  SUM(p.amount) / SUM(p.minutes) AS avg_cost_per_min
FROM purchases p
JOIN vendors v ON p.vendor_id = v.id
GROUP BY p.vendor_id, v.name, DATE(p.deal_date);

CREATE VIEW public.client_pnl AS
SELECT
  s.client_id,
  c.name,
  DATE(s.deal_date) AS day,
  SUM(s.minutes) AS minutes_sold,
  SUM(s.amount) AS revenue,
  SUM(s.amount) / SUM(s.minutes) AS avg_sell_rate
FROM sales s
JOIN clients c ON s.client_id = c.id
GROUP BY s.client_id, c.name, DATE(s.deal_date);


CREATE VIEW public.daily_gross_profit AS
WITH daily_sales AS (
  SELECT
    s.id AS sale_id,
    s.deal_date,
    sa.minutes_allocated,
    p.rate_per_min AS cost_per_min,
    s.rate_per_min AS sale_rate_per_min,
    -- Get latest FX rate for the deal date
    (SELECT rate FROM fx_rates WHERE from_code = p.currency_code AND to_code = 'USD' AND rate_date <= s.deal_date ORDER BY rate_date DESC LIMIT 1) AS purchase_fx_rate,
    (SELECT rate FROM fx_rates WHERE from_code = s.currency_code AND to_code = 'USD' AND rate_date <= s.deal_date ORDER BY rate_date DESC LIMIT 1) AS sale_fx_rate
  FROM sales s
  JOIN sale_allocations sa ON s.id = sa.sale_id
  JOIN minute_pools mp ON sa.pool_id = mp.id
  JOIN purchases p ON mp.purchase_id = p.id
),
daily_profit_calc AS (
  SELECT
    deal_date,
    -- Cost of Goods Sold for this portion of the sale in USD
    (minutes_allocated * cost_per_min * COALESCE(purchase_fx_rate, 1)) AS cogs_usd,
    -- Revenue for this portion of the sale in USD
    (minutes_allocated * sale_rate_per_min * COALESCE(sale_fx_rate, 1)) AS revenue_usd
  FROM daily_sales
)
SELECT
  DATE(deal_date) AS day,
  SUM(revenue_usd) AS revenue,
  SUM(cogs_usd) AS cogs,
  SUM(revenue_usd - cogs_usd) AS gross_profit
FROM daily_profit_calc
GROUP BY DATE(deal_date)
ORDER BY day DESC;


CREATE VIEW public.daily_summary AS
WITH sales_summary AS (
    SELECT
        DATE(deal_date) AS day,
        COUNT(DISTINCT client_id) AS clients_served,
        SUM(minutes) AS minutes_sold,
        SUM(amount * COALESCE((SELECT rate FROM fx_rates WHERE from_code = currency_code AND to_code = 'USD' AND rate_date <= deal_date ORDER BY rate_date DESC LIMIT 1), 1)) as revenue_native
    FROM sales
    GROUP BY DATE(deal_date)
),
purchases_summary AS (
    SELECT
        DATE(deal_date) AS day,
        COUNT(DISTINCT vendor_id) AS vendors_used,
        SUM(minutes) AS minutes_purchased,
        SUM(amount * COALESCE((SELECT rate FROM fx_rates WHERE from_code = currency_code AND to_code = 'USD' AND rate_date <= deal_date ORDER BY rate_date DESC LIMIT 1), 1)) as total_cogs_native
    FROM purchases
    GROUP BY DATE(deal_date)
)
SELECT
    COALESCE(ss.day, ps.day) AS day,
    ss.clients_served,
    ps.vendors_used,
    ss.minutes_sold,
    ps.minutes_purchased,
    ss.revenue_native,
    ps.total_cogs_native
FROM sales_summary ss
FULL OUTER JOIN purchases_summary ps ON ss.day = ps.day
ORDER BY day DESC;


-- RLS Policies
-- =================================================================
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;

-- Profiles
DROP POLICY IF EXISTS "Users can view their own profile" ON public.profiles;
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Admins can view all profiles" ON public.profiles;
CREATE POLICY "Admins can view all profiles" ON public.profiles FOR SELECT USING (get_user_role() = 'admin');

-- Vendors & Clients (Read-only for most)
DROP POLICY IF EXISTS "All authenticated users can view vendors and clients" ON public.vendors;
CREATE POLICY "All authenticated users can view vendors and clients" ON public.vendors FOR SELECT USING (auth.role() = 'authenticated');
DROP POLICY IF EXISTS "All authenticated users can view vendors and clients" ON public.clients;
CREATE POLICY "All authenticated users can view vendors and clients" ON public.clients FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Admins and IT can create vendors" ON public.vendors;
CREATE POLICY "Admins and IT can create vendors" ON public.vendors FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
DROP POLICY IF EXISTS "Admins and IT can create clients" ON public.clients;
CREATE POLICY "Admins and IT can create clients" ON public.clients FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));

DROP POLICY IF EXISTS "Admins and IT can update vendors" ON public.vendors;
CREATE POLICY "Admins and IT can update vendors" ON public.vendors FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
DROP POLICY IF EXISTS "Admins and IT can update clients" ON public.clients;
CREATE POLICY "Admins and IT can update clients" ON public.clients FOR UPDATE USING (get_user_role() IN ('admin', 'it'));

-- Purchases & Sales
DROP POLICY IF EXISTS "All authenticated users can view purchases and sales" ON public.purchases;
CREATE POLICY "All authenticated users can view purchases and sales" ON public.purchases FOR SELECT USING (auth.role() = 'authenticated');
DROP POLICY IF EXISTS "All authenticated users can view purchases and sales" ON public.sales;
CREATE POLICY "All authenticated users can view purchases and sales" ON public.sales FOR SELECT USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Admins and IT can create purchases" ON public.purchases;
CREATE POLICY "Admins and IT can create purchases" ON public.purchases FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
DROP POLICY IF EXISTS "Admins and IT can create sales" ON public.sales;
CREATE POLICY "Admins and IT can create sales" ON public.sales FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));

-- Pools & Allocations (Read-only for all)
DROP POLICY IF EXISTS "All authenticated users can view minute pools" ON public.minute_pools;
CREATE POLICY "All authenticated users can view minute pools" ON public.minute_pools FOR SELECT USING (auth.role() = 'authenticated');
DROP POLICY IF EXISTS "All authenticated users can view sale allocations" ON public.sale_allocations;
CREATE POLICY "All authenticated users can view sale allocations" ON public.sale_allocations FOR SELECT USING (auth.role() = 'authenticated');

-- Storage RLS
-- =================================================================
-- Give users access to a folder inside the 'lineone-ops' bucket,
-- restricted by their user ID.

GRANT ALL ON TABLE storage.objects TO postgres;

DROP POLICY IF EXISTS "Allow user-specific folder access" ON storage.objects;
CREATE POLICY "Allow user-specific folder access"
ON storage.objects FOR ALL
USING (
  bucket_id = 'lineone-ops' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'lineone-ops' AND
  (storage.foldername(name))[1] = auth.uid()::text
);


DROP POLICY IF EXISTS "Allow admin and IT full bucket access" ON storage.objects;
CREATE POLICY "Allow admin and IT full bucket access"
ON storage.objects FOR ALL
USING (
  bucket_id = 'lineone-ops' AND
  get_user_role() IN ('admin', 'it')
)
WITH CHECK (
  bucket_id = 'lineone-ops' AND
  get_user_role() IN ('admin', 'it')
);
