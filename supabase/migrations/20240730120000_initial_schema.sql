-- Create custom types if they don't exist
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
        CREATE TYPE public.user_role AS ENUM ('admin', 'it', 'viewer');
    END IF;
END$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'attachment_entity') THEN
        CREATE TYPE public.attachment_entity AS ENUM ('purchase', 'sale');
    END IF;
END$$;

-- Create currencies table
CREATE TABLE IF NOT EXISTS public.currencies (
    code TEXT PRIMARY KEY,
    name TEXT NOT NULL
);
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;

-- Create vendors table
CREATE TABLE IF NOT EXISTS public.vendors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_email TEXT,
    currency_code TEXT NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;

-- Create clients table
CREATE TABLE IF NOT EXISTS public.clients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_email TEXT,
    billing_currency_code TEXT NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;

-- Create purchases table
CREATE TABLE IF NOT EXISTS public.purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 0) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_by UUID REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;

-- Create minute_pools table
CREATE TABLE IF NOT EXISTS public.minute_pools (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    purchase_id UUID NOT NULL UNIQUE REFERENCES public.purchases(id),
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    minutes_purchased NUMERIC(12, 0) NOT NULL,
    minutes_remaining NUMERIC(12, 0) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;

-- Create sales table
CREATE TABLE IF NOT EXISTS public.sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.clients(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 0) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_by UUID REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;

-- Create sale_allocations table
CREATE TABLE IF NOT EXISTS public.sale_allocations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    pool_id UUID NOT NULL REFERENCES public.minute_pools(id),
    minutes_allocated NUMERIC(12, 0) NOT NULL
);
ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;

-- Create profiles table
CREATE TABLE IF NOT EXISTS public.profiles (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role public.user_role NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Create attachments table
CREATE TABLE IF NOT EXISTS public.attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type public.attachment_entity NOT NULL,
    entity_id UUID NOT NULL,
    storage_key TEXT NOT NULL,
    uploaded_by UUID REFERENCES auth.users(id),
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;

-- Create event_log table
CREATE TABLE IF NOT EXISTS public.event_log (
    id BIGSERIAL PRIMARY KEY,
    action TEXT NOT NULL,
    entity_type TEXT,
    entity_id UUID,
    actor UUID REFERENCES auth.users(id),
    meta JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.event_log ENABLE ROW LEVEL SECURITY;

-- Create fx_rates table for currency conversion
CREATE TABLE IF NOT EXISTS public.fx_rates (
    rate_date DATE NOT NULL,
    from_code TEXT NOT NULL REFERENCES public.currencies(code),
    to_code TEXT NOT NULL REFERENCES public.currencies(code),
    rate NUMERIC(16, 8) NOT NULL,
    PRIMARY KEY (rate_date, from_code, to_code)
);
ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;


-- VIEWS --

-- Daily Summary View
CREATE OR REPLACE VIEW public.daily_summary AS
SELECT
    p.deal_date::date AS day,
    SUM(p.minutes) AS minutes_purchased,
    (SELECT COUNT(DISTINCT vendor_id) FROM purchases WHERE deal_date = p.deal_date) AS vendors_used,
    SUM(s.minutes) AS minutes_sold,
    (SELECT COUNT(DISTINCT client_id) FROM sales WHERE deal_date = p.deal_date) AS clients_served,
    SUM(s.amount) AS revenue_native,
    SUM(sa.minutes_allocated * p_alloc.rate_per_min) AS total_cogs_native
FROM
    purchases p
LEFT JOIN sales s ON p.deal_date = s.deal_date
LEFT JOIN sale_allocations sa ON s.id = sa.sale_id
LEFT JOIN minute_pools mp ON sa.pool_id = mp.id
LEFT JOIN purchases p_alloc ON mp.purchase_id = p_alloc.id
GROUP BY
    p.deal_date
ORDER BY day DESC;


-- Daily Gross Profit View (with currency conversion to USD)
CREATE OR REPLACE VIEW public.daily_gross_profit AS
WITH daily_sales_converted AS (
    SELECT
        s.deal_date::date AS day,
        SUM(
            s.amount * COALESCE(fx.rate, 1.0)
        ) AS revenue
    FROM sales s
    LEFT JOIN fx_rates fx ON fx.rate_date = s.deal_date AND fx.from_code = s.currency_code AND fx.to_code = 'USD'
    GROUP BY s.deal_date
),
daily_cogs_converted AS (
    SELECT
        s.deal_date::date AS day,
        SUM(
            sa.minutes_allocated * p.rate_per_min * COALESCE(fx.rate, 1.0)
        ) AS cogs
    FROM sale_allocations sa
    JOIN sales s ON sa.sale_id = s.id
    JOIN minute_pools mp ON sa.pool_id = mp.id
    JOIN purchases p ON mp.purchase_id = p.id
    LEFT JOIN fx_rates fx ON fx.rate_date = p.deal_date AND fx.from_code = p.currency_code AND fx.to_code = 'USD'
    GROUP BY s.deal_date
)
SELECT
    ds.day,
    ds.revenue,
    dc.cogs,
    (ds.revenue - dc.cogs) as gross_profit
FROM daily_sales_converted ds
JOIN daily_cogs_converted dc ON ds.day = dc.day;


-- Vendor PnL View
CREATE OR REPLACE VIEW public.vendor_pnl AS
SELECT
    p.deal_date::date AS day,
    v.id AS vendor_id,
    v.name,
    SUM(p.minutes) AS minutes_bought,
    AVG(p.rate_per_min) AS avg_cost_per_min,
    SUM(p.amount) AS total_cost
FROM purchases p
JOIN vendors v ON p.vendor_id = v.id
GROUP BY p.deal_date, v.id, v.name;


-- Client PnL View
CREATE OR REPLACE VIEW public.client_pnl AS
SELECT
    s.deal_date::date AS day,
    c.id AS client_id,
    c.name,
    SUM(s.minutes) AS minutes_sold,
    AVG(s.rate_per_min) AS avg_sell_rate,
    SUM(s.amount) AS revenue
FROM sales s
JOIN clients c ON s.client_id = c.id
GROUP BY s.deal_date, c.id, c.name;


-- Helper function to get user role
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS public.user_role
LANGUAGE sql
SECURITY DEFINER
AS $$
    SELECT role FROM public.profiles WHERE user_id = auth.uid();
$$;


-- TRIGGERS --

-- Trigger function to create a minute pool after a purchase is inserted
CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
    VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.created_at);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_purchase_insert_create_pool ON public.purchases;
CREATE TRIGGER on_purchase_insert_create_pool
AFTER INSERT ON public.purchases
FOR EACH ROW EXECUTE FUNCTION public.create_minute_pool_on_purchase();


-- Trigger function to handle minute allocation from pools
CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE public.minute_pools
    SET minutes_remaining = minutes_remaining - NEW.minutes_allocated
    WHERE id = NEW.pool_id;

    -- Check if we've overallocated from the pool
    IF (SELECT minutes_remaining FROM public.minute_pools WHERE id = NEW.pool_id) < 0 THEN
        RAISE EXCEPTION 'Insufficient minutes in pool %', NEW.pool_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_sale_allocation_insert ON public.sale_allocations;
CREATE TRIGGER on_sale_allocation_insert
BEFORE INSERT ON public.sale_allocations
FOR EACH ROW EXECUTE FUNCTION public.handle_sale_allocation();


-- RLS POLICIES --

-- Currencies
CREATE POLICY "Allow all access to currencies" ON public.currencies FOR ALL USING (true);

-- FX Rates
CREATE POLICY "Allow all access to fx_rates" ON public.fx_rates FOR ALL USING (true);

-- Profiles
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Admins can manage all profiles" ON public.profiles FOR ALL USING (get_user_role() = 'admin');

-- Vendors
CREATE POLICY "Allow all read access to vendors" ON public.vendors FOR SELECT USING (true);
CREATE POLICY "Admins and IT can create/update vendors" ON public.vendors FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update vendors" ON public.vendors FOR UPDATE USING (get_user_role() IN ('admin', 'it'));

-- Clients
CREATE POLICY "Allow all read access to clients" ON public.clients FOR SELECT USING (true);
CREATE POLICY "Admins and IT can create/update clients" ON public.clients FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update clients" ON public.clients FOR UPDATE USING (get_user_role() IN ('admin', 'it'));

-- Purchases
CREATE POLICY "Allow all read access to purchases" ON public.purchases FOR SELECT USING (true);
CREATE POLICY "Admins and IT can create purchases" ON public.purchases FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can update purchases" ON public.purchases FOR UPDATE USING (get_user_role() = 'admin');

-- Sales
CREATE POLICY "Allow all read access to sales" ON public.sales FOR SELECT USING (true);
CREATEPOLICY "Admins and IT can create sales" ON public.sales FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can update sales" ON public.sales FOR UPDATE USING (get_user_role() = 'admin');

-- Minute Pools
CREATE POLICY "Allow all read access to minute_pools" ON public.minute_pools FOR SELECT USING (true);
-- Write access is handled by triggers and functions.

-- Sale Allocations
CREATE POLICY "Allow all read access to sale_allocations" ON public.sale_allocations FOR SELECT USING (true);
-- Write access is handled by edge function and trigger.

-- Event Log
CREATE POLICY "Admins can view event log" ON public.event_log FOR SELECT USING (get_user_role() = 'admin');

-- Attachments & Supabase Storage
CREATE POLICY "Allow read access to attachments" ON public.attachments FOR SELECT USING (true);
CREATE POLICY "Users can upload attachments" ON public.attachments FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "Allow logged-in users to view files" ON storage.objects FOR SELECT USING ( auth.role() = 'authenticated' );
CREATE POLICY "Allow logged-in users to upload files" ON storage.objects FOR INSERT WITH CHECK ( auth.role() = 'authenticated' );
CREATE POLICY "Allow admins to update/delete files" ON storage.objects FOR UPDATE USING ( get_user_role() = 'admin' );
CREATE POLICY "Allow admins to delete files" ON storage.objects FOR DELETE USING ( get_user_role() = 'admin' );

-- Views
CREATE POLICY "Allow all read access to views" ON public.daily_summary FOR SELECT USING (true);
CREATE POLICY "Allow all read access to views" ON public.daily_gross_profit FOR SELECT USING (true);
CREATE POLICY "Allow all read access to views" ON public.vendor_pnl FOR SELECT USING (true);
CREATE POLICY "Allow all read access to views" ON public.client_pnl FOR SELECT USING (true);
