#!/usr/bin/env bash
set +x
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEACHER_DEMO_PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
source "$SCRIPT_DIR/lib/teacher-demo-common.sh"

mode='apply'
case "${1:-}" in
  --dry-run)
    mode='dry-run'
    ;;
  --help|-h)
    cat <<'EOF'
Usage: init-demo-data.sh [--dry-run]

Creates the approved CampusFlow teacher-acceptance accounts, activities and
baseline registrations. Existing rows are never updated or reset.

The administrator account teacher_demo_admin must first be created through:
  ./deploy/scripts/create-admin.sh

Student passwords are prompted twice without echo and are passed only through
memory and standard-input pipes. They are never stored in files, logs or
environment variables.
EOF
    exit 0
    ;;
  '')
    ;;
  *)
    teacher_demo_fail "Unknown argument: $1"
    ;;
esac

teacher_demo_require_docker
teacher_demo_require_python_bcrypt
teacher_demo_assert_timezone

admin_state=$(teacher_demo_query_scalar \
  "SELECT CONCAT(role, '|', enabled) FROM app_user WHERE username='$TEACHER_DEMO_ADMIN_USERNAME' LIMIT 1;")
admin_id=''
if [[ -z "$admin_state" ]]; then
  if [[ "$mode" == 'dry-run' ]]; then
    printf 'admin_account=missing username=%s required_action=create-admin.sh\n' \
      "$TEACHER_DEMO_ADMIN_USERNAME"
  else
    teacher_demo_fail "Administrator $TEACHER_DEMO_ADMIN_USERNAME does not exist. Run create-admin.sh first, then rerun this script."
  fi
else
  if [[ "$admin_state" != 'ADMIN|1' ]]; then
    teacher_demo_fail "Administrator $TEACHER_DEMO_ADMIN_USERNAME has an unexpected role/status (${admin_state}); refusing to continue."
  fi
  admin_id=$(teacher_demo_query_scalar \
    "SELECT id FROM app_user WHERE username='$TEACHER_DEMO_ADMIN_USERNAME';")
  teacher_demo_is_uint "$admin_id" \
    || teacher_demo_fail "Administrator id is invalid for $TEACHER_DEMO_ADMIN_USERNAME."
  printf 'admin_account=verified username=%s\n' "$TEACHER_DEMO_ADMIN_USERNAME"
fi

declare -A missing_students=()
declare -A password_hashes=()
declare -A activity_existing=()
declare -A fixed_seen=()

for username in "${TEACHER_DEMO_STUDENT_USERNAMES[@]}"; do
  expected_real_name=${TEACHER_DEMO_STUDENT_REAL_NAMES[$username]}
  row=$(teacher_demo_query_scalar \
    "SELECT CONCAT(role, '|', enabled, '|', real_name) FROM app_user WHERE username='$username' LIMIT 1;")
  if [[ -z "$row" ]]; then
    missing_students["$username"]=1
    printf 'student_account=missing username=%s\n' "$username"
    continue
  fi
  expected_row="STUDENT|1|$expected_real_name"
  if [[ "$row" != "$expected_row" ]]; then
    teacher_demo_fail "Existing account $username conflicts with the approved demo identity; nothing was overwritten."
  fi
  printf 'student_account=existing username=%s preserved=true\n' "$username"
done

for title in "${TEACHER_DEMO_ACTIVITY_TITLES[@]}"; do
  title_sql=$(teacher_demo_sql_quote "$title")
  rows=$(teacher_demo_query_lines \
    "SELECT id, organizer, created_by, status FROM activity WHERE title=$title_sql ORDER BY id;")
  line_count=0
  if [[ -n "$rows" ]]; then
    line_count=$(printf '%s\n' "$rows" | sed '/^$/d' | wc -l)
  fi
  if (( line_count > 1 )); then
    teacher_demo_fail "Multiple activities already use the reserved title '$title'; refusing to continue."
  fi
  if (( line_count == 1 )); then
    IFS=$'\t' read -r activity_id organizer created_by status <<< "$rows"
    if [[ "$organizer" != "$TEACHER_DEMO_ORGANIZER" ]] \
      || [[ "$created_by" != "$admin_id" ]]; then
      teacher_demo_fail "Activity '$title' conflicts with the approved demo marker/creator; nothing was overwritten."
    fi
    teacher_demo_is_uint "$activity_id" \
      || teacher_demo_fail "Existing demo activity id is invalid for '$title'."
    activity_existing["$title"]=$activity_id
    printf 'activity=existing title=%s id=%s status=%s preserved=true\n' \
      "$title" "$activity_id" "$status"
  else
    printf 'activity=missing title=%s\n' "$title"
  fi
done

marker_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ORGANIZER")
title_list=''
for title in "${TEACHER_DEMO_ACTIVITY_TITLES[@]}"; do
  quoted_title=$(teacher_demo_sql_quote "$title")
  title_list+="${title_list:+,}$quoted_title"
done
unexpected_marker=$(teacher_demo_query_scalar \
  "SELECT COUNT(*) FROM activity WHERE organizer=$marker_sql AND title NOT IN ($title_list);")
if [[ "$unexpected_marker" != '0' ]]; then
  teacher_demo_fail "Found $unexpected_marker activity row(s) with the demo organizer but an unexpected title; refusing to continue."
fi

if [[ "$mode" == 'dry-run' ]]; then
  printf 'dry_run=true no_passwords_requested=true no_data_modified=true\n'
  if [[ -z "$admin_id" ]]; then
    printf 'admin_precondition_met=false required_action=run_create-admin.sh_then_rerun_dry-run\n'
  else
    printf 'admin_precondition_met=true\n'
  fi
  printf 'planned_new_student_accounts=%s\n' "${#missing_students[@]}"
  printf 'planned_new_activities=%s\n' "$(( ${#TEACHER_DEMO_ACTIVITY_TITLES[@]} - ${#activity_existing[@]} ))"
  printf 'planned_baseline_registrations_checked_on_apply=true\n'
  exit 0
fi

for username in "${TEACHER_DEMO_STUDENT_USERNAMES[@]}"; do
  if [[ -z "${missing_students[$username]:-}" ]]; then
    continue
  fi
  password=''
  teacher_demo_prompt_password "$username" password
  hash=$(teacher_demo_bcrypt_hash "$password")
  unset password
  password_hashes["$username"]=$hash
done

sql="SELECT GET_LOCK('$TEACHER_DEMO_LOCK_NAME', 30);\nSTART TRANSACTION;\n"

for username in "${TEACHER_DEMO_STUDENT_USERNAMES[@]}"; do
  if [[ -z "${missing_students[$username]:-}" ]]; then
    continue
  fi
  real_name=${TEACHER_DEMO_STUDENT_REAL_NAMES[$username]}
  hash=${password_hashes[$username]}
  username_sql=$(teacher_demo_sql_quote "$username")
  real_name_sql=$(teacher_demo_sql_quote "$real_name")
  hash_sql=$(teacher_demo_sql_quote "$hash")
  sql+="INSERT INTO app_user (username, password_hash, real_name, role, enabled)\n"
  sql+="SELECT $username_sql, $hash_sql, $real_name_sql, 'STUDENT', 1 FROM DUAL\n"
  sql+="WHERE NOT EXISTS (SELECT 1 FROM app_user WHERE username=$username_sql);\n"
done

normal_title_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ACTIVITY_NORMAL")
waitlist_title_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ACTIVITY_WAITLIST")
checkin_title_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ACTIVITY_CHECKIN")
category_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_CATEGORY")
organizer_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ORGANIZER")

sql+="INSERT INTO activity (title, category, description, location, start_time, end_time, registration_deadline, capacity, organizer, status, created_by, published_at)\n"
sql+="SELECT $normal_title_sql, $category_sql, '教师验收演示用虚构活动，用于体验浏览、报名与取消流程。', '教师验收演示场地 A（虚构）', DATE_ADD(NOW(), INTERVAL 7 DAY), DATE_ADD(DATE_ADD(NOW(), INTERVAL 7 DAY), INTERVAL 2 HOUR), DATE_ADD(NOW(), INTERVAL 5 DAY), 20, $organizer_sql, 'PUBLISHED', $admin_id, NOW() FROM DUAL\n"
sql+="WHERE NOT EXISTS (SELECT 1 FROM activity WHERE title=$normal_title_sql);\n"

sql+="INSERT INTO activity (title, category, description, location, start_time, end_time, registration_deadline, capacity, organizer, status, created_by, published_at)\n"
sql+="SELECT $waitlist_title_sql, $category_sql, '教师验收演示用虚构活动，容量为 1，用于展示候补队列及自动递补。', '教师验收演示场地 B（虚构）', DATE_ADD(NOW(), INTERVAL 8 DAY), DATE_ADD(DATE_ADD(NOW(), INTERVAL 8 DAY), INTERVAL 2 HOUR), DATE_ADD(NOW(), INTERVAL 6 DAY), 1, $organizer_sql, 'PUBLISHED', $admin_id, NOW() FROM DUAL\n"
sql+="WHERE NOT EXISTS (SELECT 1 FROM activity WHERE title=$waitlist_title_sql);\n"

sql+="INSERT INTO activity (title, category, description, location, start_time, end_time, registration_deadline, capacity, organizer, status, created_by, published_at)\n"
sql+="SELECT $checkin_title_sql, $category_sql, '教师验收演示用虚构活动，初始化时已处于签到时间窗口内。', '教师验收演示场地 C（虚构）', DATE_SUB(NOW(), INTERVAL 5 MINUTE), DATE_ADD(NOW(), INTERVAL 7 DAY), DATE_SUB(NOW(), INTERVAL 1 DAY), 10, $organizer_sql, 'PUBLISHED', $admin_id, DATE_SUB(NOW(), INTERVAL 10 MINUTE) FROM DUAL\n"
sql+="WHERE NOT EXISTS (SELECT 1 FROM activity WHERE title=$checkin_title_sql);\n"

student_a_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_STUDENT_A_USERNAME")
student_b_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_STUDENT_B_USERNAME")

sql+="INSERT INTO registration (activity_id, user_id, status, queue_at, registered_at)\n"
sql+="SELECT a.id, u.id, 'REGISTERED', NULL, NOW() FROM activity a JOIN app_user u ON u.username=$student_a_sql\n"
sql+="WHERE a.title=$waitlist_title_sql AND a.organizer=$organizer_sql\n"
sql+="AND NOT EXISTS (SELECT 1 FROM registration r WHERE r.activity_id=a.id AND r.user_id=u.id);\n"

sql+="INSERT INTO registration (activity_id, user_id, status, queue_at, registered_at)\n"
sql+="SELECT a.id, u.id, 'WAITLISTED', NOW(6), NULL FROM activity a JOIN app_user u ON u.username=$student_b_sql\n"
sql+="WHERE a.title=$waitlist_title_sql AND a.organizer=$organizer_sql\n"
sql+="AND NOT EXISTS (SELECT 1 FROM registration r WHERE r.activity_id=a.id AND r.user_id=u.id);\n"

sql+="INSERT INTO registration (activity_id, user_id, status, queue_at, registered_at)\n"
sql+="SELECT a.id, u.id, 'REGISTERED', NULL, NOW() FROM activity a JOIN app_user u ON u.username=$student_a_sql\n"
sql+="WHERE a.title=$checkin_title_sql AND a.organizer=$organizer_sql\n"
sql+="AND NOT EXISTS (SELECT 1 FROM registration r WHERE r.activity_id=a.id AND r.user_id=u.id);\n"

sql+="COMMIT;\nSELECT RELEASE_LOCK('$TEACHER_DEMO_LOCK_NAME');\n"
printf '%b' "$sql" | teacher_demo_mysql >/dev/null
unset sql password_hashes hash

for username in "${TEACHER_DEMO_STUDENT_USERNAMES[@]}"; do
  expected_real_name=${TEACHER_DEMO_STUDENT_REAL_NAMES[$username]}
  row=$(teacher_demo_query_scalar \
    "SELECT CONCAT(role, '|', enabled, '|', real_name) FROM app_user WHERE username='$username' LIMIT 1;")
  if [[ "$row" != "STUDENT|1|$expected_real_name" ]]; then
    teacher_demo_fail "Post-check failed for demo student $username."
  fi
done

fixed_count=$(teacher_demo_query_scalar \
  "SELECT COUNT(*) FROM activity WHERE organizer=$organizer_sql AND title IN ($normal_title_sql, $waitlist_title_sql, $checkin_title_sql);")
if [[ "$fixed_count" != '3' ]]; then
  teacher_demo_fail "Post-check expected 3 fixed demo activities, found $fixed_count."
fi

registration_count=$(teacher_demo_query_scalar \
  "SELECT COUNT(*) FROM registration r JOIN activity a ON a.id=r.activity_id JOIN app_user u ON u.id=r.user_id WHERE a.organizer=$organizer_sql AND ((a.title=$waitlist_title_sql AND u.username IN ($student_a_sql, $student_b_sql)) OR (a.title=$checkin_title_sql AND u.username=$student_a_sql));")
if [[ "$registration_count" != '3' ]]; then
  teacher_demo_fail "Post-check expected 3 baseline demo registrations, found $registration_count."
fi

printf 'students_ready=%s new_students=%s existing_students=%s\n' \
  "${#TEACHER_DEMO_STUDENT_USERNAMES[@]}" \
  "${#missing_students[@]}" \
  "$(( ${#TEACHER_DEMO_STUDENT_USERNAMES[@]} - ${#missing_students[@]} ))"
printf 'activities_total=%s new_activities=%s existing_activities=%s\n' \
  "$fixed_count" \
  "$(( ${#TEACHER_DEMO_ACTIVITY_TITLES[@]} - ${#activity_existing[@]} ))" \
  "${#activity_existing[@]}"
printf 'baseline_registrations=%s\n' "$registration_count"

activity_states=$(teacher_demo_query_lines \
  "SELECT title, status, CASE WHEN status='CANCELLED' THEN 'CANCELLED' WHEN title=$checkin_title_sql THEN CASE WHEN end_time<=NOW() THEN 'EXPIRED' WHEN start_time>NOW() THEN 'NOT_STARTED' ELSE 'CHECKIN_OPEN' END ELSE CASE WHEN registration_deadline<=NOW() OR start_time<=NOW() THEN 'EXPIRED' ELSE 'REGISTRATION_OPEN' END END FROM activity WHERE organizer=$organizer_sql AND title IN ($normal_title_sql, $waitlist_title_sql, $checkin_title_sql) ORDER BY id;")
while IFS=$'\t' read -r title status state; do
  [[ -n "${title:-}" ]] || continue
  printf 'activity_state title=%s status=%s state=%s preserved=true\n' "$title" "$status" "$state"
  if [[ "$state" == 'EXPIRED' ]]; then
    teacher_demo_warn "Demo activity '$title' is expired. It was not reset or overwritten; rerun cleanup/initialization only after explicit review."
  elif [[ "$state" == 'CANCELLED' ]]; then
    teacher_demo_warn "Demo activity '$title' is cancelled. It was not reset or overwritten."
  fi
done <<< "$activity_states"

printf 'init_demo_data=complete idempotent_replay_safe=true\n'
