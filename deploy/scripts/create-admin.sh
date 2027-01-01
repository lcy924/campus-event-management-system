#!/usr/bin/env bash
set +x
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$PROJECT_DIR/.env.production}"

fail() {
  printf '%s\n' "$*" >&2
}

validate_admin_username() {
  local username=$1

  if [[ ! "$username" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{2,49}$ ]]; then
    fail "Use 3-50 characters: an initial letter or digit, followed by letters, digits, dots, underscores, or hyphens."
    return 1
  fi

  case "${username,,}" in
    admin|student)
      fail "Use a new username instead of a reserved demo account name."
      return 1
      ;;
  esac
}

read_secret() {
  local prompt=$1
  local variable_name=$2

  IFS= read -r -s -p "$prompt" "$variable_name"
  local read_status=$?
  printf '\n' >&2
  return "$read_status"
}

passwords_match() {
  [[ "$1" == "$2" ]]
}

main() {
  trap 'unset ADMIN_PASSWORD ADMIN_PASSWORD_CONFIRM 2>/dev/null || true' EXIT

  IFS= read -r -p "Production admin username: " ADMIN_USER
  validate_admin_username "$ADMIN_USER" || return 2

  read_secret "Production admin password (12-72 UTF-8 bytes): " ADMIN_PASSWORD || {
    fail "Unable to read password."
    return 2
  }
  read_secret "Confirm production admin password: " ADMIN_PASSWORD_CONFIRM || {
    fail "Unable to read password confirmation."
    return 2
  }

  if ! passwords_match "$ADMIN_PASSWORD" "$ADMIN_PASSWORD_CONFIRM"; then
    fail "Passwords do not match."
    return 2
  fi

  set +e
  printf '%s' "$ADMIN_PASSWORD" | docker compose --env-file "$ENV_FILE" exec -T backend \
    java \
    -Xms32m \
    -Xmx128m \
    -XX:MaxMetaspaceSize=128m \
    -Dloader.main=com.campusevents.cli.CreateAdminCli \
    -cp /app/app.jar \
    org.springframework.boot.loader.launch.PropertiesLauncher \
    "$ADMIN_USER"
  command_status=${PIPESTATUS[1]}
  set -e

  unset ADMIN_PASSWORD ADMIN_PASSWORD_CONFIRM

  case "$command_status" in
    0)
      return 0
      ;;
    2|3|4)
      return "$command_status"
      ;;
    *)
      fail "Administrator creation command failed before it could complete (exit $command_status)."
      return "$command_status"
      ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
