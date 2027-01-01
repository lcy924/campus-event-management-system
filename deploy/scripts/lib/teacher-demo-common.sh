#!/usr/bin/env bash

TEACHER_DEMO_ADMIN_USERNAME='teacher_demo_admin'
TEACHER_DEMO_STUDENT_A_USERNAME='teacher_demo_a'
TEACHER_DEMO_STUDENT_B_USERNAME='teacher_demo_b'
TEACHER_DEMO_STUDENT_USERNAMES=(
  "$TEACHER_DEMO_STUDENT_A_USERNAME"
  "$TEACHER_DEMO_STUDENT_B_USERNAME"
)
declare -A TEACHER_DEMO_STUDENT_REAL_NAMES=(
  ["$TEACHER_DEMO_STUDENT_A_USERNAME"]='验收学生甲'
  ["$TEACHER_DEMO_STUDENT_B_USERNAME"]='验收学生乙'
)

TEACHER_DEMO_ORGANIZER='CampusFlow 教师验收演示'
TEACHER_DEMO_CATEGORY='教师验收演示'
TEACHER_DEMO_ACTIVITY_NORMAL='教师验收演示｜正常报名活动'
TEACHER_DEMO_ACTIVITY_WAITLIST='教师验收演示｜名额候补活动'
TEACHER_DEMO_ACTIVITY_CHECKIN='教师验收演示｜现场签到活动'
TEACHER_DEMO_ACTIVITY_TITLES=(
  "$TEACHER_DEMO_ACTIVITY_NORMAL"
  "$TEACHER_DEMO_ACTIVITY_WAITLIST"
  "$TEACHER_DEMO_ACTIVITY_CHECKIN"
)
TEACHER_DEMO_TEACHER_CREATED_PREFIX='教师现场验收-'
TEACHER_DEMO_LOCK_NAME='campusflow_teacher_demo_data'
TEACHER_DEMO_DATABASE="${DEMO_DATABASE:-campus_events}"
TEACHER_DEMO_PYTHON=''

teacher_demo_project_dir() {
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd
}

teacher_demo_fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

teacher_demo_warn() {
  printf 'WARNING: %s\n' "$*" >&2
}

teacher_demo_require_docker() {
  command -v docker >/dev/null 2>&1 || teacher_demo_fail 'docker is required.'
  if [[ -z "${DEMO_MYSQL_CONTAINER:-}" ]]; then
    docker compose version >/dev/null 2>&1 || teacher_demo_fail 'docker compose is required.'
  fi
}

teacher_demo_require_python_bcrypt() {
  local candidate
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1 \
      && "$candidate" -c 'import bcrypt' >/dev/null 2>&1; then
      TEACHER_DEMO_PYTHON=$candidate
      return 0
    fi
  done
  teacher_demo_fail 'python3 (or python) with the bcrypt module is required.'
}

teacher_demo_is_uint() {
  [[ "${1:-}" =~ ^[1-9][0-9]*$ ]]
}

teacher_demo_mysql() {
  local database=$TEACHER_DEMO_DATABASE
  if [[ -n "${DEMO_MYSQL_CONTAINER:-}" ]]; then
    docker exec -i "$DEMO_MYSQL_CONTAINER" sh -c \
      'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot --default-character-set=utf8mb4 --batch --skip-column-names "$1"' \
      sh "$database"
  else
    (
      cd -- "$TEACHER_DEMO_PROJECT_DIR"
      docker compose --env-file "$TEACHER_DEMO_PROJECT_DIR/.env.production" exec -T mysql sh -c \
        'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot --default-character-set=utf8mb4 --batch --skip-column-names "$1"' \
        sh "$database"
    )
  fi
}

teacher_demo_query_scalar() {
  local sql=$1
  local output
  output=$(printf '%s\n' "$sql" | teacher_demo_mysql)
  printf '%s' "${output//$'\r'/}"
}

teacher_demo_query_lines() {
  local sql=$1
  local output
  output=$(printf '%s\n' "$sql" | teacher_demo_mysql)
  printf '%s' "${output//$'\r'/}"
}

teacher_demo_assert_timezone() {
  local timezone_info
  local session_timezone
  local offset_hours
  timezone_info=$(teacher_demo_query_scalar \
    "SELECT CONCAT(@@session.time_zone, '|', TIMESTAMPDIFF(HOUR, UTC_TIMESTAMP(), NOW()));")
  IFS='|' read -r session_timezone offset_hours <<< "$timezone_info"
  if [[ "$offset_hours" != '8' ]]; then
    teacher_demo_fail "MySQL session must use Asia/Shanghai (+08:00), got session_time_zone=${session_timezone:-unknown}, offset_hours=${offset_hours:-unknown}."
  fi
  printf 'mysql_timezone_ok=true session_time_zone=%s utc_offset_hours=%s\n' \
    "$session_timezone" "$offset_hours"
}

teacher_demo_sql_quote() {
  local value=$1
  value=${value//\\/\\\\}
  value=${value//\'/\'\'}
  printf "'%s'" "$value"
}

teacher_demo_prompt_password() {
  local username=$1
  local output_variable=$2
  local first=''
  local second=''
  local byte_length=''

  while true; do
    printf 'Password for %s (12-72 UTF-8 bytes): ' "$username" >&2
    IFS= read -r -s first || teacher_demo_fail "Unable to read password for $username."
    printf '\n' >&2
    printf 'Confirm password for %s: ' "$username" >&2
    IFS= read -r -s second || teacher_demo_fail "Unable to read password confirmation for $username."
    printf '\n' >&2

    if [[ "$first" != "$second" ]]; then
      printf 'Passwords do not match. Try again.\n' >&2
      first=''
      second=''
      continue
    fi

    byte_length=$(printf '%s' "$first" | "$TEACHER_DEMO_PYTHON" -c \
      'import sys; print(len(sys.stdin.buffer.read()))')
    if [[ ! "$byte_length" =~ ^[0-9]+$ ]] || (( byte_length < 12 || byte_length > 72 )); then
      printf 'Password must be 12-72 UTF-8 bytes.\n' >&2
      first=''
      second=''
      continue
    fi

    printf -v "$output_variable" '%s' "$first"
    unset first second
    return 0
  done
}

teacher_demo_bcrypt_hash() {
  local password=$1
  local hash
  hash=$(printf '%s' "$password" | "$TEACHER_DEMO_PYTHON" -c \
    'import sys, bcrypt; data = sys.stdin.buffer.read(); print(bcrypt.hashpw(data, bcrypt.gensalt(rounds=12, prefix=b"2a")).decode("ascii"))')
  if [[ ! "$hash" =~ ^\$2a\$12\$[./A-Za-z0-9]{53}$ ]]; then
    teacher_demo_fail 'Generated password hash is not a valid BCrypt cost-12 value.'
  fi
  printf '%s' "$hash"
}
