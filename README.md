# SUST SWE Society App (v3)

Official mobile application and REST API for the **Department of Software Engineering (SWE), Shahjalal University of Science and Technology (SUST), Sylhet**.

v3 runs exclusively on a **PostgreSQL 16 + Node.js/Express + TypeScript** backend (`/server`) orchestrated by `/docker-compose.yml`, paired with a **Flutter** client (`/lib`) using `Dio` and `flutter_secure_storage` (no Firebase, no offline preview/demo data).

---

## Architecture Overview

- **Backend (`/server`):** Node.js 20+ LTS (`"type": "module"`), strict TypeScript, Express 4, PostgreSQL 16 (`pg` parameterized queries, `node-pg-migrate` forward-only SQL migrations, least-privilege runtime `app_user`), `zod` strict validation, `argon2` (Argon2id) + `zxcvbn`, `jsonwebtoken` (15-min access + 5-min `X-Step-Up`), opaque SHA-256 rotating refresh tokens with family-reuse revocation, `nodemailer` SMTP OTP verification, `pino` / `pino-http` structured logging with `X-Request-Id`, `helmet`, `cors`, `compression`, `express-rate-limit`, `vitest` + `supertest`, and contract-first `server/openapi.yaml`.
- **Infrastructure (`/docker-compose.yml`):** Starts `db` (`postgres:16-alpine`), `mailhog` (`mailhog/mailhog:latest` on ports `1025`/`8025`), and `api` (`./server` on port `4000`).
- **Flutter Client (`/lib`):** Riverpod (`AsyncNotifier` / `FutureProvider`), `go_router` status/role redirects, `ApiClient` (`Dio` + single-flight 401 refresh lock + `X-Step-Up` header), `SecureTokenStore` (`flutter_secure_storage`), cursor pagination, pull-to-refresh, focus refetch, and 60-second foreground notification polling.

---

## Core Features

- **Unified Email-First Auth & Kind-Specific Onboarding**
  - Single `AuthScreen` calls `POST /api/v1/auth/identify` and transitions dynamically to Login, Signup, or 6-digit Email OTP verification (`VerifyOtpScreen`).
  - Authoritative institutional classification (`server/src/lib/identity.ts`, mirrored in `lib/core/utils/auth_validators.dart`):
    - **Student (`@student.sust.edu`):** `YYYY831RRR@student.sust.edu` (auto-derives `regNo` and `session`, active immediately upon OTP verification).
    - **Faculty (`@sust.edu`):** `name-dept@sust.edu` (`dept` in configurable `faculty_dept_codes`, e.g. `swe`, `iict`, `cse`; active immediately upon OTP verification).
    - **Alumni (non-SUST emails):** Enters `pending_approval` after OTP verification + onboarding until verified by a moderator/admin.
  - Password policy: 10–128 characters, common-password rejection, `zxcvbn` score >= 3, per-account 15-minute lockout after 8 failed logins, and `X-Step-Up` password confirmation for sensitive GS actions.
- **Moderated Feed & Notifications**
  - Filter by **All / Society / Students**, pinned announcements, Bangla & English typography (`Inter` + `Noto Sans Bengali`), reactions (**Like / Celebrate / Insightful**), 1-level nested comments, content reporting, and **My posts** status tracking (`pending`, `needs_edit`, `live`, `rejected`).
  - Notification bell with unread badge and 60s foreground polling (`NotificationsScreen`).
- **People Hub & Connection-Gated Links**
  - **Committee** (active term grouped by Leadership/Secretaries), **Members** (search + session filter + Connect/Pending/Connected), **Alumni** (search, session, domain, and mentoring filters), and **Faculty** (`GET /api/v1/directory/faculty`).
  - Social links (`LinkedIn`, `GitHub`, `Facebook`, `Instagram`, `Codeforces`, `Portfolio`) are connection-gated server-side (`GET /api/v1/directory/people/:personId`).
- **Events, Academic Calendar & Achievement Wall**
  - Upcoming/past society events with Google Calendar export and optional external registration links; committee+ CRUD.
  - Official read-only SWE academic calendar (`exam`, `holiday`, `deadline`, `society`) with committee+ CRUD.
  - Achievement Wall with DB-enforced single featured live achievement, category chips (`contest`, `research`, `job`, `hackathon`, `scholarship`), and paid-member+ submissions.
- **Anonymous Concerns (*Ovijog*)**
  - Strictly anonymous (`concerns` & `concern_replies` contain zero `user_id`, `person_id`, `email`, or IP columns; concerns routes redact body/user/IP from logs and never write to `audit_log`).
  - Returns a one-time `SWE-XXXX-XXXX` tracking code (only its salted SHA-256 hash + `trackingHint` are stored) with overdue flagging, GS-to-Advisor escalation, and handler replies.
- **Role-Gated Admin & Advisor Console**
  - Person-scoped roles (`admin`, `moderator`, `advisor` faculty-only), derived active committee membership, derived paid membership (`SWE-YYYY-NNNN` + `membership_payments` audit history), and single Primary Admin (`society_state.primary_admin_person_id` = active General Secretary).
  - Includes moderation queues, paid membership recording (৳1,000), Persons CRUD + dry-run CSV import (`/admin/persons`), Archived & Draft Committee term management + atomic transactional **GS Handover** (`/admin/committees`), and GS-only identity settings (`/admin/settings`).

---

## Project Structure

```text
society-app/
├── docker-compose.yml                # Postgres 16 + MailHog + API
├── server/
│   ├── openapi.yaml                  # Contract-first OpenAPI 3.0.3 spec
│   ├── .env.example                  # Environment template
│   ├── migrations/                   # Forward-only SQL migrations (001..009)
│   ├── seed/index.ts                 # Idempotent app_settings + committee_positions seed
│   ├── scripts/
│   │   ├── bootstrap-admin.ts        # CLI to bootstrap initial Primary Admin (GS)
│   │   ├── backup.sh                 # pg_dump custom compressed backup (14-day retention)
│   │   ├── restore.sh                # pg_restore helper
│   │   └── init-roles.sql            # Non-superuser app_user provisioning
│   ├── src/                          # Strict TypeScript Express API
│   └── tests/                        # Vitest + Supertest integration suites
├── lib/
│   ├── main.dart / app.dart          # API_BASE_URL wiring & app lifecycle observer
│   ├── core/                         # Models, ApiClient, TokenStore, ApiRepository, Providers, Router, Theme
│   └── features/                     # Auth, Feed, People, Events, Wall, Complaints, Notifications, Profile, Admin
└── test/                             # Flutter widget & workflow tests (mocked ApiClient under test/)
```

---

## Environment Variables (`server/.env`)

Copy `server/.env.example` to `server/.env` and configure:

| Variable | Description |
| :--- | :--- |
| `PORT` | HTTP port (default `4000`) |
| `NODE_ENV` | `development`, `test`, or `production` |
| `DATABASE_URL` | Runtime PostgreSQL URI (`app_user`, DML privileges only) |
| `MIGRATION_DATABASE_URL` | Owner PostgreSQL URI used by `migrate`, `seed`, and `bootstrap:admin` |
| `JWT_ACCESS_SECRET` | HS256 secret for 15-min access tokens (>= 32 chars) |
| `JWT_STEPUP_SECRET` | HS256 secret for 5-min `X-Step-Up` tokens (>= 32 chars) |
| `OTP_PEPPER` | Server pepper for SHA-256 OTP hashing (>= 32 chars) |
| `CONCERN_PEPPER` | Server pepper for SHA-256 concern tracking code hashing (>= 32 chars) |
| `ACCESS_TOKEN_TTL_MIN` | Access token TTL in minutes (default `15`) |
| `REFRESH_TOKEN_TTL_DAYS` | Rotating refresh token TTL in days (default `30`) |
| `STEPUP_TOKEN_TTL_SEC` | Step-up token TTL in seconds (default `300`) |
| `CORS_ORIGINS` | Comma-separated allowed browser origins |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM` | SMTP settings (defaults to MailHog `localhost:1025` in dev) |

---

## Quick Start

### 1. Start Infrastructure & API with Docker Compose

```bash
docker compose up -d --build
```

- PostgreSQL 16 runs on `localhost:5432`
- MailHog UI runs on `http://localhost:8025` (captures OTP emails in local dev)
- API runs on `http://localhost:4000` (`/api/v1/healthz`, `/api/v1/readyz`)

### 2. Local Backend Commands (inside `server/`)

```bash
cd server
cp .env.example .env
npm install
npm run migrate                                                  # Apply SQL migrations (001..009)
npm run seed                                                     # Seed app_settings & committee_positions (idempotent)
npm run bootstrap:admin -- --email 2021831001@student.sust.edu --name "General Secretary"
npm run dev                                                      # Start dev server on http://localhost:4000
```

### 3. Run Backend Integration Tests

Ensure PostgreSQL 16 is running and `MIGRATION_DATABASE_URL` / `DATABASE_URL` are configured:

```bash
cd server
npm test
```

### 4. Database Backup & Restore

```bash
cd server
./scripts/backup.sh                   # Creates compressed custom dump in server/backups/ (14-day retention)
./scripts/restore.sh backups/<file>.dump
```

### 5. Run the Flutter Client

```bash
flutter pub get

# Desktop / iOS simulator / Linux / macOS
flutter run --dart-define=API_BASE_URL=http://localhost:4000

# Android emulator
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:4000
```

### 6. Flutter Static Analysis, Tests & Build

```bash
flutter analyze
flutter test
flutter build apk --release --dart-define=API_BASE_URL=https://api.your-domain.edu
```
