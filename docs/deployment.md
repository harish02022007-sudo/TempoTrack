# TempoTrack — Complete Deployment, APK & Backup Guide (₹0 Budget)

## 1. Push Source Code to Private GitHub Free Repo
1. Create a **Private** repository named `TempoTrack` on https://github.com (Free plan).
2. Confirm `.env.local` and `*.jks` / `key.properties` are ignored by `.gitignore`.
3. Run in PowerShell from `d:\VsCode\Projects\Tempo Track`:
   ```powershell
   git init
   git add .
   git commit -m "TempoTrack v1.0 - Complete 4-role platform"
   git branch -M main
   git remote add origin https://github.com/<YOUR_USERNAME>/TempoTrack.git
   git push -u origin main
   ```

## 2. Deploy Web Dashboard on Cloudflare Pages Free (`*.pages.dev`)
1. Sign in to https://dash.cloudflare.com (Free plan).
2. Go to **Workers & Pages → Create → Pages → Connect to Git**.
3. Select your private `TempoTrack` repository and configure:
   - **Root directory:** `web_dashboard`
   - **Build command:** `npm run build`
   - **Build output directory:** `dist`
4. Under **Environment Variables**, add:
   - `VITE_SUPABASE_URL` (base project URL only — no `/rest/v1/`)
   - `VITE_SUPABASE_ANON_KEY` (public key only — NEVER `service_role`)
5. Click **Save and Deploy**. Your live HTTPS dashboard is now available at `https://<name>.pages.dev`.
6. In **Supabase Dashboard → Authentication → URL Configuration**, add your `https://<name>.pages.dev` URL to **Site URL / Redirect URLs**.

## 3. Build & Install Signed Android APK (No Google Play Fee)
1. **Generate a private upload keystore** (keep it outside Git and backed up safely!):
   ```powershell
   keytool -genkey -v -keystore C:\Users\Harish\tempotrack-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias tempotrack
   ```
2. **Build the release APK** from `mobile_app/`:
   ```powershell
   cd "d:\VsCode\Projects\Tempo Track\mobile_app"
   flutter test
   flutter build apk --release
   ```
   *(Output APK: `mobile_app\build\app\outputs\flutter-apk\app-release.apk`)*
3. Copy `app-release.apk` to the owner's / driver's Android phone via USB or Drive and tap to install (*Allow from this source*).

## 4. Manual Backup & Restore Procedure
> **Important:** Supabase Free does NOT include automatic daily backups.

### Weekly Backup (2 minutes)
1. Sign in to the Web Dashboard → **Reports**.
2. Click **Backup JSON** to download `tempotrack-backup-YYYY-MM-DD.json` containing `companies`, `trips`, `payments`, `fuelRecords`, and `expenses`.
3. Download CSV copies of **Trips** and **Audit Logs** if desired.
4. Store backups in Google Drive Free or an external USB drive.

### Restore
1. In a fresh Supabase project, run migrations `00001` through `00006` in order.
2. Import records from your saved JSON backup (or SQL dump via `pg_dump` / Supabase Studio) in dependency order: `businesses` → `vehicles` → `companies` → `trips` → `trip_items` → `payments` → `fuel_records` → `expenses`.

## 5. Free-Tier Quota Monitoring & Maintenance
- **Supabase Free:** ~500 MB DB, ~1 GB receipt Storage, pauses after 7 days of inactivity (one-click unpause in dashboard).
- **Cloudflare Pages Free:** Unlimited bandwidth for static dashboard assets, 500 builds/month.
- **Updates:** Push to GitHub `main` → Cloudflare Pages redeploys automatically in ~1 minute.
