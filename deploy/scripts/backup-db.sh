#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$PROJECT_DIR/.env.production}"
BACKUP_DIR="${BACKUP_DIR:-$PROJECT_DIR/deploy/backups}"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"

if [[ ! "$RETENTION_DAYS" =~ ^[1-9][0-9]*$ ]]; then
  echo "BACKUP_RETENTION_DAYS must be a positive integer." >&2
  exit 1
fi

mkdir -p -- "$BACKUP_DIR"
chmod 700 -- "$BACKUP_DIR"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
target="$BACKUP_DIR/campus_events_${stamp}.sql.gz"
partial="${target}.partial"

cleanup() {
  rm -f -- "$partial"
}
trap cleanup EXIT INT TERM

cd -- "$PROJECT_DIR"
docker compose --env-file "$ENV_FILE" exec -T mysql \
  sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -uroot --default-character-set=utf8mb4 --single-transaction --routines --triggers --events --hex-blob --databases campus_events' \
  | gzip -9 > "$partial"

gzip -t -- "$partial"
mv -- "$partial" "$target"
trap - EXIT INT TERM

find "$BACKUP_DIR" -maxdepth 1 -type f -name 'campus_events_*.sql.gz' \
  -mtime +"$RETENTION_DAYS" -delete

echo "Backup created: $target"
