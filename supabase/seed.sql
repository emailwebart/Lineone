-- Seed data for Lineone Operations Center

-- Ensure this script is idempotent by using ON CONFLICT DO NOTHING
-- or by clearing tables first (use with caution in production).

-- For this seed script, we will assume tables are empty.

-- 1. Seed Currencies (if not already present)
INSERT INTO public.currencies (code, name) VALUES
('USD', 'United States Dollar'),
('EUR', 'Euro'),
('INR', 'Indian Rupee')
ON CONFLICT (code) DO NOTHING;

-- 2. Seed Vendors
-- Replace with your own vendor data. UUIDs are generated here.
INSERT INTO public.vendors (id, name, contact_email, currency_code) VALUES
('1b747065-9831-4e42-9599-906509930fcf', 'VOIP International', 'contact@voip-intl.com', 'USD'),
('2f961e56-11f8-4447-97a1-24950e1814b0', 'Global Tel', 'sales@globaltel.com', 'EUR'),
('a5e1e127-14a5-4f4c-8f4b-2f643e80f93e', 'Asia Connect', 'support@asiaconnect.net', 'INR')
ON CONFLICT (id) DO NOTHING;

-- 3. Seed Clients
-- Replace with your own client data. UUIDs are generated here.
INSERT INTO public.clients (id, name, contact_email, billing_currency_code) VALUES
('b1d2e3f4-5678-4a9b-8cdef-1234567890ab', 'Enterprise Connect', 'billing@enterpriseconnect.com', 'USD'),
('c2a3b4d5-6789-4b1c-9defa-2345678901bc', 'Innovate Solutions', 'accounts@innovatesolutions.com', 'USD'),
('d3b4c5e6-7890-4c2d-8efab-3456789012cd', 'Startup Hub', 'payments@startuphub.io', 'INR')
ON CONFLICT (id) DO NOTHING;

-- 4. Seed Purchases
-- Note: The 'amount' column is generated automatically by a trigger.
-- The associated minute_pools are also created automatically by a trigger.
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code, notes) VALUES
('4a9a0e1c-51b7-4a0b-937c-3f41e57c848e', '1b747065-9831-4e42-9599-906509930fcf', '2024-07-20', 10000.00, 0.0100, 'USD', 'Standard morning purchase.'),
('5f68e0d9-2c3b-4f9e-a1a7-5c29a8d4a4a5', '2f961e56-11f8-4447-97a1-24950e1814b0', '2024-07-22', 20000.00, 0.0095, 'EUR', 'Deal with European provider.'),
('6e7f8a9b-1d2c-4b3e-8f9a-4d5e6f7a8b9c', 'a5e1e127-14a5-4f4c-8f4b-2f643e80f93e', '2024-07-25', 50000.00, 0.7500, 'INR', 'Bulk purchase for local termination.')
ON CONFLICT (id) DO NOTHING;

-- 5. Seed Sales
-- Note: The 'amount' column is generated automatically by a trigger.
-- The sale_allocations are created by invoking the 'allocate-sale' edge function after insert.
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code, notes) VALUES
('7a8b9c0d-1e2f-4a3b-8e9f-6a7b8c9d0e1f', 'b1d2e3f4-5678-4a9b-8cdef-1234567890ab', '2024-07-26', 5000.00, 0.0250, 'USD', 'Initial sale to new enterprise client.'),
('8b9c0d1e-2f3a-4b4c-9f0a-7b8c9d0e1f2a', 'c2a3b4d5-6789-4b1c-9defa-2345678901bc', '2024-07-27', 12000.00, 0.0240, 'USD', 'Follow-up sale for Innovate Solutions.'),
('9c0d1e2f-3a4b-4c5d-a0b1-8c9d0e1f2a3b', 'd3b4c5e6-7890-4c2d-8efab-3456789012cd', '2024-07-28', 30000.00, 1.8000, 'INR', 'Large volume for Startup Hub local traffic.')
ON CONFLICT (id) DO NOTHING;

-- 6. Seed Profiles
-- Please replace the user_id with actual user UUIDs from your auth.users table.
-- You can find these in the Supabase Dashboard under Authentication -> Users.
-- Example: INSERT INTO public.profiles (user_id, role) VALUES ('your-actual-user-uuid', 'admin');
-- You must have at least one 'admin' to access all features.
-- Example user IDs (DO NOT USE THESE, REPLACE THEM):
-- '00000000-0000-0000-0000-000000000001'
-- '00000000-0000-0000-0000-000000000002'

-- INSERT INTO public.profiles (user_id, role) VALUES
-- ('<replace-with-admin-user-id>', 'admin'),
-- ('<replace-with-it-user-id>', 'it'),
-- ('<replace-with-viewer-user-id>', 'viewer')
-- ON CONFLICT (user_id) DO NOTHING;


-- Note on FX Rates:
-- The application logic might require FX rates for reporting across different currencies.
-- It's recommended to have a separate process to populate the `fx_rates` table daily.
-- Example:
-- INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
-- ('2024-07-29', 'EUR', 'USD', 1.09),
-- ('2024-07-29', 'INR', 'USD', 0.012)
-- ON CONFLICT (rate_date, from_code, to_code) DO UPDATE SET rate = EXCLUDED.rate;
--
-- End of seed data.
