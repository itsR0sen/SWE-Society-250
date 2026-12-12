#!/usr/bin/env bash
set -euo pipefail

# Automated PostgreSQL backup script with compressed custom-format dump and retention pruning.
# Usage: ./scripts/backup.sh
# Optional env vars: DATABASE_URL, BACKUP_DIR, RETENTION_DAYS

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ -f "$BACKEND_DIR/.env" ]]; then
  set -a
  source "$BACKEND_DIR/.env"
  set +a
fi

DATABASE_URL="${DATABASE_URL:-postgresql://postgres:postgres@localhost:5432/sust_swe_society}"
BACKUP_DIR="${BACKUP_DIR:-$BACKEND_DIR/backups}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"

mkdir -p "$BACKUP_DIR"
TIMESTAMP="$(date -u +"%Y%m%dT%H%M%SZ")"
OUT_FILE="$BACKUP_DIR/sust_swe_society_${TIMESTAMP}.dump"

echo "[backup] Dumping database to $OUT_FILE ..."
pg_dump --format=custom --compress=9 --no-owner --no-acl "$DATABASE_URL" -f "$OUT_FILE"

if [[ ! -s "$OUT_FILE" ]]; then
  echo "[backup] ERROR: Backup file is empty!" >&2
  exit 1
fi

SIZE="$(du -h "$OUT_FILE" | cut -f1)"
echo "[backup] Backup complete: $OUT_FILE ($SIZE)"

# Prune backups older than RETENTION_DAYS
find "$BACKUP_DIR" -type f -name "sust_swe_society_*.dump" -mtime "+$RETENTION_DAYS" -delete
echo "[backup] Retention pruning complete (kept last ${RETENTION_DAYS} days)."
