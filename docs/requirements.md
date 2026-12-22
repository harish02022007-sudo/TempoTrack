# TempoTrack — Business Requirements

## Overview
TempoTrack replaces manual diary-based bookkeeping for a mini-tempo / goods transportation business operating in Tamil Nadu, India. The vehicle owner transports industrial goods (metal items, rods, machine patterns, machinery components, heavy materials) between partner companies with multiple trips per day.

## Users & Roles
| Role | Primary Client | Responsibilities |
| --- | --- | --- |
| **Owner / Driver** | Android App (Flutter) | Record trips, multiple goods items, partial payments, diesel purchases, maintenance expenses, view daily/monthly summaries, work offline. |
| **Administrator** | Web Dashboard (React) | View business analytics, manage trips/companies/payments/expenses, export reports, monitor sync status and audit history. |

## Core Functional Modules
1. Authentication & role-based access (Supabase Auth + RLS)
2. Executive dashboard (KPIs, charts, recent trips, pending payments)
3. Trip management with multiple goods items (`trip_items`)
4. Company management (senders & receivers, trip history, balance)
5. Payment management (partial/instalment payments against trips)
6. Fuel management (diesel purchases clearly distinguished from consumption)
7. Vehicle maintenance & other expenses with receipt storage
8. Financial reports (revenue earned vs. cash collected vs. outstanding vs. operating profit)
9. Offline-first Android storage (SQLite + Drift) with Outbox sync queue
10. Full Tamil (தமிழ்) and English localization
11. Optional voice-assisted trip entry (editable confirmation before saving)
12. Exports (PDF, CSV, Excel-compatible) and manual backup/restore
13. Security, RLS, soft deletion, and audit history

## Financial Accounting Rules
- **Revenue earned:** Sum of completed, billable trip charges and approved additional charges for trips dated in the selected period.
- **Cash collected:** Sum of valid payments received during the selected period.
- **Outstanding balance:** Total unpaid revenue across relevant trips minus all valid payments applied to those trips.
- **Operating profit:** Revenue earned − Expenses incurred during the selected period.
- **Cash flow:** Reported separately from operating profit.
- **Precision:** All monetary amounts use PostgreSQL `NUMERIC`/`DECIMAL`, never floating-point.
- **Fuel accounting:** Diesel purchases are labelled as **Diesel Purchases**, not assumed fuel consumed.

## Budget Constraint (₹0)
Only free tools and free-tier cloud services are permitted:
- Supabase Free (PostgreSQL, Auth, Storage, RLS)
- Cloudflare Pages Free (`pages.dev` hosting)
- GitHub Free (private repository)
- Local SQLite/Drift on Android
- Direct APK installation (no Google Play developer fee)
