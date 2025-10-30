-- Seed data for Lineone Operations Center

-- To clear data before re-seeding, uncomment and run the following lines:
-- TRUNCATE TABLE public.sale_allocations, public.sales, public.minute_pools, public.purchases, public.clients, public.vendors, public.profiles RESTART IDENTITY CASCADE;
-- DELETE FROM auth.users;

-- 1. Seed Currencies (if not already present)
INSERT INTO public.currencies (code, name) VALUES
('USD', 'United States Dollar'),
('EUR', 'Euro'),
('GBP', 'British Pound Sterling'),
('INR', 'Indian Rupee')
ON CONFLICT (code) DO NOTHING;

-- 2. Seed Vendors
-- Passwords are all 'password' for these test users.
INSERT INTO public.vendors (id, name, currency_code, contact_email) VALUES
('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'Global Telco', 'USD', 'contact@globaltelco.com'),
('3c27a361-a48b-4b95-a228-76342cb41c77', 'Minutes R Us', 'EUR', 'sales@minutesrus.com');

-- 3. Seed Clients
INSERT INTO public.clients (id, name, billing_currency_code, contact_email) VALUES
('d2a0a1f1-0b3a-4b0e-9b1a-8c7a6e5b4d3c', 'VoIP Solutions Inc.', 'USD', 'billing@voipsolutions.com'),
('f5b2c1e1-1b0a-4a9e-8b6a-9c8b7e6d5c4b', 'Call Center Hub', 'USD', 'accounts@callcenterhub.com');

-- 4. Create dummy users and profiles
-- Note: Replace with actual user IDs from your Supabase Auth dashboard after creating users.
-- This part is illustrative. You need to create users in the Supabase UI
-- and then create profile entries for them with the correct user_id.

-- Example of how you would insert a profile for a user you created:
-- INSERT INTO public.profiles (user_id, role) VALUES
-- ('<user_id_for_admin_user>', 'admin'),
-- ('<user_id_for_it_user>', 'it'),
-- ('<user_id_for_viewer_user>', 'viewer');


-- 5. Seed Purchases
-- These will automatically create minute_pools via a trigger.
-- The id column is now a valid UUID.
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('a4e1e2f1-6a8d-4b8a-9e1e-2c7b6a9c1d3f', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000, 0.0100, 'USD'),
('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4g', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-22', 20000, 0.0095, 'USD'),
('c6f3f4g3-8c0f-4d0c-bf3g-4e9d8c1e3f5h', '3c27a361-a48b-4b95-a228-76342cb41c77', '2024-07-21', 50000, 0.0085, 'EUR');

-- 6. Seed Sales
-- These will trigger the allocation process via a trigger that calls an edge function.
-- The id column is now a valid UUID.
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('d7g4g5h4-9d1g-4e1d-cg4h-5f0e9d2f4g6i', 'd2a0a1f1-0b3a-4b0e-9b1a-8c7a6e5b4d3c', '2024-07-23', 12000, 0.0250, 'USD'),
('e8h5h6i5-0e2h-4f2e-dh5i-6g1f0e3g5h7j', 'f5b2c1e1-1b0a-4a9e-8b6a-9c8b7e6d5c4b', '2024-07-24', 5000, 0.0280, 'USD');


-- Note on Allocations:
-- The 'sale_allocations' table is populated automatically by the 'handle_sale_allocation' trigger
-- which is invoked after a new row is inserted into the 'sales' table.
-- The trigger calls the 'allocate-sale' Edge Function to perform the FIFO allocation logic.
-- You do not need to seed this table manually.

-- Note on FX Rates:
-- The application assumes a native currency of USD. For transactions in other currencies,
-- it will require FX rates to be present in the `fx_rates` table for accurate PnL reporting in the native currency.
-- Example:
INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
('2024-07-21', 'EUR', 'USD', 1.08)
ON CONFLICT (rate_date, from_code, to_code) DO NOTHING;

-- Log that seeding is complete
INSERT INTO public.event_log (action, meta) VALUES ('seed_script_completed', '{"timestamp": "' || now() || '"}');

-- Example of how to manually test the sale allocation function if needed
-- SELECT net.http_post(
--     url:='https://<your-project-ref>.supabase.co/functions/v1/allocate-sale',
--     headers:='{"Authorization": "Bearer <your-service-role-key>", "Content-Type": "application/json"}'::jsonb,
--     body:=('{"sale_id": "' || 'e8h5h6i5-0e2h-4f2e-dh5i-6g1f0e3g5h7j' || '"}')::jsonb
-- );

