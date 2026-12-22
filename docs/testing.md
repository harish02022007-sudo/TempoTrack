# TempoTrack — Testing Plan

## Phase 1 Verification
- Web dashboard builds cleanly (`npm run build`) with zero TypeScript errors.
- Web dashboard renders all pages, sidebar collapse, responsive mobile drawer, charts, Tamil/English language toggle, and light/dark theme toggle.
- Mobile app folder structure, theme, localization, navigation shell, and screens are scaffolded cleanly.

## Phase 2–5 Planned Tests
- Database constraint tests (duplicate trips, overpayment prevention, negative values).
- RLS isolation tests (cross-business access blocked).
- Offline sync tests (create offline -> restart app -> reconnect -> verify single record uploaded).
- Financial reconciliation test (December ₹2,000 trip split ₹1,000 Dec / ₹1,000 Jan).
