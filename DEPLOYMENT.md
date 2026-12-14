# Deployment Guide — SUST SWE Society App (v3)

This guide covers deploying the **SUST SWE Society App v3** (**Node.js 20 + Express + TypeScript** API, **PostgreSQL 16** database, and **Flutter** mobile client) to a production Linux server / VPS.

---

## 1. Production Architecture

```text
Flutter Mobile App (Android / iOS)
        │  HTTPS (JSON over /api/v1)
        ▼
Reverse Proxy (Nginx / Caddy with TLS)
        │  HTTP (127.0.0.1:4000, X-Forwarded-For / X-Forwarded-Proto)
        ▼
Express API (server/dist/src/index.js) ──► External SMTP (OTP & notifications)
        │  DML only (app_user)
        ▼
PostgreSQL 16 (sust_swe_society)
```

Key production design rules:
- **Least-privilege DB separation:** `DATABASE_URL` connects as `app_user` (DML only: `SELECT`, `INSERT`, `UPDATE`, `DELETE`), while `MIGRATION_DATABASE_URL` connects as the database owner (`postgres` or a dedicated migration role) for migrations, seeding, and bootstrapping.
- **No Firebase, no MailHog in production:** Email OTP verification and password resets use a real SMTP provider configured via `SMTP_*` environment variables.
- **No client-side secrets:** The Flutter app is compiled with `--dart-define=API_BASE_URL=https://api.your-domain.edu`.

---

## 2. Prerequisites

- **Server / VPS:** Ubuntu 22.04/24.04 (or any Linux host) with Docker Engine + Docker Compose v2 **or** Node.js `>=20.0.0` + PostgreSQL 16.
- **Domain & DNS:** An `A` / `AAAA` record pointing your API subdomain (e.g. `api.swe-society.example.edu`) to the server IP.
- **SMTP Provider:** University SMTP relay, Postmark, Brevo, Resend, Amazon SES, or an authenticated SMTP account to deliver 6-digit OTP verification and password-reset emails.
- **Local Workstation (for building mobile binaries):** Flutter SDK (Dart `^3.12.2`), Android SDK / Xcode (for iOS).

---

## 3. Production Environment Variables

Never commit `.env` files to Git. On the server, create `server/.env` (from [server/.env.example](server/.env.example)) or pass these to Docker Compose.

Generate four independent 64-character hex secrets on the server:

```bash
openssl rand -hex 32   # run 4 times for JWT_ACCESS_SECRET, JWT_STEPUP_SECRET, OTP_PEPPER, CONCERN_PEPPER
```

| Variable | Required Value / Notes |
| :--- | :--- |
| `PORT` | `4000` (internal port behind reverse proxy) |
| `NODE_ENV` | `production` |
| `DATABASE_URL` | `postgresql://app_user:<STRONG_APP_USER_PASSWORD>@db:5432/sust_swe_society` (use `localhost` instead of `db` if bare-metal) |
| `MIGRATION_DATABASE_URL` | `postgresql://postgres:<STRONG_POSTGRES_PASSWORD>@db:5432/sust_swe_society` |
| `JWT_ACCESS_SECRET` | `>= 32` chars random secret (HS256 15-min access JWTs) |
| `JWT_STEPUP_SECRET` | `>= 32` chars random secret (HS256 5-min `X-Step-Up` tokens) |
| `OTP_PEPPER` | `>= 32` chars random secret for SHA-256 OTP hashing |
| `CONCERN_PEPPER` | `>= 32` chars random secret for SHA-256 *Ovijog* tracking code hashing |
| `ACCESS_TOKEN_TTL_MIN` | `15` |
| `REFRESH_TOKEN_TTL_DAYS` | `30` |
| `STEPUP_TOKEN_TTL_SEC` | `300` |
| `CORS_ORIGINS` | Comma-separated allowed browser origins (if any web clients call the API; mobile apps do not send browser `Origin` headers) |
| `SMTP_HOST` | Production SMTP hostname (e.g. `smtp.postmarkapp.com`) |
| `SMTP_PORT` | `587` (STARTTLS) or `465` (SSL/TLS) |
| `SMTP_SECURE` | `true` for port `465`, `false` for port `587` |
| `SMTP_USER` | SMTP username / API key |
| `SMTP_PASS` | SMTP password / secret |
| `SMTP_FROM` | `"SUST SWE Society <noreply@your-domain.edu>"` |

> **Important:** In [server/scripts/init-roles.sql](server/scripts/init-roles.sql), `app_user` is initialized with a default dev password if it does not yet exist. In production, immediately set a strong password for `app_user`:
> ```sql
> ALTER ROLE app_user WITH PASSWORD '<STRONG_APP_USER_PASSWORD>';
> ```

---

## 4. Option A: Docker Deployment (Recommended)

The repository includes [docker-compose.yml](docker-compose.yml) (configured for local dev with MailHog) and [server/Dockerfile](server/Dockerfile). For production, keep PostgreSQL and the API container on a private/localhost port and use your external SMTP credentials.

### Step 1: Clone & Prepare Production Compose Override

```bash
git clone <your-repo-url> society-app
cd society-app
cp server/.env.example server/.env
# Edit server/.env with production values (NODE_ENV=production, strong passwords/secrets, real SMTP_*)
```

Create a `docker-compose.prod.yml` override (do not commit secrets) so the API binds only to `127.0.0.1:4000`, skips MailHog, and reads `server/.env`:

```yaml
services:
  db:
    ports:
      - "127.0.0.1:5432:5432"

  mailhog:
    profiles: ["dev"]

  api:
    env_file:
      - ./server/.env
    ports:
      - "127.0.0.1:4000:4000"
    environment:
      NODE_ENV: production
```

### Step 2: Start Database & API

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
```

If this is a brand-new database, rotate the `app_user` password inside PostgreSQL to match `DATABASE_URL` in `server/.env`:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml exec db \
  psql -U postgres -d sust_swe_society -c "ALTER ROLE app_user WITH PASSWORD '<STRONG_APP_USER_PASSWORD>';"
docker compose -f docker-compose.yml -f docker-compose.prod.yml restart api
```

### Step 3: Run Migrations, Initial Seed & Bootstrap Primary Admin (GS)

Run migrations (also executed on container start by `docker-compose.yml`), then seed `app_settings` + `committee_positions`, and bootstrap the initial General Secretary:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml exec api \
  node dist/src/db/migrate.js

docker compose -f docker-compose.yml -f docker-compose.prod.yml exec api \
  node dist/seed/index.js

docker compose -f docker-compose.yml -f docker-compose.prod.yml exec api \
  node dist/scripts/bootstrap-admin.js \
    --email 2021831001@student.sust.edu \
    --name "General Secretary Name"
```

---

## 5. Option B: Bare-Metal / Managed PostgreSQL Deployment

If deploying directly on a Linux host without Docker:

1. **Provision PostgreSQL 16** and create the database + `app_user` role:
   ```bash
   createdb sust_swe_society
   psql -d sust_swe_society -f server/scripts/init-roles.sql
   psql -d sust_swe_society -c "ALTER ROLE app_user WITH PASSWORD '<STRONG_APP_USER_PASSWORD>';"
   ```
2. **Install dependencies, build TypeScript, migrate, seed, and bootstrap GS:**
   ```bash
   cd server
   cp .env.example .env
   # Edit .env for production
   npm ci
   npm run build
   npm run migrate
   npm run seed
   npm run bootstrap:admin -- --email 2021831001@student.sust.edu --name "General Secretary Name"
   ```
3. **Run under `systemd`** (create `/etc/systemd/system/sust-swe-api.service`):
   ```ini
   [Unit]
   Description=SUST SWE Society API
   After=network.target postgresql.service

   [Service]
   Type=simple
   User=www-data
   WorkingDirectory=/opt/society-app/server
   EnvironmentFile=/opt/society-app/server/.env
   ExecStart=/usr/bin/node /opt/society-app/server/dist/src/index.js
   Restart=on-failure
   RestartSec=5

   [Install]
   WantedBy=multi-user.target
   ```
   Enable and start:
   ```bash
   sudo systemctl daemon-reload
   sudo systemctl enable --now sust-swe-api
   ```

---

## 6. Reverse Proxy & TLS (HTTPS)

The Express app enables `app.set('trust proxy', 1)` (needed for accurate client IP rate limiting) and `helmet` security headers. Place **Caddy** or **Nginx** in front of `127.0.0.1:4000` to terminate TLS.

### Caddy (automatic Let's Encrypt HTTPS)

```caddyfile
api.your-domain.edu {
    reverse_proxy 127.0.0.1:4000
}
```

### Nginx + Certbot

```nginx
server {
    listen 80;
    server_name api.your-domain.edu;

    location / {
        proxy_pass http://127.0.0.1:4000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

Then issue a TLS certificate:

```bash
sudo certbot --nginx -d api.your-domain.edu
```

---

## 7. Health Checks & Smoke Verification

Verify the live API over HTTPS:

```bash
curl -fsS https://api.your-domain.edu/api/v1/healthz
curl -fsS https://api.your-domain.edu/api/v1/readyz
curl -fsS https://api.your-domain.edu/api/v1/settings/public
```

Expected responses:
- `/api/v1/healthz`: `200 OK` with `{"status":"ok", ...}`
- `/api/v1/readyz`: `200 OK` with `{"status":"ready","database":"ok", ...}`
- `/api/v1/settings/public`: `200 OK` returning active identity configuration (`studentEmailDomain`, `studentDeptCode`, `facultyDeptCodes`, etc.)

---

## 8. Database Backups & Disaster Recovery

The repository includes [server/scripts/backup.sh](server/scripts/backup.sh) (compressed `pg_dump --format=custom --compress=9 --no-owner --no-acl` with 14-day local retention) and [server/scripts/restore.sh](server/scripts/restore.sh).

### Automated Nightly Backups (Cron)

Add a daily 02:00 UTC cron job on the host (`crontab -e`):

```cron
0 2 * * * /opt/society-app/server/scripts/backup.sh >> /var/log/sust-swe-backup.log 2>&1
```

> Sync `server/backups/` to off-host object storage (e.g., S3, Backblaze B2, or GCS) after each run so backups survive host disk failure.

### Restore from a Backup

```bash
cd server
./scripts/restore.sh backups/sust_swe_society_YYYYMMDDTHHMMSSZ.dump
```

---

## 9. Building & Distributing the Flutter Mobile App

### Android Signing (One-Time Setup)

[android/app/build.gradle.kts](android/app/build.gradle.kts) currently uses debug signing for `release` builds. Before publishing a production APK or Play Store AAB, generate a release keystore and configure `signingConfigs` in `android/app/build.gradle.kts`.

### Build Release Binaries

Pass the production HTTPS API base URL (without a trailing `/api/v1` — the app reads `API_BASE_URL` at compile time):

```bash
flutter pub get
flutter analyze
flutter test

# Android APK (direct distribution)
flutter build apk --release --dart-define=API_BASE_URL=https://api.your-domain.edu

# Android App Bundle (Google Play)
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.your-domain.edu

# iOS IPA (macOS with Xcode configured)
flutter build ipa --release --dart-define=API_BASE_URL=https://api.your-domain.edu
```

- APK output: `build/app/outputs/flutter-apk/app-release.apk`
- AAB output: `build/app/outputs/bundle/release/app-release.aab`

---

## 10. Post-Deployment Checklist

1. **Sign up as the bootstrapped GS:** Open the Flutter app, enter the exact `--email` passed to `bootstrap-admin`, complete signup + Email OTP verification, and confirm the **Admin Console** appears in Profile.
2. **Configure Identity Settings (optional):** In **Admin Console → Identity settings**, verify `facultyDeptCodes` (e.g. `iict`, `swe`, `cse`), `studentDeptCode` (`831`), `membershipFeeBdt` (`1000`), and `concernOverdueDays` (`7`).
3. **Populate Initial Records:** Add faculty members (and assign `advisor` where applicable), import/add students, record any past archived committees, and create/activate the current executive committee term.
4. **Verify Anonymity & Security:** Confirm HTTPS is enforced, `server/.env` is excluded from backups/Git, and test submitting/tracking an anonymous concern (*Ovijog*) end to end.
