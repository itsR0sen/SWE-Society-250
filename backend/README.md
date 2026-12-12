# SUST SWE Society Backend (Node.js + Express + PostgreSQL)

Production REST API and normalized PostgreSQL database for the **Department of Software Engineering (SWE), SUST** mobile application.

---

## 1. Quick Start

```bash
cd backend
cp .env.example .env            # Fill in DATABASE_URL, JWT secrets, and SMTP credentials
npm install
createdb sust_swe_society       # Or point DATABASE_URL to your hosted Postgres instance
npm run db:migrate              # Apply normalized schema & indexes
npm run dev                     # Start API server on http://localhost:4000
```

Run the full end-to-end PostgreSQL integration test suite:
```bash
npm run test:all
```

Run the Flutter app against this backend:
```bash
flutter run --dart-define=API_BASE_URL=http://localhost:4000
# Android emulator: --dart-define=API_BASE_URL=http://10.0.2.2:4000
```

---

## 2. Normalized Database Structure (`sql/schema.sql`)

| Table | Purpose | Key Relationships & Constraints | Key Indexes |
| :--- | :--- | :--- | :--- |
| `users` | Students, alumni, faculty, committee, moderators, GS, advisor | `uid` PK, `email` UNIQUE, `member_id` UNIQUE, `CHECK (type, role)` | `LOWER(email)`, `(type, approved)`, `role`, `session` |
| `email_verification_tokens` | One-time email verification tokens (SHA-256 hashed) | `user_id` FK → `users(uid)` CASCADE, `token_hash` UNIQUE | `user_id`, `expires_at` |
| `password_reset_tokens` | One-time password reset tokens (SHA-256 hashed) | `user_id` FK → `users(uid)` CASCADE, `token_hash` UNIQUE | `user_id`, `expires_at` |
| `refresh_tokens` | Rotating session refresh tokens (SHA-256 hashed) | `user_id` FK → `users(uid)` CASCADE, `token_hash` UNIQUE | `user_id`, partial active index (`revoked_at IS NULL`) |
| `posts` | Moderated society & student feed posts | `author_id` FK → `users(uid)` CASCADE, `CHECK (status)` | `(status, pinned DESC, created_at DESC)`, `(author_id, created_at DESC)` |
| `post_reactions` | Normalized per-user reactions (`like`, `celebrate`, `insightful`) | Composite PK `(post_id, user_id)`, FKs → `posts`, `users` CASCADE | `(post_id, type)` |
| `comments` | 1-level nested post comments | `post_id` FK → `posts` CASCADE, `author_id` FK → `users` CASCADE, `parent_id` FK → `comments` CASCADE | `(post_id, created_at ASC)`, `parent_id` |
| `connections` | Peer/alumni connections | `pair_id` PK, `from_uid`/`to_uid` FKs → `users` CASCADE, `CHECK (from_uid <> to_uid)` | `(from_uid, status)`, `(to_uid, status)` |
| `committee_members` | Executive committee directory | Optional `user_id` FK → `users` SET NULL | `sort_order ASC` |
| `events` | Department & society events | `created_by` FK → `users` SET NULL | `start_at ASC` |
| `calendar_entries` | Official academic calendar | `created_by` FK → `users` SET NULL | `entry_date ASC` |
| `achievements` | Moderated Achievement Wall | `submitted_by` FK → `users` CASCADE, `CHECK (category, status)` | `(status, achieved_date DESC)` |
| `complaints` | Anonymous Concerns (*Ovijog*) — **zero identity columns** | `tracking_code` PK (`SWE-XXXX-XXXX`), `CHECK (route, status)` | `(route, created_at DESC)`, `status` |
| `reports` | Content moderation reports | `reported_by` FK → `users` SET NULL | `created_at DESC` |

---

## 3. API Endpoints Reference

All protected endpoints require `Authorization: Bearer <accessToken>`.

### Health & Monitoring
| Method | Endpoint | Access | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/health` | Public | DB ping, latency (ms), uptime, connection pool & memory stats |
| `GET` | `/api/admin/metrics` | `gs`, `advisor` | Counts of users, paid members, posts, events, open concerns, active sessions |

### Authentication (`/api/auth`)
| Method | Endpoint | Access | Description |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/auth/register` | Public (rate-limited) | Register user, hash password (bcrypt 12), send verification email, issue tokens |
| `GET/POST` | `/api/auth/verify-email` | Public | Verify email token and mark `email_verified = true` |
| `POST` | `/api/auth/resend-verification` | Authenticated | Re-send verification email |
| `POST` | `/api/auth/login` | Public (rate-limited) | Authenticate with email + password, issue access + refresh tokens |
| `POST` | `/api/auth/refresh` | Public | Rotate refresh token and issue new access token |
| `POST` | `/api/auth/logout` | Public | Revoke refresh token |
| `POST` | `/api/auth/forgot-password` | Public (rate-limited) | Send password reset code (neutral 200 response) |
| `POST` | `/api/auth/reset-password` | Public (rate-limited) | Confirm reset code, update password hash, revoke all active sessions |
| `POST` | `/api/auth/change-password` | Authenticated | Re-authenticate with current password, update password, rotate tokens |

### Users & Admin RBAC (`/api/users`, `/api/admin`)
| Method | Endpoint | Access | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/users/me` | Authenticated | Current user profile & session flags |
| `PUT` | `/api/users/me/onboarding` | Verified email | Complete onboarding (`@student.sust.edu` auto-approved) |
| `PATCH` | `/api/users/me` | Verified email | Update non-privileged profile fields |
| `GET` | `/api/users` | Approved | List approved members, alumni, and faculty |
| `GET` | `/api/users/:uid` | Approved | Get user profile by UID |
| `GET` | `/api/admin/users` | `moderator`, `gs`, `advisor` | List all users (including pending alumni/faculty) |
| `PATCH` | `/api/admin/users/:uid/approve` | `moderator`, `gs`, `advisor` | Approve or revoke account approval |
| `PATCH` | `/api/admin/users/:uid/membership` | `moderator`, `gs`, `advisor` | Toggle paid membership and assign sequential `SWE-YYYY-XXXX` Member ID |
| `PATCH` | `/api/admin/users/:uid/role` | `gs`, `advisor` | Assign user role (`user`, `committee`, `moderator`, `gs`, `advisor`) |

### Feed, Reactions & Comments (`/api/posts`)
| Method | Endpoint | Access | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/posts` | Approved | Live posts (pinned first) with aggregated reaction/comment counts |
| `GET` | `/api/posts/mine` | Approved | Current user's posts across all statuses |
| `GET` | `/api/posts/pending` | `moderator`, `gs`, `advisor` | Moderation queue |
| `GET` | `/api/posts/:id` | Approved / Owner / Mod | Single post detail |
| `POST` | `/api/posts` | Paid member / `committee`+ | Create post (`asSociety` by `committee`+ publishes live; others start `pending`) |
| `PATCH` | `/api/posts/:id` | Owner (`pending`/`needs_edit`) or Mod+ | Resubmit edited post, or approve/reject/pin |
| `DELETE` | `/api/posts/:id` | Owner or Mod+ | Delete post (cascades reactions & comments) |
| `PUT` | `/api/posts/:id/reactions` | Approved | Toggle `like` / `celebrate` / `insightful` |
| `GET/POST` | `/api/posts/:id/comments` | Approved | List or create comments/replies |
| `DELETE` | `/api/posts/:id/comments/:commentId` | Owner or Mod+ | Delete comment (cascades child replies) |

### Connections, Committee, Events, Calendar, Wall, Concerns & Reports
- **Connections**: `GET /api/connections`, `POST /api/connections`, `PATCH /api/connections/:pairId/accept`, `DELETE /api/connections/:pairId`
- **Committee**: `GET /api/committee`, `POST/PUT/DELETE /api/committee/:id` (`committee`+)
- **Events**: `GET /api/events`, `POST/PUT/DELETE /api/events/:id` (`committee`+)
- **Calendar**: `GET /api/calendar`, `POST/PUT/DELETE /api/calendar/:id` (`committee`+)
- **Achievements**: `GET /api/achievements`, `GET /api/achievements/pending`, `POST /api/achievements`, `PATCH/DELETE /api/achievements/:id` (`moderator`+)
- **Anonymous Concerns (*Ovijog*)**: `POST /api/complaints` (no identity stored or logged), `GET /api/complaints/track/:code`, `GET /api/complaints` (`gs` = society only; `advisor` = all), `PATCH /api/complaints/:code`
- **Reports**: `POST /api/reports`, `GET /api/reports` (`moderator`+), `DELETE /api/reports/:id` (`moderator`+)

---

## 4. Logging, Monitoring & Backup Strategy

- **Structured JSON Logging**: Every request receives an `X-Request-Id` header and emits a structured JSON log (`ts`, `level`, `requestId`, `method`, `path`, `status`, `durationMs`, `userId`). User IDs are explicitly redacted on `POST /api/complaints`.
- **Database Backups**:
  - Run `npm run db:backup` (executes [scripts/backup.sh](file:///Users/nihaluddin/Desktop/swe250/SWE-Society-250/backend/scripts/backup.sh)) to produce a compressed `pg_dump --format=custom --compress=9` archive in `backend/backups/` and automatically prune dumps older than 14 days.
  - Schedule daily in production via cron (`0 2 * * * /path/to/backend/scripts/backup.sh`) and sync `backend/backups/` off-host (e.g., S3/Backblaze/GCS) for disaster recovery.
  - Restore anytime with `./scripts/restore.sh backups/<filename>.dump`.
