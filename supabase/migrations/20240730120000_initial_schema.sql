
-- Enums
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
        CREATE TYPE public.user_role AS ENUM ('admin', 'it', 'viewer');
    END IF;
END
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'attachment_entity') THEN
      CREATE TYPE public.attachment_entity AS ENUM ('purchase', 'sale');
    END IF;
END
$$;


-- Currencies Table
CREATE TABLE IF NOT EXISTS public.currencies (
    code character(3) NOT NULL PRIMARY KEY,
    name text NOT NULL
);

-- Vendors Table
CREATE TABLE IF NOT EXISTS public.vendors (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    name text NOT NULL,
    contact_email text,
    currency_code character(3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT vendors_currency_code_fkey FOREIGN KEY (currency_code) REFERENCES public.currencies(code)
);
COMMENT ON TABLE public.vendors IS 'Stores information about VOIP minute suppliers.';

-- Clients Table
CREATE TABLE IF NOT EXISTS public.clients (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    name text NOT NULL,
    contact_email text,
    billing_currency_code character(3) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT clients_billing_currency_code_fkey FOREIGN KEY (billing_currency_code) REFERENCES public.currencies(code)
);
COMMENT ON TABLE public.clients IS 'Stores information about customers buying VOIP minutes.';

-- Purchases Table
CREATE TABLE IF NOT EXISTS public.purchases (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    vendor_id uuid NOT NULL,
    deal_date date NOT NULL,
    minutes numeric(12,4) NOT NULL,
    rate_per_min numeric(10,6) NOT NULL,
    currency_code character(3) NOT NULL DEFAULT 'USD',
    amount numeric(12,4) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid REFERENCES auth.users(id),
    CONSTRAINT purchases_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id),
    CONSTRAINT purchases_currency_code_fkey FOREIGN KEY (currency_code) REFERENCES public.currencies(code)
);
COMMENT ON TABLE public.purchases IS 'Records the acquisition of VOIP minutes from vendors.';

-- Sales Table
CREATE TABLE IF NOT EXISTS public.sales (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    client_id uuid NOT NULL,
    deal_date date NOT NULL,
    minutes numeric(12,4) NOT NULL,
    rate_per_min numeric(10,6) NOT NULL,
    currency_code character(3) NOT NULL DEFAULT 'USD',
    amount numeric(12,4) GENERATED ALWAYS AS (minutes * rate_per_min) STORED,
    notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    created_by uuid REFERENCES auth.users(id),
    CONSTRAINT sales_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.clients(id),
    CONSTRAINT sales_currency_code_fkey FOREIGN KEY (currency_code) REFERENCES public.currencies(code)
);
COMMENT ON TABLE public.sales IS 'Records the sale of VOIP minutes to clients.';


-- Minute Pools Table
CREATE TABLE IF NOT EXISTS public.minute_pools (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    purchase_id uuid NOT NULL UNIQUE,
    vendor_id uuid NOT NULL,
    minutes_purchased numeric(12,4) NOT NULL,
    minutes_remaining numeric(12,4) NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT minute_pools_purchase_id_fkey FOREIGN KEY (purchase_id) REFERENCES public.purchases(id) ON DELETE CASCADE,
    CONSTRAINT minute_pools_vendor_id_fkey FOREIGN KEY (vendor_id) REFERENCES public.vendors(id)
);
COMMENT ON TABLE public.minute_pools IS 'FIFO pools of purchased minutes available for sale.';

-- Sale Allocations Table
CREATE TABLE IF NOT EXISTS public.sale_allocations (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    sale_id uuid NOT NULL,
    pool_id uuid NOT NULL,
    minutes_allocated numeric(12,4) NOT NULL,
    CONSTRAINT sale_allocations_sale_id_fkey FOREIGN KEY (sale_id) REFERENCES public.sales(id) ON DELETE CASCADE,
    CONSTRAINT sale_allocations_pool_id_fkey FOREIGN KEY (pool_id) REFERENCES public.minute_pools(id)
);
COMMENT ON TABLE public.sale_allocations IS 'Links sales to the specific minute pools they draw from.';

-- Profiles Table
CREATE TABLE IF NOT EXISTS public.profiles (
    user_id uuid NOT NULL PRIMARY KEY,
    role user_role NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);
COMMENT ON TABLE public.profiles IS 'Stores user-specific data and roles.';

-- Attachments Table
CREATE TABLE IF NOT EXISTS public.attachments (
    id uuid DEFAULT gen_random_uuid() NOT NULL PRIMARY KEY,
    entity_type attachment_entity NOT NULL,
    entity_id uuid NOT NULL,
    storage_key text NOT NULL,
    uploaded_at timestamp with time zone DEFAULT now() NOT NULL,
    uploaded_by uuid REFERENCES auth.users(id)
);
COMMENT ON TABLE public.attachments IS 'Stores references to files in Supabase Storage.';

-- Event Log Table
CREATE TABLE IF NOT EXISTS public.event_log (
  id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  action text NOT NULL,
  actor uuid REFERENCES auth.users(id),
  entity_type text,
  entity_id text,
  meta jsonb
);
COMMENT ON TABLE public.event_log IS 'Records significant actions within the system.';

-- FX Rates Table
CREATE TABLE IF NOT EXISTS public.fx_rates (
    rate_date date NOT NULL,
    from_code character(3) NOT NULL,
    to_code character(3) NOT NULL,
    rate numeric(16, 8) NOT NULL,
    PRIMARY KEY (rate_date, from_code, to_code),
    CONSTRAINT fx_rates_from_code_fkey FOREIGN KEY (from_code) REFERENCES public.currencies(code),
    CONSTRAINT fx_rates_to_code_fkey FOREIGN KEY (to_code) REFERENCES public.currencies(code)
);
COMMENT ON TABLE public.fx_rates IS 'Stores daily foreign exchange rates against a base currency (e.g., USD).';


---
--- VIEWS
---
CREATE OR REPLACE VIEW public.daily_gross_profit AS
WITH daily_sales AS (
  SELECT
    s.deal_date AS day,
    s.id AS sale_id,
    s.minutes * s.rate_per_min * COALESCE(fx.rate, 1.0) AS revenue
  FROM sales s
  LEFT JOIN fx_rates fx
    ON s.currency_code = fx.from_code
    AND fx.to_code = 'USD'
    AND s.deal_date = fx.rate_date
),
daily_cogs AS (
  SELECT
    s.deal_date AS day,
    sa.sale_id,
    SUM(sa.minutes_allocated * p.rate_per_min * COALESCE(fx.rate, 1.0)) AS cost
  FROM sale_allocations sa
  JOIN sales s ON sa.sale_id = s.id
  JOIN minute_pools mp ON sa.pool_id = mp.id
  JOIN purchases p ON mp.purchase_id = p.id
  LEFT JOIN fx_rates fx
    ON p.currency_code = fx.from_code
    AND fx.to_code = 'USD'
    AND p.deal_date = fx.rate_date
  GROUP BY s.deal_date, sa.sale_id
)
SELECT
  ds.day,
  SUM(ds.revenue) AS revenue,
  SUM(dc.cost) AS cogs,
  SUM(ds.revenue) - SUM(dc.cost) AS gross_profit
FROM daily_sales ds
JOIN daily_cogs dc ON ds.sale_id = dc.sale_id
GROUP BY ds.day
ORDER BY ds.day;


CREATE OR REPLACE VIEW public.daily_summary AS
SELECT
  p.deal_date AS day,
  COUNT(DISTINCT p.vendor_id) AS vendors_used,
  SUM(p.minutes) AS minutes_purchased,
  NULL::bigint AS clients_served,
  NULL::numeric AS minutes_sold,
  NULL::numeric AS total_cogs_native,
  NULL::numeric AS revenue_native
FROM purchases p
GROUP BY p.deal_date
UNION ALL
SELECT
  s.deal_date AS day,
  NULL::bigint AS vendors_used,
  NULL::numeric AS minutes_purchased,
  COUNT(DISTINCT s.client_id) AS clients_served,
  SUM(s.minutes) AS minutes_sold,
  SUM(sa.minutes_allocated * p.rate_per_min) AS total_cogs_native,
  SUM(s.minutes * s.rate_per_min) as revenue_native
FROM sales s
JOIN sale_allocations sa ON s.id = sa.sale_id
JOIN minute_pools mp ON sa.pool_id = mp.id
JOIN purchases p ON mp.purchase_id = p.id
GROUP BY s.deal_date;


---
--- FUNCTIONS & TRIGGERS
---

-- Get User Role Function
CREATE OR REPLACE FUNCTION public.get_user_role()
RETURNS user_role AS $$
DECLARE
  user_role_val user_role;
BEGIN
  SELECT role INTO user_role_val FROM public.profiles WHERE user_id = auth.uid();
  RETURN user_role_val;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- Function to create a minute pool after a purchase is inserted
CREATE OR REPLACE FUNCTION public.create_minute_pool_on_purchase()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.minute_pools (purchase_id, vendor_id, minutes_purchased, minutes_remaining, created_at)
  VALUES (NEW.id, NEW.vendor_id, NEW.minutes, NEW.minutes, NEW.created_at);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to create minute pool
DROP TRIGGER IF EXISTS on_purchase_insert_create_pool ON public.purchases;
CREATE TRIGGER on_purchase_insert_create_pool
  AFTER INSERT ON public.purchases
  FOR EACH ROW EXECUTE FUNCTION public.create_minute_pool_on_purchase();

-- Function to handle sale allocation and decrement minute pools
CREATE OR REPLACE FUNCTION public.handle_sale_allocation()
RETURNS TRIGGER AS $$
DECLARE
  pool_minutes_remaining numeric;
BEGIN
  -- Lock the pool row to prevent race conditions
  SELECT minutes_remaining INTO pool_minutes_remaining FROM public.minute_pools WHERE id = NEW.pool_id FOR UPDATE;

  IF pool_minutes_remaining < NEW.minutes_allocated THEN
    RAISE EXCEPTION 'Insufficient minutes in pool %', NEW.pool_id;
  END IF;

  UPDATE public.minute_pools
  SET minutes_remaining = minutes_remaining - NEW.minutes_allocated
  WHERE id = NEW.pool_id;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger for sale allocations
DROP TRIGGER IF EXISTS on_sale_allocation_insert_decrement_pool ON public.sale_allocations;
CREATE TRIGGER on_sale_allocation_insert_decrement_pool
  BEFORE INSERT ON public.sale_allocations
  FOR EACH ROW EXECUTE FUNCTION public.handle_sale_allocation();


---
--- RLS POLICIES
---

-- Give users access to their own profile
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Users can insert their own profile" ON public.profiles FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Admins can manage all profiles" ON public.profiles FOR ALL USING (get_user_role() = 'admin');

-- Policies for `purchases`
ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can create purchases" ON public.purchases FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Users can view their own purchases" ON public.purchases FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Admins and IT can update purchases" ON public.purchases FOR UPDATE USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete purchases" ON public.purchases FOR DELETE USING (get_user_role() = 'admin');

-- Policies for `sales`
ALTER TABLE public.sales ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can create sales" ON public.sales FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Users can view sales" ON public.sales FOR SELECT USING (get_user_role() IN ('admin', 'it', 'viewer'));
CREATE POLICY "Admins and IT can update sales" ON public.sales FOR UPDATE USING (get_user_role() IN ('admin', 'it')) WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete sales" ON public.sales FOR DELETE USING (get_user_role() = 'admin');

-- Policies for `clients`
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can create clients" ON public.clients FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "All users can view clients" ON public.clients FOR SELECT USING (true);
CREATE POLICY "Admins and IT can update clients" ON public.clients FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete clients" ON public.clients FOR DELETE USING (get_user_role() = 'admin');

-- Policies for `vendors`
ALTER TABLE public.vendors ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can create vendors" ON public.vendors FOR INSERT WITH CHECK (get_user_role() IN ('admin', 'it'));
CREATE POLICY "All users can view vendors" ON public.vendors FOR SELECT USING (true);
CREATE POLICY "Admins and IT can update vendors" ON public.vendors FOR UPDATE USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can delete vendors" ON public.vendors FOR DELETE USING (get_user_role() = 'admin');

-- Policies for `minute_pools`
ALTER TABLE public.minute_pools ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can view pools" ON public.minute_pools FOR SELECT USING (get_user_role() IN ('admin', 'it'));
-- Direct modification of pools is handled by triggers, so access is restricted.
CREATE POLICY "Admins can manage pools for emergencies" ON public.minute_pools FOR ALL USING (get_user_role() = 'admin');

-- Policies for `sale_allocations`
ALTER TABLE public.sale_allocations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins and IT can view allocations" ON public.sale_allocations FOR SELECT USING (get_user_role() IN ('admin', 'it'));
CREATE POLICY "Admins can manage allocations for emergencies" ON public.sale_allocations FOR ALL USING (get_user_role() = 'admin');

-- Policies for `attachments` and `storage`
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can insert attachments" ON public.attachments FOR INSERT WITH CHECK (auth.uid() = uploaded_by);
CREATE POLICY "Users can view attachments linked to entities they can see" ON public.attachments FOR SELECT USING (
  (get_user_role() IN ('admin', 'it', 'viewer'))
);
CREATE POLICY "Users can delete their own attachments" ON public.attachments FOR DELETE USING (auth.uid() = uploaded_by);

-- Storage Policies
-- This policy allows authenticated users to upload files to the 'lineone-ops' bucket.
CREATE POLICY "Authenticated users can upload files" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'lineone-ops');

-- This policy allows users to view files if they have access to the corresponding record in the public.attachments table.
CREATE POLICY "Users can view files they have access to" ON storage.objects FOR SELECT USING (
  bucket_id = 'lineone-ops' AND
  EXISTS (
    SELECT 1
    FROM public.attachments
    WHERE attachments.storage_key = storage.objects.name
    -- The subquery in the attachments RLS policy for SELECT will be implicitly applied here.
  )
);

-- This policy allows users to delete files they uploaded.
CREATE POLICY "Users can delete their own files" ON storage.objects FOR DELETE USING (
  bucket_id = 'lineone-ops' AND
  EXISTS (
    SELECT 1
    FROM public.attachments
    WHERE attachments.storage_key = storage.objects.name
    AND attachments.uploaded_by = auth.uid()
  )
);
