#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$PROJECT_DIR/.env.production}"
CERT_CONF="${CERT_CONF:-$PROJECT_DIR/deploy/certbot/conf}"
CERT_WEBROOT="${CERT_WEBROOT:-$PROJECT_DIR/deploy/certbot/www}"

if [[ ! -d "$CERT_CONF/live" || ! -d "$CERT_WEBROOT" ]]; then
  echo "Certificate directories do not exist. Complete the initial HTTPS setup first." >&2
  exit 1
fi

docker run --rm \
  -v "$CERT_CONF:/etc/letsencrypt" \
  -v "$CERT_WEBROOT:/var/www/certbot" \
  certbot/certbot:latest renew \
  --webroot -w /var/www/certbot \
  --non-interactive --quiet

cd -- "$PROJECT_DIR"
docker compose \
  -f docker-compose.yml \
  -f deploy/docker-compose.https.yml \
  --env-file "$ENV_FILE" \
  exec -T frontend nginx -s reload
