-- Lineone VOIP Operations - Seed Data

-- 1. Seed Currencies
INSERT INTO public.currencies (code, name) VALUES
('USD', 'United States Dollar'),
('INR', 'Indian Rupee')
ON CONFLICT (code) DO NOTHING;

-- 2. Seed Vendors
-- Use a DO NOTHING on conflict to make seeding idempotent
INSERT INTO public.vendors (id, name, contact_email, currency_code) VALUES
('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'Global Telco Inc.', 'procurement@globaltelco.com', 'USD'),
('f3b4d6e8-2a7e-4c8d-8e6f-4a3b2c1d0f9e', 'VoIP Masters LLC', 'sales@voipmasters.com', 'USD')
ON CONFLICT (name) DO NOTHING;

-- 3. Seed Clients
INSERT INTO public.clients (id, name, contact_email, billing_currency_code) VALUES
('c1a2b3c4-d5e6-f7a8-b9c0-d1e2f3a4b5c6', 'ConnectAll Solutions', 'billing@connectall.com', 'USD'),
('d2b3c4d5-e6f7-a8b9-c0d1-e2f3a4b5c6d7', 'India Call Services', 'accounts@indiacall.in', 'INR')
ON CONFLICT (name) DO NOTHING;

-- Note: User creation and profile seeding must be done after users are created in Supabase Auth.
-- Example (run this manually after creating a user):
-- INSERT INTO public.profiles (user_id, role) VALUES ('<user_id_from_auth>', 'admin');

-- 4. Seed Purchases
-- These will automatically create minute pools via the trigger.
-- Ensure we have a clean slate for purchases and dependent tables
TRUNCATE public.purchases, public.minute_pools, public.sales, public.sale_allocations RESTART IDENTITY CASCADE;

-- Purchase 1 (Oldest)
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('p-001', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000.0000, 0.010000, 'USD');

-- Purchase 2
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('p-002', 'f3b4d6e8-2a7e-4c8d-8e6f-4a3b2c1d0f9e', '2024-07-21', 5000.0000, 0.012000, 'USD');

-- Purchase 3
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('p-003', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-21', 20000.0000, 0.009500, 'USD');

-- 5. Seed Sales & Allocations (MANUAL for demonstration)
-- The application will do this automatically via the 'allocate-sale' edge function.
-- This section demonstrates the expected state after allocation.

-- Sale 1: Partially depletes the first pool
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('s-001', 'c1a2b3c4-d5e6-f7a8-b9c0-d1e2f3a4b5c6', '2024-07-22', 8000.0000, 0.020000, 'USD');
-- Allocation for Sale 1
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-001', id, 8000.0000 FROM public.minute_pools WHERE purchase_id = 'p-001';

-- Sale 2: Depletes the rest of pool 1 and part of pool 2 (cross-pool split)
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('s-002', 'c1a2b3c4-d5e6-f7a8-b9c0-d1e2f3a4b5c6', '2024-07-23', 5000.0000, 0.021000, 'USD');
-- Allocations for Sale 2
-- 2000 minutes from pool 1 (remaining)
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-002', id, 2000.0000 FROM public.minute_pools WHERE purchase_id = 'p-001';
-- 3000 minutes from pool 2
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-002', id, 3000.0000 FROM public.minute_pools WHERE purchase_id = 'p-002';

-- Sale 3: For the INR client
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('s-003', 'd2b3c4d5-e6f7-a8b9-c0d1-e2f3a4b5c6d7', '2024-07-23', 1000.0000, 1.800000, 'INR');
-- Allocation for Sale 3 (from what's left of pool 2)
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-003', id, 1000.0000 FROM public.minute_pools WHERE purchase_id = 'p-002';

-- Sale 4: Consumes rest of pool 2 and part of pool 3
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('s-004', 'c1a2b3c4-d5e6-f7a8-b9c0-d1e2f3a4b5c6', '2024-07-24', 11000.0000, 0.019000, 'USD');
-- Allocations for Sale 4
-- 1000 minutes from pool 2 (remaining)
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-004', id, 1000.0000 FROM public.minute_pools WHERE purchase_id = 'p-002';
-- 10000 minutes from pool 3
INSERT INTO public.sale_allocations (sale_id, pool_id, minutes_allocated)
SELECT 's-004', id, 10000.0000 FROM public.minute_pools WHERE purchase_id = 'p-003';


-- 6. Seed FX Rates
INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
('2024-07-23', 'USD', 'INR', 83.50000000),
('2024-07-24', 'USD', 'INR', 83.55000000)
ON CONFLICT (rate_date, from_code, to_code) DO NOTHING;
