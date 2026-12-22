# TempoTrack — Supabase Setup Guide (₹0 Free Tier)

> Complete these steps in your browser once you are ready to connect the live cloud database.

## 1. Create a Free Supabase Project
1. Go to https://supabase.com and sign in with GitHub or email (**Free plan — ₹0**).
2. Click **New Project**:
   - Name: `tempotrack`
   - Region: **Mumbai (ap-south-1)** (closest to Tamil Nadu for lowest latency!)
   - Database Password: Save it in a password manager (never put it in Git).

## 2. Run the 4 SQL Migrations (in exact order)
Open **SQL Editor → New Query** in your Supabase Dashboard and run each file one by one:
1. `supabase/migrations/00001_initial_schema.sql`
2. `supabase/migrations/00002_financial_functions_and_audit.sql`
3. `supabase/migrations/00003_rls_and_storage.sql`
4. `supabase/migrations/00004_security_and_financial_audit_fixes.sql`

## 3. Run the Validation Test Suite
Run `supabase/tests/phase2_validation.sql` in **SQL Editor**.
- Expected output: `NOTICE: ALL PHASE 2 DATABASE VALIDATION TESTS PASSED!`
- It rolls back automatically so zero test data stays in your database.

## 4. Configure Environment Variables (Never Commit!)
Go to **Project Settings → API** in Supabase and copy:
- **Project URL**
- **anon public key** *(NEVER copy the `service_role` key into frontend or mobile code!)*

Copy `.env.example` to `web_dashboard/.env.local` and fill in:
```env
VITE_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

## 5. Free-Tier Limits to Remember
- Database: ~500 MB (plenty for tens of thousands of trips)
- Storage (receipts): ~1 GB
- Inactive projects pause after 7 days (can be unpaused free from the dashboard)
- Automatic daily backups are **not** included on Free — use manual exports in Phase 6.
