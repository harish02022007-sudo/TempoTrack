# TempoTrack — Offline Synchronization Strategy

> Planned for **Phase 3 (Android)** and verified in **Phase 5**.

## Outbox Pattern Flow
1. User saves a trip/payment/fuel/expense on Android (with or without internet).
2. App generates a UUID locally, validates inputs, and writes to SQLite (Drift) inside a transaction.
3. App inserts an entry into the local `sync_outbox` table (`entity_type`, `entity_id`, `operation`, `payload`, `retry_count`, `status`).
4. UI immediately shows the saved record with a **"Pending sync"** badge.
5. When connectivity returns, the Sync Engine uploads queued items in order using idempotent upserts keyed by UUID.
6. On success, the local record is marked `synced` — **never deleted**.
7. On failure, exponential backoff retry is scheduled and the error is logged in `sync_logs`.

## Conflict Resolution
- Every mutable entity carries a `version` integer.
- If the server's `version` is greater than the client's `base_version`, the sync engine flags a **conflict** instead of silently overwriting financial records.
- Both versions are preserved until resolved, and the resolution is recorded in `audit_logs`.
