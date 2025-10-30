-- Drop views in reverse order of dependency if they exist
DROP VIEW IF EXISTS public.daily_gross_profit;
DROP VIEW IF EXISTS public.client_pnl;
DROP VIEW IF EXISTS public.vendor_pnl;
DROP VIEW IF EXISTS public.daily_summary;

-- Drop tables in reverse order of dependency if they exist
DROP TABLE IF EXISTS public.sale_allocations;
DROP TABLE IF EXISTS public.minute_pools;
DROP TABLE IF EXISTS public.attachments;
DROP TABLE IF EXISTS public.event_log;
DROP TABLE IF EXISTS public.sales;
DROP TABLE IF EXISTS public.purchases;
DROP TABLE IF EXISTS public.clients;
DROP TABLE IF EXISTS public.vendors;
DROP TABLE IF EXISTS public.profiles;
DROP TABLE IF EXISTS public.fx_rates;
DROP TABLE IF EXISTS public.currencies;


-- Create ENUM types if they don't exist
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
        CREATE TYPE public.user_role AS ENUM ('admin', 'it', 'viewer');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'attachment_entity') THEN
        CREATE TYPE public.attachment_entity AS ENUM ('purchase', 'sale');
    END IF;
END
$$;

-- Create Currencies Table
CREATE TABLE public.currencies (
    code VARCHAR(3) PRIMARY KEY,
    name VARCHAR(50) NOT NULL
);

-- Create Vendors Table
CREATE TABLE public.vendors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(255) NOT NULL UNIQUE,
    contact_email VARCHAR(255),
    currency_code VARCHAR(3) NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create Clients Table
CREATE TABLE public.clients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(255) NOT NULL UNIQUE,
    contact_email VARCHAR(255),
    billing_currency_code VARCHAR(3) NOT NULL REFERENCES public.currencies(code),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create Purchases Table
CREATE TABLE public.purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 0) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code VARCHAR(3) NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    created_by UUID REFERENCES auth.users(id)
);

-- Create Sales Table
CREATE TABLE public.sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    client_id UUID NOT NULL REFERENCES public.clients(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(12, 0) NOT NULL,
    rate_per_min NUMERIC(10, 6) NOT NULL,
    currency_code VARCHAR(3) NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount NUMERIC(12, 2) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    created_by UUID REFERENCES auth.users(id)
);

-- Create Minute Pools Table
CREATE TABLE public.minute_pools (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    purchase_id UUID NOT NULL UNIQUE REFERENCES public.purchases(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    minutes_purchased NUMERIC(12, 0) NOT NULL,
    minutes_remaining NUMERIC(12, 0) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create Sale Allocations Table (linking sales to minute pools)
CREATE TABLE public.sale_allocations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    pool_id UUID NOT NULL REFERENCES public.minute_pools(id),
    minutes_allocated NUMERIC(12, 0) NOT NULL,
    UNIQUE(sale_id, pool_id)
);

-- Create Attachments Table
CREATE TABLE public.attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    entity_type public.attachment_entity NOT NULL,
    entity_id UUID NOT NULL,
    storage_key TEXT NOT NULL,
    uploaded_at TIMESTAMPTZ DEFAULT NOW(),
    uploaded_by UUID REFERENCES auth.users(id)
);
CREATE INDEX ON public.attachments(entity_type, entity_id);

-- Create Profiles table for user roles
CREATE TABLE public.profiles (
  user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.user_role NOT NULL DEFAULT 'viewer',
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create FX Rates table for currency conversion
CREATE TABLE public.fx_rates (
    rate_date DATE NOT NULL,
    from_code VARCHAR(3) NOT NULL REFERENCES public.currencies(code),
    to_code VARCHAR(3) NOT NULL REFERENCES public.currencies(code),
    rate NUMERIC(15, 8) NOT NULL,
    PRIMARY KEY (rate_date, from_code, to_code)
);

-- Create Event Log table
CREATE TABLE public.event_log (
    id BIGSERIAL PRIMARY KEY,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    actor UUID REFERENCES auth.users(id),
    action VARCHAR(255) NOT NULL,
    entity_type VARCHAR(50),
    entity_id UUID,
    meta JSONB
);

-- Function to get user role
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS public.user_role AS $$
DECLARE
  user_role public.user_role;
BEGIN
  SELECT role INTO user_role FROM public.profiles WHERE user_id = auth.uid();
  RETURN user_role;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- Trigger Function to create a minute pool on a new purchase
CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
  VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.deal_date);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to execute the function after a purchase is inserted
DROP TRIGGER IF EXISTS after_purchase_insert_create_pool ON public.purchases;
CREATE TRIGGER after_purchase_insert_create_pool
AFTER INSERT ON public.purchases
FOR EACH ROW EXECUTE FUNCTION public.create_minute_pool_on_purchase();


-- Trigger function to handle sale allocation and update minute pools
CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER AS $$
DECLARE
    pool RECORD;
BEGIN
    -- Get the pool for the allocation
    SELECT * INTO pool FROM public.minute_pools WHERE id = NEW.pool_id FOR UPDATE;

    -- Check if there are enough minutes
    IF pool.minutes_remaining < NEW.minutes_allocated THEN
        RAISE EXCEPTION 'Insufficient minutes in pool %: requested %, available %', pool.id, NEW.minutes_allocated, pool.minutes_remaining;
    END IF;

    -- Decrement minutes from the pool
    UPDATE public.minute_pools
    SET minutes_remaining = minutes_remaining - NEW.minutes_allocated
    WHERE id = NEW.pool_id;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger for sale allocations
DROP TRIGGER IF EXISTS before_sale_allocation_insert
ON public.sale_allocations;
CREATE TRIGGER before_sale_allocation_insert
BEFORE INSERT ON public.sale_allocations
FOR EACH ROW EXECUTE FUNCTION public.handle_sale_allocation();


-- VIEWS
-- Daily Summary View
CREATE OR REPLACE VIEW public.daily_summary AS
SELECT
  p.deal_date AS day,
  COUNT(DISTINCT p.vendor_id) AS vendors_used,
  SUM(p.minutes) AS minutes_purchased,
  COALESCE(s.clients_served, 0) AS clients_served,
  COALESCE(s.minutes_sold, 0) AS minutes_sold,
  COALESCE(s.revenue_native, 0) AS revenue_native,
  (
      SELECT SUM(p_cost.amount * COALESCE(fx.rate, 1.0))
      FROM public.purchases p_cost
      LEFT JOIN public.fx_rates fx ON fx.rate_date = p_cost.deal_date AND fx.from_code = p_cost.currency_code AND fx.to_code = 'USD'
      WHERE p_cost.deal_date = p.deal_date
  ) AS total_cogs_native
FROM public.purchases p
LEFT JOIN (
  SELECT
    deal_date,
    COUNT(DISTINCT client_id) AS clients_served,
    SUM(minutes) AS minutes_sold,
    SUM(amount * COALESCE(fx.rate, 1.0)) AS revenue_native
  FROM public.sales s
  LEFT JOIN public.fx_rates fx ON fx.rate_date = s.deal_date AND fx.from_code = s.currency_code AND fx.to_code = 'USD'
  GROUP BY deal_date
) s ON p.deal_date = s.deal_date
GROUP BY p.deal_date, s.clients_served, s.minutes_sold, s.revenue_native
ORDER BY p.deal_date DESC;

-- Vendor P&L View
CREATE OR REPLACE VIEW public.vendor_pnl AS
SELECT
  p.deal_date AS day,
  v.id AS vendor_id,
  v.name,
  SUM(p.minutes) AS minutes_bought,
  SUM(p.amount) AS total_cost,
  SUM(p.amount) / SUM(p.minutes) AS avg_cost_per_min
FROM public.purchases p
JOIN public.vendors v ON p.vendor_id = v.id
GROUP BY p.deal_date, v.id, v.name
ORDER BY p.deal_date DESC, v.name;


-- Client P&L View
CREATE OR REPLACE VIEW public.client_pnl AS
SELECT
  s.deal_date AS day,
  c.id AS client_id,
  c.name,
  SUM(s.minutes) AS minutes_sold,
  SUM(s.amount) AS revenue,
  SUM(s.amount) / SUM(s.minutes) AS avg_sell_rate
FROM public.sales s
JOIN public.clients c ON s.client_id = c.id
GROUP BY s.deal_date, c.id, c.name
ORDER BY s.deal_date DESC, c.name;


-- Daily Gross Profit View
CREATE OR REPLACE VIEW public.daily_gross_profit AS
WITH daily_sales AS (
  SELECT
    s.deal_date,
    SUM(s.amount * COALESCE(fx.rate, 1.0)) AS revenue
  FROM public.sales s
  LEFT JOIN public.fx_rates fx ON fx.rate_date = s.deal_date AND fx.from_code = s.currency_code AND fx.to_code = 'USD'
  GROUP BY s.deal_date
),
daily_cogs AS (
  SELECT
    sa.sale_id,
    SUM(sa.minutes_allocated * p.rate_per_min * COALESCE(fx.rate, 1.0)) AS cogs
  FROM public.sale_allocations sa
  JOIN public.minute_pools mp ON sa.pool_id = mp.id
  JOIN public.purchases p ON mp.purchase_id = p.id
  LEFT JOIN public.fx_rates fx ON fx.rate_date = p.deal_date AND fx.from_code = p.currency_code AND fx.to_code = 'USD'
  GROUP BY sa.sale_id
),
sales_with_cogs AS (
  SELECT
    s.deal_date,
    s.id AS sale_id,
    dc.cogs
  FROM public.sales s
  JOIN daily_cogs dc ON s.id = dc.sale_id
)
SELECT
  ds.deal_date AS day,
  ds.revenue,
  SUM(swc.cogs) AS cogs,
  (ds.revenue - SUM(swc.cogs)) AS gross_profit
FROM daily_sales ds
JOIN sales_with_cogs swc ON ds.deal_date = swc.deal_date
GROUP BY ds.deal_date, ds.revenue
ORDER BY ds.deal_date DESC;


-- RLS Policies
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.currencies;
CREATE POLICY "Enable read access for all users" ON public.currencies FOR SELECT USING (true);

ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.vendors;
CREATE POLICY "Enable read access for all users" ON public.vendors FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admins and IT can create vendors" ON public.vendors;
CREATE POLICY "Admins and IT can create vendors" ON public.vendors FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
DROP POLICY IF EXISTS "Admins and IT can update vendors" ON public.vendors;
CREATE POLICY "Admins and IT can update vendors" ON public.vendors FOR UPDATE USING (get_user_role() IN ('admin', 'it'));

ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.clients;
CREATE POLICY "Enable read access for all users" ON public.clients FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admins and IT can create clients" ON public.clients;
CREATE POLICY "Admins and IT can create clients" ON public.clients FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
DROP POLICY IF EXISTS "Admins and IT can update clients" ON public.clients;
CREATE POLICY "Admins and IT can update clients" ON public.clients FOR UPDATE USING (get_user_role() IN ('admin', 'it'));

ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.purchases;
CREATE POLICY "Enable read access for all users" ON public.purchases FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admins and IT can create purchases" ON public.purchases;
CREATE POLICY "Admins and IT can create purchases" ON public.purchases FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));

ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.sales;
CREATE POLICY "Enable read access for all users" ON public.sales FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admins and IT can create sales" ON public.sales;
CREATE POLICY "Admins and IT can create sales" ON public.sales FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users can view their own profile" ON public.profiles;
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Admins can view all profiles" ON public.profiles;
CREATE POLICY "Admins can view all profiles" ON public.profiles FOR SELECT USING (get_user_role() = 'admin');
DROP POLICY IF EXISTS "Users can insert their own profile" ON public.profiles;
CREATE POLICY "Users can insert their own profile" ON public.profiles FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Admins can update any profile" ON public.profiles;
CREATE POLICY "Admins can update any profile" ON public.profiles FOR UPDATE USING (get_user_role() = 'admin');

ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.minute_pools;
CREATE POLICY "Enable read access for all users" ON public.minute_pools FOR SELECT USING (true);

ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Enable read access for all users" ON public.sale_allocations;
CREATE POLICY "Enable read access for all users" ON public.sale_allocations FOR SELECT USING (true);

ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Authenticated users can view attachments" ON public.attachments;
CREATE POLICY "Authenticated users can view attachments" ON public.attachments FOR SELECT USING (auth.role() = 'authenticated');
DROP POLICY IF EXISTS "Users can upload attachments" ON public.attachments;
CREATE POLICY "Users can upload attachments" ON public.attachments FOR INSERT WITH CHECK (auth.uid() = uploaded_by);
DROP POLICY IF EXISTS "Users can delete their own attachments" ON public.attachments;
CREATE POLICY "Users can delete their own attachments" ON public.attachments FOR DELETE USING (auth.uid() = uploaded_by);

ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Allow authenticated users to view files" ON storage.objects;
CREATE POLICY "Allow authenticated users to view files" ON storage.objects FOR SELECT USING (bucket_id = 'lineone-ops' AND auth.role() = 'authenticated');
DROP POLICY IF EXISTS "Allow creator to insert files" ON storage.objects;
CREATE POLICY "Allow creator to insert files" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'lineone-ops' AND owner = auth.uid());
DROP POLICY IF EXISTS "Allow creator to update files" ON storage.objects;
CREATE POLICY "Allow creator to update files" ON storage.objects FOR UPDATE USING (bucket_id = 'lineone-ops' AND owner = auth.uid());
DROP POLICY IF EXISTS "Allow creator to delete files" ON storage.objects;
CREATE POLICY "Allow creator to delete files" ON storage.objects FOR DELETE USING (bucket_id = 'lineone-ops' AND owner = auth.uid());
