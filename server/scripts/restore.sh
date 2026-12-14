#!/usr/bin/env bash
set -euo pipefail

# Restore a PostgreSQL custom-format backup produced by scripts/backup.sh.
# Usage: ./scripts/restore.sh backups/sust_swe_society_20261214T160000Z.dump

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <path-to-backup.dump>" >&2
  exit 1
fi

DUMP_FILE="$1"
if [[ ! -f "$DUMP_FILE" ]]; then
  echo "[restore] ERROR: Dump file not found: $DUMP_FILE" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ -f "$SERVER_DIR/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$SERVER_DIR/.env"
  set +a
fi

DB_URL="${MIGRATION_DATABASE_URL:-${DATABASE_URL:-postgresql://postgres:postgres@localhost:5432/sust_swe_society}}"
PG_RESTORE_BIN="${PG_RESTORE_BIN:-$(command -v pg_restore || echo /usr/lib/postgresql/16/bin/pg_restore)}"

if [[ ! -x "$PG_RESTORE_BIN" ]]; then
  echo "[restore] ERROR: pg_restore binary not found at $PG_RESTORE_BIN" >&2
  exit 1
fi

echo "[restore] Restoring $DUMP_FILE into target database..."
"$PG_RESTORE_BIN" --clean --if-exists --no-owner --no-acl -d "$DB_URL" "$DUMP_FILE"
echo "[restore] Restore complete."
