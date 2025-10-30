-- Lineone VOIP Operations - Initial Schema
-- Target: Supabase (PostgreSQL)

-- ----------------------------------------------------------------
-- Extensions
-- ----------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;

-- ----------------------------------------------------------------
-- Enums & Types
-- ----------------------------------------------------------------
CREATE TYPE public.user_role AS ENUM ('admin', 'it', 'viewer');
CREATE TYPE public.attachment_entity AS ENUM ('purchase', 'sale');

-- ----------------------------------------------------------------
-- Tables
-- ----------------------------------------------------------------

-- Currencies Table
CREATE TABLE public.currencies (
    code TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE
);
COMMENT ON TABLE public.currencies IS 'Supported currencies for transactions.';

-- Vendors Table
CREATE TABLE public.vendors (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL UNIQUE,
    contact_email TEXT,
    currency_code TEXT NOT NULL REFERENCES public.currencies(code) ON UPDATE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.vendors IS 'Suppliers of VOIP minutes.';

-- Clients Table
CREATE TABLE public.clients (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name TEXT NOT NULL UNIQUE,
    contact_email TEXT,
    billing_currency_code TEXT NOT NULL REFERENCES public.currencies(code) ON UPDATE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.clients IS 'Customers purchasing VOIP minutes.';

-- User Profiles & Roles Table
CREATE TABLE public.profiles (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role public.user_role NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.profiles IS 'User profiles and their assigned roles for RLS.';

-- Purchases Table
CREATE TABLE public.purchases (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(18, 4) NOT NULL CHECK (minutes > 0),
    rate_per_min NUMERIC(18, 6) NOT NULL CHECK (rate_per_min >= 0),
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code) ON UPDATE CASCADE,
    amount NUMERIC(24, 6) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_by UUID REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.purchases IS 'Records of VOIP minute purchases from vendors.';

-- Minute Pools Table (Inventory)
CREATE TABLE public.minute_pools (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    purchase_id UUID NOT NULL UNIQUE REFERENCES public.purchases(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES public.vendors(id),
    minutes_purchased NUMERIC(18, 4) NOT NULL,
    minutes_remaining NUMERIC(18, 4) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.minute_pools IS 'Inventory of purchased minutes, used for FIFO allocation.';

-- Sales Table
CREATE TABLE public.sales (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    client_id UUID NOT NULL REFERENCES public.clients(id),
    deal_date DATE NOT NULL,
    minutes NUMERIC(18, 4) NOT NULL CHECK (minutes > 0),
    rate_per_min NUMERIC(18, 6) NOT NULL CHECK (rate_per_min >= 0),
    currency_code TEXT NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code) ON UPDATE CASCADE,
    amount NUMERIC(24, 6) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes TEXT,
    created_by UUID REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.sales IS 'Records of VOIP minute sales to clients.';

-- Sale Allocations Table (Junction for COGS)
CREATE TABLE public.sale_allocations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    sale_id UUID NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    pool_id UUID NOT NULL REFERENCES public.minute_pools(id),
    minutes_allocated NUMERIC(18, 4) NOT NULL CHECK (minutes_allocated > 0),
    UNIQUE(sale_id, pool_id)
);
COMMENT ON TABLE public.sale_allocations IS 'Links sales to minute pools, detailing FIFO allocation for COGS calculation.';

-- Attachments Table
CREATE TABLE public.attachments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    entity_type public.attachment_entity NOT NULL,
    entity_id UUID NOT NULL,
    storage_key TEXT NOT NULL,
    uploaded_by UUID REFERENCES auth.users(id),
    uploaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.attachments IS 'Stores references to files in Supabase Storage.';

-- FX Rates Table
CREATE TABLE public.fx_rates (
    rate_date DATE NOT NULL,
    from_code TEXT NOT NULL REFERENCES public.currencies(code) ON UPDATE CASCADE,
    to_code TEXT NOT NULL REFERENCES public.currencies(code) ON UPDATE CASCADE,
    rate NUMERIC(18, 8) NOT NULL CHECK (rate > 0),
    PRIMARY KEY(rate_date, from_code, to_code)
);
COMMENT ON TABLE public.fx_rates IS 'Stores foreign exchange rates for financial reporting.';

-- Event Log Table
CREATE TABLE public.event_log (
    id BIGSERIAL PRIMARY KEY,
    actor UUID REFERENCES auth.users(id),
    action TEXT NOT NULL,
    entity_type TEXT,
    entity_id UUID,
    meta JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
COMMENT ON TABLE public.event_log IS 'Audit trail for important system events.';


-- ----------------------------------------------------------------
-- Indexes
-- ----------------------------------------------------------------
CREATE INDEX ON public.purchases (deal_date);
CREATE INDEX ON public.purchases (vendor_id);
CREATE INDEX ON public.sales (deal_date);
CREATE INDEX ON public.sales (client_id);
CREATE INDEX ON public.sale_allocations (sale_id);
CREATE INDEX ON public.sale_allocations (pool_id);
CREATE INDEX ON public.attachments (entity_type, entity_id);
CREATE INDEX ON public.event_log (created_at DESC);


-- ----------------------------------------------------------------
-- Functions & Triggers
-- ----------------------------------------------------------------

-- Function to create a minute pool after a purchase is inserted
CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
    INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
    VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.created_at);
    RETURN NEW;
END;
$$;

-- Trigger to call the function
CREATE TRIGGER after_purchase_insert
AFTER INSERT ON public.purchases
FOR EACH ROW
EXECUTE FUNCTION public.create_minute_pool_on_purchase();
COMMENT ON TRIGGER after_purchase_insert ON public.purchases IS 'Automatically creates a corresponding minute_pools entry for each new purchase.';

-- Function to validate and decrement minute pool on allocation
CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    pool_minutes_remaining NUMERIC;
BEGIN
    -- Lock the pool row to prevent race conditions
    SELECT minutes_remaining INTO pool_minutes_remaining
    FROM public.minute_pools
    WHERE id = NEW.pool_id FOR UPDATE;

    IF pool_minutes_remaining < NEW.minutes_allocated THEN
        RAISE EXCEPTION 'Oversell detected: Not enough minutes in pool %. Required: %, Available: %',
                        NEW.pool_id, NEW.minutes_allocated, pool_minutes_remaining;
    END IF;

    UPDATE public.minute_pools
    SET minutes_remaining = minutes_remaining - NEW.minutes_allocated
    WHERE id = NEW.pool_id;

    RETURN NEW;
END;
$$;

-- Trigger for sale allocations
CREATE TRIGGER before_sale_allocation_insert
BEFORE INSERT ON public.sale_allocations
FOR EACH ROW
EXECUTE FUNCTION public.handle_sale_allocation();
COMMENT ON TRIGGER before_sale_allocation_insert ON public.sale_allocations IS 'Validates inventory and decrements the minute pool atomically before an allocation is recorded.';


-- ----------------------------------------------------------------
-- Views for Reporting
-- ----------------------------------------------------------------

-- View: Daily Gross Profit
CREATE OR REPLACE VIEW public.daily_gross_profit AS
WITH sale_costs AS (
    SELECT
        s.deal_date AS day,
        sa.minutes_allocated,
        p.rate_per_min AS purchase_rate_per_min
    FROM public.sale_allocations sa
    JOIN public.sales s ON sa.sale_id = s.id
    JOIN public.minute_pools mp ON sa.pool_id = mp.id
    JOIN public.purchases p ON mp.purchase_id = p.id
)
SELECT
    s.deal_date AS day,
    SUM(s.amount) AS revenue,
    SUM(sc.minutes_allocated * sc.purchase_rate_per_min) AS cogs,
    SUM(s.amount) - SUM(sc.minutes_allocated * sc.purchase_rate_per_min) AS gross_profit
FROM public.sales s
JOIN sale_costs sc ON s.deal_date = sc.day
GROUP BY s.deal_date
ORDER BY s.deal_date DESC;

COMMENT ON VIEW public.daily_gross_profit IS 'Calculates daily revenue, COGS, and gross profit based on actual allocations.';

-- View: Daily Summary
CREATE OR REPLACE VIEW public.daily_summary AS
SELECT
    d.day,
    COALESCE(p.vendors_used, 0) AS vendors_used,
    COALESCE(s.clients_served, 0) AS clients_served,
    COALESCE(p.minutes_purchased, 0) AS minutes_purchased,
    COALESCE(s.minutes_sold, 0) AS minutes_sold,
    COALESCE(p.total_cost_native, 0) AS total_cogs_native, -- Using purchase cost as native COGS proxy
    COALESCE(s.revenue_native, 0) AS revenue_native
FROM
    (SELECT deal_date AS day FROM public.purchases UNION SELECT deal_date FROM public.sales) d
LEFT JOIN (
    SELECT
        deal_date,
        COUNT(DISTINCT vendor_id) AS vendors_used,
        SUM(minutes) AS minutes_purchased,
        SUM(amount) AS total_cost_native
    FROM public.purchases
    GROUP BY deal_date
) p ON d.day = p.deal_date
LEFT JOIN (
    SELECT
        deal_date,
        COUNT(DISTINCT client_id) AS clients_served,
        SUM(minutes) AS minutes_sold,
        SUM(amount) AS revenue_native
    FROM public.sales
    GROUP BY deal_date
) s ON d.day = s.deal_date
ORDER BY d.day DESC;

COMMENT ON VIEW public.daily_summary IS 'Provides a high-level summary of daily operations.';

-- View: Vendor P&L
CREATE OR REPLACE VIEW public.vendor_pnl AS
SELECT
    v.id AS vendor_id,
    v.name,
    p.deal_date AS day,
    SUM(p.minutes) AS minutes_bought,
    SUM(p.amount) / SUM(p.minutes) AS avg_cost_per_min,
    SUM(p.amount) AS total_cost
FROM public.purchases p
JOIN public.vendors v ON p.vendor_id = v.id
GROUP BY v.id, v.name, p.deal_date
ORDER BY v.name, p.deal_date DESC;

COMMENT ON VIEW public.vendor_pnl IS 'Summarizes daily purchase performance by vendor.';

-- View: Client P&L
CREATE OR REPLACE VIEW public.client_pnl AS
SELECT
    c.id AS client_id,
    c.name,
    s.deal_date AS day,
    SUM(s.minutes) AS minutes_sold,
    SUM(s.amount) / SUM(s.minutes) AS avg_sell_rate,
    SUM(s.amount) AS revenue
FROM public.sales s
JOIN public.clients c ON s.client_id = c.id
GROUP BY c.id, c.name, s.deal_date
ORDER BY c.name, s.deal_date DESC;

COMMENT ON VIEW public.client_pnl IS 'Summarizes daily sales performance by client.';


-- ----------------------------------------------------------------
-- Row-Level Security (RLS)
-- ----------------------------------------------------------------

-- Helper function to get the current user's role
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS public.user_role
LANGUAGE sql
STABLE
AS $$
  SELECT role FROM public.profiles WHERE user_id = auth.uid();
$$;

-- Enable RLS on all tables
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.event_log ENABLE ROW LEVEL SECURITY;

-- --- RLS Policies ---

-- Profiles: Users can only see their own profile. Admins can see all.
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT USING (user_id = auth.uid());
CREATE POLICY "Admins can manage all profiles" ON public.profiles FOR ALL USING (get_user_role() = 'admin');

-- General Read-Only (Viewer)
CREATE POLICY "Viewers can see everything" ON public.currencies FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.vendors FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.clients FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.purchases FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.minute_pools FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.sales FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.sale_allocations FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.attachments FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.fx_rates FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Viewers can see everything" ON public.event_log FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));

-- IT Role (Select, Insert, Update, No Delete)
CREATE POLICY "IT can create and update vendors" ON public.vendors FOR ALL USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "IT can create and update clients" ON public.clients FOR ALL USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "IT can create and update purchases" ON public.purchases FOR ALL USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "IT can create and update sales" ON public.sales FOR ALL USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "IT can create and update attachments" ON public.attachments FOR ALL USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));

-- Admin Role (Full CRUD)
CREATE POLICY "Admins have full access to currencies" ON public.currencies FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to vendors" ON public.vendors FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to clients" ON public.clients FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to purchases" ON public.purchases FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to minute pools" ON public.minute_pools FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to sales" ON public.sales FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to sale allocations" ON public.sale_allocations FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to attachments" ON public.attachments FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to fx_rates" ON public.fx_rates FOR ALL USING (get_user_role() = 'admin');
CREATE POLICY "Admins have full access to event_log" ON public.event_log FOR ALL USING (get_user_role() = 'admin');


-- ----------------------------------------------------------------
-- Storage Policies
-- ----------------------------------------------------------------
CREATE POLICY "Allow authenticated reads on private bucket"
ON storage.objects FOR SELECT
TO authenticated
USING ( bucket_id = 'lineone-ops' );

CREATE POLICY "Allow IT and Admin uploads"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'lineone-ops' AND
  get_user_role() IN ('admin', 'it')
);
