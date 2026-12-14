#!/usr/bin/env bash
set -euo pipefail

# Automated PostgreSQL backup script with compressed custom-format dump and 14-day retention pruning.
# Usage: ./scripts/backup.sh
# Optional env vars: MIGRATION_DATABASE_URL, DATABASE_URL, BACKUP_DIR, RETENTION_DAYS, PG_DUMP_BIN

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ -f "$SERVER_DIR/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$SERVER_DIR/.env"
  set +a
fi

DB_URL="${MIGRATION_DATABASE_URL:-${DATABASE_URL:-postgresql://postgres:postgres@localhost:5432/sust_swe_society}}"
BACKUP_DIR="${BACKUP_DIR:-$SERVER_DIR/backups}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
PG_DUMP_BIN="${PG_DUMP_BIN:-$(command -v pg_dump || echo /usr/lib/postgresql/16/bin/pg_dump)}"

if [[ ! -x "$PG_DUMP_BIN" ]]; then
  echo "[backup] ERROR: pg_dump binary not found at $PG_DUMP_BIN" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
TIMESTAMP="$(date -u +"%Y%m%dT%H%M%SZ")"
OUT_FILE="$BACKUP_DIR/sust_swe_society_${TIMESTAMP}.dump"

echo "[backup] Dumping database to $OUT_FILE ..."
"$PG_DUMP_BIN" --format=custom --compress=9 --no-owner --no-acl "$DB_URL" -f "$OUT_FILE"

if [[ ! -s "$OUT_FILE" ]]; then
  echo "[backup] ERROR: Backup file is empty!" >&2
  exit 1
fi

SIZE="$(du -h "$OUT_FILE" | cut -f1)"
echo "[backup] Backup complete: $OUT_FILE ($SIZE)"

find "$BACKUP_DIR" -type f -name "sust_swe_society_*.dump" -mtime "+$RETENTION_DAYS" -delete
echo "[backup] Retention pruning complete (kept last ${RETENTION_DAYS} days)."
