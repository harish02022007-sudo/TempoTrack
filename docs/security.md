# TempoTrack — Security Architecture

- **Authentication:** Supabase Auth (email/password or phone) — zero fake auth in production.
- **Authorization:** Row Level Security (RLS) scoped by `business_id` and role (`owner`, `driver`, `admin`).
- **Secret Handling:** Service-role keys are NEVER embedded in React or Flutter code. Only public `ANON` keys protected by RLS are shipped in clients.
- **Validation:** Both client-side form validation and server-side PostgreSQL CHECK constraints / functions.
- **Auditability:** `audit_logs` records actor, timestamp, action, previous values, and new values.
- **Soft Delete:** Financial records use `deleted_at` so historical audit trails remain intact.
- **Receipts Storage:** Private Supabase Storage buckets with signed URLs scoped by `business_id`.
