-- SEED DATA for Lineone Operations Center

-- Ensure this script is idempotent by cleaning up existing data
TRUNCATE TABLE public.vendors, public.clients, public.currencies, public.purchases, public.sales, public.sale_allocations, public.minute_pools, public.attachments, public.profiles RESTART IDENTITY CASCADE;

-- 1. Seed Currencies
INSERT INTO public.currencies (code, name) VALUES
('USD', 'United States Dollar'),
('EUR', 'Euro'),
('INR', 'Indian Rupee')
ON CONFLICT (code) DO NOTHING;

-- 2. Seed Vendors
INSERT INTO public.vendors (id, name, contact_email, currency_code) VALUES
('a8e7a0e1-2e29-4b31-9f79-28292851536b', 'Global Telco', 'contact@globaltelco.com', 'USD'),
('f8c3f4e1-2b1b-4b1a-9c0a-0b9b3f4e1b1b', 'Minute Masters', 'sales@minutemasters.net', 'EUR'),
('c2a9a3b8-3e9a-4e2b-8d6e-9e7c5d3d1f0c', 'India Comms', 'support@indiacomms.in', 'INR');

-- 3. Seed Clients
INSERT INTO public.clients (id, name, contact_email, billing_currency_code) VALUES
('b1d2e3f4-5g6h-7i8j-9k0l-m1n2o3p4q5r6', 'Enterprise Connect', 'billing@enterpriseconnect.com', 'USD'),
('c2d3e4f5-6g7h-8i9j-0k1l-m2n3o4p5q6r7', 'Startup VOIP', 'accounts@startupvoip.co', 'USD'),
('d3e4f5g6-7h8i-9j0k-1l2m-n3o4p5q6r7s8', 'Euro Solutions', 'finance@eurosolutions.de', 'EUR');

-- 4. Seed Purchases
-- Note: The `amount` is calculated by a trigger (minutes * rate_per_min)
INSERT INTO public.purchases (id, vendor_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('e4f5g6h7-8i9j-0k1l-2m3n-o4p5q6r7s8t9', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-20', 10000, 0.0100, 'USD'),
('f5g6h7i8-9j0k-1l2m-3n4o-p5q6r7s8t9u0', 'a8e7a0e1-2e29-4b31-9f79-28292851536b', '2024-07-22', 20000, 0.0095, 'USD'),
('g6h7i8j9-0k1l-2m3n-4o5p-q6r7s8t9u0v1', 'f8c3f4e1-2b1b-4b1a-9c0a-0b9b3f4e1b1b', '2024-07-21', 50000, 0.0080, 'EUR'),
('h7i8j9k0-1l2m-3n4o-5p6q-r7s8t9u0v1w2', 'c2a9a3b8-3e9a-4e2b-8d6e-9e7c5d3d1f0c', '2024-07-23', 100000, 0.75, 'INR');


-- 5. Seed Sales
-- Note: The `amount` is calculated by a trigger (minutes * rate_per_min)
-- These sales will be allocated by the `handle_sale_allocation` trigger.
INSERT INTO public.sales (id, client_id, deal_date, minutes, rate_per_min, currency_code) VALUES
('i8j9k0l1-2m3n-4o5p-6q7r-s8t9u0v1w2x3', 'b1d2e3f4-5g6h-7i8j-9k0l-m1n2o3p4q5r6', '2024-07-24', 5000, 0.018, 'USD'),
('j9k0l1m2-3n4o-5p6q-7r8s-t9u0v1w2x3y4', 'c2d3e4f5-6g7h-8i9j-0k1l-m2n3o4p5q6r7', '2024-07-25', 12000, 0.017, 'USD');

-- 6. Seed FX Rates (example rates for one day)
-- In a real scenario, these would be updated daily.
INSERT INTO public.fx_rates (rate_date, from_code, to_code, rate) VALUES
('2024-07-25', 'EUR', 'USD', 1.08),
('2024-07-25', 'INR', 'USD', 0.012),
('2024-07-25', 'USD', 'USD', 1.00),
('2024-07-25', 'USD', 'EUR', 0.92),
('2024-07-25', 'USD', 'INR', 83.45)
ON CONFLICT (rate_date, from_code, to_code) DO UPDATE SET rate = EXCLUDED.rate;

-- Note on Users/Profiles:
-- User creation is handled by Supabase Auth.
-- You must create users in the Supabase dashboard (Authentication -> Users).
-- Then, you need to add a corresponding entry in the `profiles` table to assign them a role.
-- Example (replace with actual user UUIDs from the auth.users table):
-- INSERT INTO public.profiles (user_id, role) VALUES ('your-user-uuid-here', 'admin');

-- This script sets up the data. Triggers will automatically:
-- 1. Create `minute_pools` from `purchases`.
-- 2. Allocate `sales` against the oldest `minute_pools`.
-- 3. Update `minutes_remaining` in `minute_pools`.
-- You can verify the results in the respective tables after running this seed.
