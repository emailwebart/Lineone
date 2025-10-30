-- Seed data for Lineone Operations Center

-- Ensure this script is idempotent by cleaning up existing data.
-- Use TRUNCATE ... RESTART IDENTITY to reset auto-incrementing keys and CASCADE to clear dependent tables.
TRUNCATE public.users, public.profiles, public.vendors, public.clients, public.currencies, public.fx_rates, public.purchases RESTART IDENTITY CASCADE;

--
-- Seed data for currencies
--
INSERT INTO public.currencies (code, name) VALUES
('USD', 'United States Dollar'),
('EUR', 'Euro'),
('INR', 'Indian Rupee');

--
-- Seed data for fx_rates (Example rates, should be updated with a real service)
--
INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
(CURRENT_DATE, 'EUR', 'USD', 1.08),
(CURRENT_DATE, 'INR', 'USD', 0.012);

--
-- Seed data for vendors
--
INSERT INTO public.vendors (id, name, currency_code, contact_email) VALUES
('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'Global Telco', 'USD', 'contact@globaltelco.com'),
('e3e7a0e1-2e29-4b31-9f79-28292851536c', 'ConnectFast', 'EUR', 'billing@connectfast.com'),
('f8e7a0e1-2e29-4b31-9f79-28292851536d', 'Vani Voice', 'INR', 'accounts@vanivoice.in');

--
-- Seed data for clients
--
INSERT INTO public.clients (id, name, billing_currency_code, contact_email) VALUES
('c1e7a0e1-2e29-4b31-9f79-28292851536e', 'BizConnect', 'USD', 'ceo@bizconnect.com'),
('c2e7a0e1-2e29-4b31-9f79-28292851536f', 'EuroTalk', 'EUR', 'purchasing@eurotalk.eu');

--
-- Seed data for purchases
-- This will automatically trigger the creation of minute_pools
--
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('b5e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4a', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000.0000, 0.010000, 'USD'),
('b6e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4b', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-22', 20000, 0.0095, 'USD'),
('b7e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4c', 'e3e7a0e1-2e29-4b31-9f79-28292851536c', '2024-07-21', 50000, 0.0080, 'EUR'),
('b8e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4d', 'f8e7a0e1-2e29-4b31-9f79-28292851536d', '2024-07-23', 100000, 0.75, 'INR');

--
-- Seed data for sales
-- This will automatically trigger the allocate_sale Edge Function
--
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('d1e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4e', 'c1e7a0e1-2e29-4b31-9f79-28292851536e', '2024-07-25', 12000, 0.015, 'USD'),
('d2e2e3f2-7b9e-4c9b-ae2f-3d8c7b0d2e4f', 'c2e7a0e1-2e29-4b31-9f79-28292851536f', '2024-07-26', 30000, 0.012, 'EUR');

-- Note: No need to seed `minute_pools` or `sale_allocations` directly.
-- The database triggers and edge functions handle their creation.

-- Note: `profiles` table is seeded when users are created and roles are assigned.
-- You can manually insert profiles for test users like this:
-- INSERT INTO public.profiles (user_id, role) VALUES ('<user_id_from_auth.users>', 'admin');
