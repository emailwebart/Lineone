-- Drop views if they exist to prevent "cannot change name of view column" error
DROP VIEW IF EXISTS public.daily_summary;
DROP VIEW IF EXISTS public.daily_gross_profit;
DROP VIEW IF EXISTS public.client_pnl;
DROP VIEW IF EXISTS public.vendor_pnl;

-- Create custom types only if they don't exist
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

-- Create profiles table to store user roles
CREATE TABLE IF NOT EXISTS public.profiles (
    user_id uuid NOT NULL PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    role public.user_role NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Create currencies table
CREATE TABLE IF NOT EXISTS public.currencies (
    code character varying(3) NOT NULL PRIMARY KEY,
    name character varying(255) NOT NULL
);
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;

-- Create vendors table
CREATE TABLE IF NOT EXISTS public.vendors (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    name character varying(255) NOT NULL,
    contact_email character varying(255),
    currency_code character varying(3) NOT NULL REFERENCES public.currencies(code),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;

-- Create clients table
CREATE TABLE IF NOT EXISTS public.clients (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    name character varying(255) NOT NULL,
    contact_email character varying(255),
    billing_currency_code character varying(3) NOT NULL REFERENCES public.currencies(code),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;

-- Create purchases table
CREATE TABLE IF NOT EXISTS public.purchases (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    vendor_id uuid NOT NULL REFERENCES public.vendors(id),
    deal_date date NOT NULL,
    minutes numeric(10,0) NOT NULL,
    rate_per_min numeric(10,6) NOT NULL,
    currency_code character varying(3) NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount numeric(15,4) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes text,
    created_by uuid REFERENCES auth.users(id),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;

-- Create sales table
CREATE TABLE IF NOT EXISTS public.sales (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    client_id uuid NOT NULL REFERENCES public.clients(id),
    deal_date date NOT NULL,
    minutes numeric(10,0) NOT NULL,
    rate_per_min numeric(10,6) NOT NULL,
    currency_code character varying(3) NOT NULL DEFAULT 'USD' REFERENCES public.currencies(code),
    amount numeric(15,4) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes text,
    created_by uuid REFERENCES auth.users(id),
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;

-- Create minute_pools table (for FIFO)
CREATE TABLE IF NOT EXISTS public.minute_pools (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    purchase_id uuid NOT NULL UNIQUE REFERENCES public.purchases(id),
    vendor_id uuid NOT NULL REFERENCES public.vendors(id),
    minutes_purchased numeric(10,0) NOT NULL,
    minutes_remaining numeric(10,0) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT chk_minutes_remaining CHECK (minutes_remaining >= 0 AND minutes_remaining <= minutes_purchased)
);
ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;

-- Create sale_allocations table
CREATE TABLE IF NOT EXISTS public.sale_allocations (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    sale_id uuid NOT NULL REFERENCES public.sales(id) ON DELETE CASCADE,
    pool_id uuid NOT NULL REFERENCES public.minute_pools(id),
    minutes_allocated numeric(10,0) NOT NULL
);
ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;

-- Create attachments table
CREATE TABLE IF NOT EXISTS public.attachments (
    id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
    entity_type public.attachment_entity NOT NULL,
    entity_id uuid NOT NULL,
    storage_key text NOT NULL,
    uploaded_by uuid REFERENCES auth.users(id),
    uploaded_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;

-- Create fx_rates table for currency conversion
CREATE TABLE IF NOT EXISTS public.fx_rates (
    rate_date date NOT NULL,
    from_code character varying(3) NOT NULL REFERENCES public.currencies(code),
    to_code character varying(3) NOT NULL REFERENCES public.currencies(code),
    rate numeric(15,8) NOT NULL,
    PRIMARY KEY (rate_date, from_code, to_code)
);
ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;

-- Create event log table for auditing
CREATE TABLE IF NOT EXISTS public.event_log (
    id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    action character varying(255) NOT NULL,
    actor uuid REFERENCES auth.users(id),
    entity_type character varying(50),
    entity_id uuid,
    meta jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);
ALTER TABLE public.event_log ENABLE ROW LEVEL SECURITY;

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


-- Trigger Function: Create minute pool on new purchase
CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
  VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.deal_date);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger: After purchase insert
DROP TRIGGER IF EXISTS on_purchase_created ON public.purchases;
CREATE TRIGGER on_purchase_created
AFTER INSERT ON public.purchases
FOR EACH ROW EXECUTE FUNCTION public.create_minute_pool_on_purchase();

-- Trigger Function: Handle sale allocation (FIFO)
CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER AS $$
DECLARE
  pool_record RECORD;
  remaining_minutes_to_allocate numeric;
  allocation_amount numeric;
BEGIN
  remaining_minutes_to_allocate := NEW.minutes_allocated;

  -- Lock the pool row to prevent race conditions
  SELECT * INTO pool_record FROM public.minute_pools WHERE id = NEW.pool_id FOR UPDATE;

  IF pool_record.minutes_remaining < remaining_minutes_to_allocate THEN
    RAISE EXCEPTION 'Insufficient minutes in pool %: available %, required %', NEW.pool_id, pool_record.minutes_remaining, remaining_minutes_to_allocate;
  END IF;

  UPDATE public.minute_pools
  SET minutes_remaining = minutes_remaining - remaining_minutes_to_allocate
  WHERE id = NEW.pool_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger: Before allocation insert
DROP TRIGGER IF EXISTS on_sale_allocation_created ON public.sale_allocations;
CREATE TRIGGER on_sale_allocation_created
BEFORE INSERT ON public.sale_allocations
FOR EACH ROW EXECUTE FUNCTION public.handle_sale_allocation();

-- VIEW: daily_summary
CREATE OR REPLACE VIEW public.daily_summary AS
WITH sales_by_day AS (
    SELECT
        s.deal_date AS day,
        SUM(s.minutes) AS minutes_sold,
        COUNT(DISTINCT s.client_id) AS clients_served,
        SUM(s.amount * COALESCE(fx.rate, 1.0)) AS revenue_native -- Convert to USD
    FROM public.sales s
    LEFT JOIN public.fx_rates fx
      ON s.currency_code = fx.from_code
      AND fx.to_code = 'USD'
      AND s.deal_date = fx.rate_date
    GROUP BY s.deal_date
),
purchases_by_day AS (
    SELECT
        p.deal_date AS day,
        SUM(p.minutes) AS minutes_purchased,
        COUNT(DISTINCT p.vendor_id) AS vendors_used,
        SUM(p.amount * COALESCE(fx.rate, 1.0)) AS total_cogs_native -- Convert to USD
    FROM public.purchases p
    LEFT JOIN public.fx_rates fx
      ON p.currency_code = fx.from_code
      AND fx.to_code = 'USD'
      AND p.deal_date = fx.rate_date
    GROUP BY p.deal_date
)
SELECT
    COALESCE(s.day, p.day) AS day,
    s.minutes_sold,
    s.clients_served,
    s.revenue_native,
    p.minutes_purchased,
    p.vendors_used,
    p.total_cogs_native
FROM sales_by_day s
FULL OUTER JOIN purchases_by_day p ON s.day = p.day;

-- VIEW: daily_gross_profit
CREATE OR REPLACE VIEW public.daily_gross_profit AS
WITH sale_costs AS (
  SELECT
    s.id AS sale_id,
    s.deal_date,
    sa.minutes_allocated,
    p.rate_per_min,
    -- Convert purchase cost to USD for COGS calculation
    (sa.minutes_allocated * p.rate_per_min * COALESCE(p_fx.rate, 1.0)) AS cost_of_minutes_usd
  FROM public.sales s
  JOIN public.sale_allocations sa ON s.id = sa.sale_id
  JOIN public.minute_pools mp ON sa.pool_id = mp.id
  JOIN public.purchases p ON mp.purchase_id = p.id
  LEFT JOIN public.fx_rates p_fx
    ON p.currency_code = p_fx.from_code
    AND p_fx.to_code = 'USD'
    AND p.deal_date = p_fx.rate_date
),
cogs_by_day AS (
  SELECT
    deal_date AS day,
    SUM(cost_of_minutes_usd) AS cogs
  FROM sale_costs
  GROUP BY deal_date
),
revenue_by_day AS (
  SELECT
    deal_date AS day,
    -- Convert sale revenue to USD
    SUM(amount * COALESCE(s_fx.rate, 1.0)) AS revenue
  FROM public.sales s
  LEFT JOIN public.fx_rates s_fx
    ON s.currency_code = s_fx.from_code
    AND s_fx.to_code = 'USD'
    AND s.deal_date = s_fx.rate_date
  GROUP BY deal_date
)
SELECT
  r.day,
  r.revenue,
  c.cogs,
  (r.revenue - c.cogs) AS gross_profit
FROM revenue_by_day r
JOIN cogs_by_day c ON r.day = c.day;


-- RLS Policies
-- Profiles
CREATE POLICY "Users can only view their own profile" ON public.profiles FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Admins can manage all profiles" ON public.profiles FOR ALL USING (get_user_role() = 'admin');

-- Currencies
CREATE POLICY "All authenticated users can read currencies" ON public.currencies FOR SELECT USING (auth.role() = 'authenticated');

-- Vendors
CREATE POLICY "All authenticated users can read vendors" ON public.vendors FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "Admins and IT can create vendors" ON public.vendors FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update vendors" ON public.vendors FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete vendors" ON public.vendors FOR DELETE USING (get_user_role() = 'admin');

-- Clients
CREATE POLICY "All authenticated users can read clients" ON public.clients FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "Admins and IT can create clients" ON public.clients FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update clients" ON public.clients FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete clients" ON public.clients FOR DELETE USING (get_user_role() = 'admin');

-- Purchases
CREATE POLICY "All authenticated users can read purchases" ON public.purchases FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "Admins and IT can create purchases" ON public.purchases FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update purchases" ON public.purchases FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete purchases" ON public.purchases FOR DELETE USING (get_user_role() = 'admin');

-- Sales
CREATE POLICY "All authenticated users can read sales" ON public.sales FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "Admins and IT can create sales" ON public.sales FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins and IT can update sales" ON public.sales FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete sales" ON public.sales FOR DELETE USING (get_user_role() = 'admin');

-- Minute Pools & Allocations
CREATE POLICY "All authenticated users can read pools and allocations" ON public.minute_pools FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "All authenticated users can read sale allocations" ON public.sale_allocations FOR SELECT USING (auth.role() = 'authenticated');
-- (Insert/Update/Delete are handled by triggers and service functions)

-- FX Rates
CREATE POLICY "All authenticated users can read FX rates" ON public.fx_rates FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "Admins can manage FX rates" ON public.fx_rates FOR ALL USING (get_user_role() = 'admin');

-- Event Log
CREATE POLICY "Admins can view event log" ON public.event_log FOR SELECT USING (get_user_role() = 'admin');

-- Storage (Attachments)
CREATE POLICY "Admins and IT can upload files" ON storage.objects FOR INSERT WITH CHECK (bucket_id = 'lineone-ops' AND get_user_role() IN ('admin', 'it'));
CREATE POLICY "Authenticated users can view their own files" ON storage.objects FOR SELECT USING (bucket_id = 'lineone-ops' AND owner = auth.uid());
CREATE POLICY "Admins can delete any file" ON storage.objects FOR DELETE USING (bucket_id = 'lineone-ops' AND get_user_role() = 'admin');

-- Set security definer on views for RLS
ALTER VIEW public.daily_summary OWNER TO postgres;
ALTER VIEW public.daily_gross_profit OWNER TO postgres;
GRANT SELECT ON public.daily_summary TO authenticated;
GRANT SELECT ON public.daily_gross_profit TO authenticated;
