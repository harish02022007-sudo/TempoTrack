# TempoTrack — System Architecture

## Three-Layer Architecture

```mermaid
flowchart LR
    subgraph Mobile["Layer 1: Android App (Flutter)"]
        MUI["Material 3 UI\n(Tamil / English)"]
        MDB["SQLite via Drift ORM"]
        MSYNC["Outbox Sync Engine"]
        MUI --> MDB
        MDB --> MSYNC
    end

    subgraph Cloud["Layer 3: Supabase Free Backend"]
        AUTH["Supabase Auth"]
        PG["PostgreSQL + RLS\n& DB Functions"]
        STG["Storage Buckets\n(Receipts)"]
    end

    subgraph Web["Layer 2: Web Dashboard (React + Vite)"]
        WUI["Tailwind + Recharts UI\n(Tamil / English)"]
        WSVC["Supabase JS SDK"]
        WUI --> WSVC
    end

    MSYNC <-->|"HTTPS / Idempotent UUIDs"| PG
    MSYNC <--> AUTH
    MSYNC <--> STG
    WSVC <-->|"HTTPS / RLS"| PG
    WSVC <--> AUTH
    WSVC <--> STG
```

## Technology Stack
| Layer | Technology |
| --- | --- |
| Android Mobile | Flutter, Dart, Material 3, SQLite, Drift ORM, Supabase Flutter SDK, `intl` localization |
| Web Dashboard | React 18/19, TypeScript (strict), Vite, Tailwind CSS, Lucide Icons, Recharts, Supabase JS SDK |
| Cloud Backend | Supabase Free (PostgreSQL, Auth, Storage, Row Level Security, PL/pgSQL functions) |
| Web Hosting | Cloudflare Pages Free (`*.pages.dev`) |
| Source Control | GitHub Free (private repo) |

## Key Design Decisions
1. **No mandatory paid server:** Supabase PostgreSQL functions, constraints, transactions, and RLS handle trusted business operations.
2. **Offline-first mobile:** Local SQLite records are always preserved — syncing never deletes local business history.
3. **Strict monorepo:** Clean separation between `mobile_app/`, `web_dashboard/`, `supabase/`, and `docs/`.
4. **Demo isolation:** Phase 1 UI uses clearly badged mock/demo datasets that are never mixed into production calculations.
5. **Tamil & English first-class:** Both clients share consistent translation keys and Unicode Tamil font rendering (`Noto Sans Tamil` + `Inter` / `Plus Jakarta Sans`).
