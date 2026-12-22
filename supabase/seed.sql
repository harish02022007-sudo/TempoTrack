-- =============================================================================
-- TempoTrack — DEVELOPMENT ONLY Seed Data
-- WARNING: DO NOT run this in your live production database!
-- Includes the exact reconciliation test scenario:
--   Trip 1: ₹2,000 (Dec) -> ₹1,000 paid Dec, ₹1,000 paid Jan
--   Trip 2: ₹3,000 (Dec) -> ₹3,000 paid Dec
--   Fuel purchase: ₹1,500 (Dec)
--   Maintenance:   ₹500 (Dec)
--   Other expense: ₹200 (Dec)
-- =============================================================================

INSERT INTO public.businesses (id, name, currency, location)
VALUES ('11111111-1111-1111-1111-111111111111', 'Demo Tempo Logistics', 'INR', 'Chennai, Tamil Nadu')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vehicles (id, business_id, registration_no, vehicle_name, fuel_type)
VALUES (
  '22222222-2222-2222-2222-222222222222',
  '11111111-1111-1111-1111-111111111111',
  'TN-10-AB-1234',
  'Tata Ace Gold Diesel',
  'Diesel'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.companies (id, business_id, name, contact_person, phone, location)
VALUES
  ('33333333-3333-3333-3333-333333333301', '11111111-1111-1111-1111-111111111111', 'Sri Murugan Steel Works', 'Senthil Kumar', '+91 98401 22310', 'Ambattur, Chennai'),
  ('33333333-3333-3333-3333-333333333302', '11111111-1111-1111-1111-111111111111', 'Kaveri Precision Tools', 'Ramesh Babu', '+91 94442 18765', 'Guindy, Chennai'),
  ('33333333-3333-3333-3333-333333333303', '11111111-1111-1111-1111-111111111111', 'Lakshmi Foundry Pvt Ltd', 'Meenakshi Sundaram', '+91 98412 55901', 'Thirumudivakkam')
ON CONFLICT (id) DO NOTHING;

-- Trip 1: ₹2,000 in Dec 2026 (multiple goods items)
INSERT INTO public.trips (
  id, business_id, vehicle_id, trip_code, trip_date, start_time,
  pickup_company_id, pickup_location, destination_company_id, destination_location,
  distance_km, base_charge, additional_charge, status
) VALUES (
  '44444444-4444-4444-4444-444444444401',
  '11111111-1111-1111-1111-111111111111',
  '22222222-2222-2222-2222-222222222222',
  'TRP-DEMO-001',
  '2026-12-10',
  '08:30',
  '33333333-3333-3333-3333-333333333301',
  'Ambattur',
  '33333333-3333-3333-3333-333333333302',
  'Guindy',
  28.00,
  1800.00,
  200.00,
  'Completed'
) ON CONFLICT (id) DO NOTHING;

-- Trip 2: ₹3,000 in Dec 2026 (same day or later)
INSERT INTO public.trips (
  id, business_id, vehicle_id, trip_code, trip_date, start_time,
  pickup_company_id, pickup_location, destination_company_id, destination_location,
  distance_km, base_charge, additional_charge, status
) VALUES (
  '44444444-4444-4444-4444-444444444402',
  '11111111-1111-1111-1111-111111111111',
  '22222222-2222-2222-2222-222222222222',
  'TRP-DEMO-002',
  '2026-12-10',
  '14:00',
  '33333333-3333-3333-3333-333333333302',
  'Guindy',
  '33333333-3333-3333-3333-333333333303',
  'Thirumudivakkam',
  34.00,
  3000.00,
  0.00,
  'Completed'
) ON CONFLICT (id) DO NOTHING;

-- Multiple goods on Trip 1
INSERT INTO public.trip_items (id, trip_id, business_id, item_name, quantity, unit)
VALUES
  ('55555555-5555-5555-5555-555555555501', '44444444-4444-4444-4444-444444444401', '11111111-1111-1111-1111-111111111111', 'Metal rods', 500, 'kg'),
  ('55555555-5555-5555-5555-555555555502', '44444444-4444-4444-4444-444444444401', '11111111-1111-1111-1111-111111111111', 'Machine patterns', 2, 'units')
ON CONFLICT (id) DO NOTHING;

-- Payments: Trip 1 split across Dec & Jan; Trip 2 paid in full in Dec
INSERT INTO public.payments (id, business_id, trip_id, company_id, payment_date, amount, payment_method, reference_no)
VALUES
  ('66666666-6666-6666-6666-666666666601', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444401', '33333333-3333-3333-3333-333333333301', '2026-12-12', 1000.00, 'Cash', NULL),
  ('66666666-6666-6666-6666-666666666602', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444401', '33333333-3333-3333-3333-333333333301', '2027-01-05', 1000.00, 'UPI', 'UPI20270105001'),
  ('66666666-6666-6666-6666-666666666603', '11111111-1111-1111-1111-111111111111', '44444444-4444-4444-4444-444444444402', '33333333-3333-3333-3333-333333333302', '2026-12-11', 3000.00, 'Bank Transfer', 'IMPS20261211002')
ON CONFLICT (id) DO NOTHING;

-- Fuel purchase: ₹1,500 (auto-calculated via trigger from litres * price_per_litre)
INSERT INTO public.fuel_records (id, business_id, vehicle_id, purchase_date, fuel_station, litres, price_per_litre, odometer_reading, payment_method)
VALUES (
  '77777777-7777-7777-7777-777777777701',
  '11111111-1111-1111-1111-111111111111',
  '22222222-2222-2222-2222-222222222222',
  '2026-12-15',
  'IndianOil — Ambattur',
  15.000,
  100.00,
  48240.00,
  'UPI'
) ON CONFLICT (id) DO NOTHING;

-- Expenses: Maintenance ₹500 + Other ₹200
INSERT INTO public.expenses (id, business_id, vehicle_id, expense_date, category, description, vendor, amount, payment_method)
VALUES
  ('88888888-8888-8888-8888-888888888801', '11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', '2026-12-16', 'Repairs', 'Headlight bulb & bracket fix', 'Sakthi Auto', 500.00, 'Cash'),
  ('88888888-8888-8888-8888-888888888802', '11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222', '2026-12-18', 'Washing', 'Exterior wash', 'CleanRide', 200.00, 'Cash')
ON CONFLICT (id) DO NOTHING;
