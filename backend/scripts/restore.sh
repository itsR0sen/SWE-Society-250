#!/usr/bin/env bash
set -euo pipefail

# Restore a PostgreSQL custom-format backup produced by scripts/backup.sh.
# Usage: ./scripts/restore.sh backups/sust_swe_society_20261212T160000Z.dump

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <path-to-backup.dump>" >&2
  exit 1
fi

DUMP_FILE="$1"
if [[ ! -f "$DUMP_FILE" ]]; then
  echo "ERROR: Dump file not found: $DUMP_FILE" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ -f "$BACKEND_DIR/.env" ]]; then
  set -a
  source "$BACKEND_DIR/.env"
  set +a
fi

DATABASE_URL="${DATABASE_URL:-postgresql://postgres:postgres@localhost:5432/sust_swe_society}"

echo "[restore] Restoring $DUMP_FILE into target database..."
pg_restore --clean --if-exists --no-owner --no-acl -d "$DATABASE_URL" "$DUMP_FILE"
echo "[restore] Restore complete."
