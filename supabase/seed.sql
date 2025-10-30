-- Seed data for Lineone Operations Center

-- Ensure required extensions are enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. Seed Currencies
-- Using INSERT ... ON CONFLICT to avoid errors on re-running the script
INSERT INTO public.currencies (code, name) VALUES
('USD', 'US Dollar'),
('EUR', 'Euro'),
('GBP', 'British Pound'),
('INR', 'Indian Rupee')
ON CONFLICT (code) DO NOTHING;

-- 2. Seed Vendors
-- Using INSERT ... ON CONFLICT to avoid errors on re-running the script
INSERT INTO public.vendors (id, name, contact_email, currency_code) VALUES
('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'Global Telco', 'accounts@globaltelco.com', 'USD'),
('f2b5a68d-8256-4c48-b0a6-8e5f3a02c3b2', 'Euro Connect', 'billing@euroconnect.com', 'EUR'),
('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', 'India Voice', 'contact@indiavoice.net', 'INR')
ON CONFLICT (id) DO NOTHING;


-- 3. Seed Clients
-- Using INSERT ... ON CONFLICT to avoid errors on re-running the script
INSERT INTO public.clients (id, name, contact_email, billing_currency_code) VALUES
('c1d9e2f4-3b5a-4e8c-9b1d-0a7c6e9b3a1d', 'VOIP Solutions Inc.', 'contact@voipsolutions.com', 'USD'),
('d9e8f7a6-5b4c-3d2e-1f0a-9b8c7d6e5f4d', 'Call Center Pro', 'billing@ccpro.com', 'GBP'),
('a3b2c1d0-9e8f-7a6b-5c4d-3e2f1a0b9c8d', 'GlobalTalk', 'accounts@globaltalk.com', 'EUR')
ON CONFLICT (id) DO NOTHING;


-- 4. Seed Purchases
-- This will also trigger the creation of corresponding minute_pools
TRUNCATE public.purchases CASCADE; -- Clear existing purchases and related pools/allocations
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000, 0.0100, 'USD'),
('1a2b3c4d-5e6f-7a8b-9c0d-1e2f3a4b5c6d', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-22', 20000, 0.0095, 'USD'),
('f1e2d3c4-b5a6-9878-8f7e-6d5c4b3a2a1f', 'f2b5a68d-8256-4c48-b0a6-8e5f3a02c3b2', '2024-07-21', 5000, 0.0120, 'EUR'),
('c3b2a1f0-e9d8-c7b6-a5b4-948372615049', 'b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', '2024-07-23', 50000, 0.80, 'INR');

-- 5. Seed Sales
-- Note: Manually creating sales here won't trigger the edge function for allocation.
-- The expectation is that sales are created via the app, which then calls the function.
-- To test allocation, you'd create a sale in the app.
TRUNCATE public.sales CASCADE; -- Clear existing sales and related allocations
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('d1e2f3a4-b5c6-d7e8-f9a0-b1c2d3e4f5a6', 'c1d9e2f4-3b5a-4e8c-9b1d-0a7c6e9b3a1d', '2024-07-25', 12000, 0.0200, 'USD');


-- 6. Seed FX Rates
TRUNCATE public.fx_rates;
INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
('2024-07-21', 'EUR', 'USD', 1.08),
('2024-07-23', 'INR', 'USD', 0.012),
('2024-07-25', 'USD', 'USD', 1.00), -- Identity rate
('2024-07-25', 'GBP', 'USD', 1.25),
('2024-07-25', 'EUR', 'USD', 1.085);


-- You will need to manually call the 'allocate-sale' edge function for the sale seeded above
-- to see the allocations and profit calculations. For example, using Supabase CLI:
-- supabase functions invoke allocate-sale --payload '{"sale_id":"d1e2f3a4-b5c6-d7e8-f9a0-b1c2d3e4f5a6"}'
