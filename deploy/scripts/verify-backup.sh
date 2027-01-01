#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 || ! -r "$1" ]]; then
  echo "Usage: $0 /path/to/campus_events_YYYYMMDDTHHMMSSZ.sql.gz" >&2
  exit 1
fi

backup="$(realpath -- "$1")"
gzip -t -- "$backup"

container="campus-events-restore-check-$(date +%s)-$$"
cleanup() {
  docker rm -f -v "$container" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

# Isolated from production: no published ports, no production network or volume.
docker run -d --rm --name "$container" \
  --platform linux/amd64 \
  --network none \
  --memory 256m \
  --cpus 0.5 \
  --pids-limit 128 \
  -e MYSQL_ALLOW_EMPTY_PASSWORD=yes \
  -v /var/lib/mysql \
  mysql:5.7.37 \
  --character-set-server=utf8mb4 \
  --collation-server=utf8mb4_unicode_ci \
  --performance-schema=OFF \
  --innodb-buffer-pool-size=64M >/dev/null

ready=0
for _ in $(seq 1 60); do
  if docker exec "$container" mysqladmin ping -uroot --silent >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 2
done

if [[ "$ready" -ne 1 ]]; then
  echo "Temporary MySQL did not become ready." >&2
  exit 1
fi

gzip -cd -- "$backup" | docker exec -i "$container" \
  mysql -uroot --default-character-set=utf8mb4

tables="$(docker exec "$container" mysql -uroot --batch --skip-column-names \
  -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='campus_events' AND table_type='BASE TABLE';")"
users="$(docker exec "$container" mysql -uroot --batch --skip-column-names \
  -e "SELECT COUNT(*) FROM campus_events.app_user;")"

if [[ "$tables" -lt 5 ]]; then
  echo "Restore check failed: expected at least 5 tables, got $tables." >&2
  exit 1
fi

echo "Restore check passed: $tables tables, $users app_user rows."
