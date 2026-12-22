# TempoTrack — User & Administrator Guide

**Smart Transportation. Simple Management.**

## Supported Roles (4 Distinct Dashboards)
| Role | Primary Device | What They Can Do |
| --- | --- | --- |
| **Main Admin** | Web Dashboard | Manage ALL companies, independent owners, Business Managers, drivers, vehicles, sessions, activity logs, audit logs, and cross-company analytics. |
| **Business Manager** | Web Dashboard | Manage assigned company's vehicles, drivers, trips, payments, fuel, expenses, ledger, and reports (isolated from other companies). |
| **Independent Vehicle Owner** | Web & Android | Manage personal vehicles, trips, partner companies, partial payments, diesel purchases, maintenance expenses, and monthly P&L without registering a legal company. |
| **Driver** | Android App | Record trips, multiple goods items, kilometres, and permitted fuel/expenses for ONLY their currently assigned vehicle (works offline!). |

## Daily Owner / Driver Workflow (Android)
1. **Before trip / Offline:** Open **Add Trip** → pick date (default today), pickup & destination companies, add one or more **Goods Items**, enter distance & base/extra charges → tap **Save Trip**.
2. **Partial Payment:** Open **More → Payments** → select trip (shows live remaining balance) → enter Cash/UPI/Bank amount. Overpayments are blocked automatically.
3. **Diesel / Maintenance:** Open **Expenses** → tap **Add Diesel** *(labelled Diesel Purchases, not consumption)* or **Add Expense**.
4. **Syncing:** Open **More → Sync Center** to view pending Outbox items, retry failures, and tap **Sync Now**. Local copies are never deleted after syncing.
5. **Tamil / English & Dark Mode:** Toggle anytime in **More**.

## Monthly Administrator Workflow (Web)
1. Sign in at your `*.pages.dev` URL.
2. Check **Overview / Main Admin Command Center** for live KPIs, cross-company revenue comparisons, role distribution, sessions, and audit logs.
3. Open **Reports** to review Revenue Earned vs. Cash Collected vs. Operating Profit and click **PDF / Print**, **CSV**, **Excel**, or **Backup JSON**.
