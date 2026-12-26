# TempoTrack — Custom FastAPI JWT Authentication Backend

Independent JWT authentication backend using **FastAPI + SQLAlchemy 2.x + existing Supabase PostgreSQL**.

## Quick Setup (Windows PowerShell)

```powershell
cd "d:\VsCode\Projects\Tempo Track\backend"
py -3 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env
```

Edit `backend/.env` locally (never commit it!) and set:
- `DATABASE_URL` (your Supabase PostgreSQL connection string)
- `JWT_SECRET_KEY`, `OTP_PEPPER`, `CSRF_SECRET` (generate with `python -c "import secrets; print(secrets.token_urlsafe(48))"`)
- `SMTP_*` (use Mailpit/Mailhog locally, or Gmail App Password / Brevo / Resend)

## Run SQL Migrations in Supabase SQL Editor (Existing Data Preserved!)
1. `supabase/migrations/00014_custom_auth_tables.sql`
2. `supabase/migrations/00015_seed_app_users_and_rls_compat.sql`
   - Preserves **exact UUIDs** for your existing 2 drivers + 1 Main Admin and **all** trips, payments, customers, fuel, and expenses.
   - On first JWT login, existing users tap **Forgot Password → 6-digit email OTP → Set Password**.

## Run Tests & Start Server
```powershell
pytest
uvicorn app.main:app --reload --port 8000
```

Open interactive API docs: `http://localhost:8000/docs`
Health check: `http://localhost:8000/api/v1/health`

## Implemented Auth Endpoints (`/api/v1/auth`)
- `POST /register` — public driver signup + 6-digit HMAC-SHA256 OTP
- `POST /verify-otp` — verifies email (`verify_email`) or reset OTP
- `POST /resend-otp` — 60s cooldown, invalidates previous OTPs
- `POST /login` — Argon2id check, lockout, returns 15m JWT + rotated refresh token (HttpOnly cookie on web / JSON on mobile)
- `POST /refresh` — rotates refresh token + reuse detection (revokes entire session family)
- `POST /logout` — revokes refresh token & clears cookies
- `POST /forgot-password` / `POST /reset-password` — one-time OTP password setup & reset (increments `token_version` for instant invalidation)
- `GET /me` — live DB `is_active` + `token_version` check
- `GET /sessions` / `DELETE /sessions/{id}` — manage active device sessions
