# TempoTrack

**Smart Transportation. Simple Management.**

A production-ready, **₹0 budget**, bilingual (**Tamil / English**) transportation business management platform for mini-tempo fleets and independent vehicle owners in Tamil Nadu, India.

## Status — All 6 Phases Complete

| Phase | Scope | Status |
| --- | --- | --- |
| **Phase 1** | Monorepo, UI/UX Design System, Tamil/English, Light/Dark | Complete |
| **Phase 2** | Supabase PostgreSQL (6 migrations, 4-role RBAC, RLS, Audit Logs, Triggers) | Complete |
| **Phase 3** | Offline-First Flutter Android App (Outbox, Retry, Conflict Handling, Tests) | Complete |
| **Phase 4** | Web Dashboard (Live Supabase Auth, Main Admin Command Center, Exports) | Complete |
| **Phase 5** | Integration, Financial Reconciliation & QA (`10/10` Flutter tests, `0` TS errors) | Complete |
| **Phase 6** | Cloudflare Pages Free Config, Signed APK Guide, Backup/Restore & User Guide | Complete |

## Monorepo Structure

```text
TempoTrack/
├── mobile_app/        # Flutter + Dart + Material 3 Android app (offline-first)
├── web_dashboard/     # React + TypeScript + Vite + Tailwind + Recharts dashboard
├── supabase/          # Migrations 00001–00006, seed.sql & 3 SQL acceptance suites
├── docs/              # Setup, Architecture, DB Design, QA, Deployment & User Guides
└── infrastructure/    # Cloudflare Pages Free deployment settings
```

## Quick Links
- [Supabase Setup Guide](docs/supabase_setup.md)
- [Phase 5 QA & Reconciliation Report](docs/phase5_qa_report.md)
- [Deployment, Signed APK & Backup Guide](docs/deployment.md)
- [User & Administrator Guide](docs/user_guide.md)
- [Cloudflare Pages Settings](infrastructure/cloudflare_pages.md)
