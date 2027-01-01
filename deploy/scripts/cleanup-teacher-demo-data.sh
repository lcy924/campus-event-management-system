#!/usr/bin/env bash
set +x
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEACHER_DEMO_PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
source "$SCRIPT_DIR/lib/teacher-demo-common.sh"

mode='dry-run'
confirmed=0
while (( $# > 0 )); do
  case "$1" in
    --execute)
      mode='execute'
      ;;
    --confirm-campus-teacher-demo)
      confirmed=1
      ;;
    --help|-h)
      cat <<'EOF'
Usage: cleanup-teacher-demo-data.sh [--execute --confirm-campus-teacher-demo]

Default mode is a read-only dry run. Execute mode deletes only:
- teacher_demo_admin, teacher_demo_a and teacher_demo_b
- the three fixed teacher demo activities
- activities created by teacher_demo_admin whose title starts with 教师现场验收-
- their registrations, check-in sessions and related operation logs

Any ambiguous title, unexpected relation or action against non-demo data aborts
before any delete is executed.
EOF
      exit 0
      ;;
    *)
      teacher_demo_fail "Unknown argument: $1"
      ;;
  esac
  shift
done

if [[ "$mode" == 'execute' ]] && (( confirmed != 1 )); then
  teacher_demo_fail 'Execute mode requires --confirm-campus-teacher-demo.'
fi

teacher_demo_require_docker
teacher_demo_assert_timezone

declare -A demo_user_ids=()
declare -A demo_usernames_by_id=()
admin_id=''
admin_row=$(teacher_demo_query_lines \
  "SELECT id, role, enabled FROM app_user WHERE username='$TEACHER_DEMO_ADMIN_USERNAME';")
if [[ -n "$admin_row" ]]; then
  IFS=$'\t' read -r admin_id admin_role admin_enabled <<< "$admin_row"
  teacher_demo_is_uint "$admin_id" \
    || teacher_demo_fail 'Demo administrator id is invalid.'
  if [[ "$admin_role" != 'ADMIN' ]]; then
    teacher_demo_fail "Account $TEACHER_DEMO_ADMIN_USERNAME has role $admin_role, expected ADMIN."
  fi
  demo_user_ids["$admin_id"]=1
  demo_usernames_by_id["$admin_id"]=$TEACHER_DEMO_ADMIN_USERNAME
  printf 'cleanup_target_account username=%s role=%s id=%s\n' \
    "$TEACHER_DEMO_ADMIN_USERNAME" "$admin_role" "$admin_id"
fi

for username in "${TEACHER_DEMO_STUDENT_USERNAMES[@]}"; do
  row=$(teacher_demo_query_lines \
    "SELECT id, role, enabled, real_name FROM app_user WHERE username='$username';")
  [[ -n "$row" ]] || continue
  IFS=$'\t' read -r user_id user_role user_enabled user_real_name <<< "$row"
  teacher_demo_is_uint "$user_id" || teacher_demo_fail "Invalid id for $username."
  expected_real_name=${TEACHER_DEMO_STUDENT_REAL_NAMES[$username]}
  if [[ "$user_role" != 'STUDENT' ]] || [[ "$user_real_name" != "$expected_real_name" ]]; then
    teacher_demo_fail "Account $username has unexpected role/name; cleanup aborted."
  fi
  demo_user_ids["$user_id"]=1
  demo_usernames_by_id["$user_id"]=$username
  printf 'cleanup_target_account username=%s role=%s enabled=%s id=%s\n' \
    "$username" "$user_role" "$user_enabled" "$user_id"
done

title_list=''
for title in "${TEACHER_DEMO_ACTIVITY_TITLES[@]}"; do
  quoted_title=$(teacher_demo_sql_quote "$title")
  title_list+="${title_list:+,}$quoted_title"
done
organizer_sql=$(teacher_demo_sql_quote "$TEACHER_DEMO_ORGANIZER")

activity_where="organizer=$organizer_sql OR title IN ($title_list)"
if [[ -n "$admin_id" ]]; then
  activity_where+=" OR created_by=$admin_id"
fi
activity_rows=$(teacher_demo_query_lines \
  "SELECT id, title, organizer, created_by, status FROM activity WHERE $activity_where ORDER BY id;")

declare -A fixed_seen=()
declare -a target_activity_ids=()
declare -A target_activity_ids_set=()
if [[ -n "$activity_rows" ]]; then
  while IFS=$'\t' read -r activity_id title organizer created_by status; do
    [[ -n "${activity_id:-}" ]] || continue
    teacher_demo_is_uint "$activity_id" \
      || teacher_demo_fail "Invalid target activity id: $activity_id"
    teacher_demo_is_uint "$created_by" \
      || teacher_demo_fail "Invalid creator id for activity $activity_id."
    [[ -n "$admin_id" && "$created_by" == "$admin_id" ]] \
      || teacher_demo_fail "Activity $activity_id is not owned by $TEACHER_DEMO_ADMIN_USERNAME; cleanup aborted."

    fixed=0
    for expected_title in "${TEACHER_DEMO_ACTIVITY_TITLES[@]}"; do
      if [[ "$title" == "$expected_title" ]]; then
        fixed=1
        if [[ "$organizer" != "$TEACHER_DEMO_ORGANIZER" ]]; then
          teacher_demo_fail "Fixed demo activity $activity_id has an unexpected organizer; cleanup aborted."
        fi
        fixed_seen["$expected_title"]=$(( ${fixed_seen[$expected_title]:-0} + 1 ))
        if (( fixed_seen["$expected_title"] > 1 )); then
          teacher_demo_fail "Duplicate fixed demo activity title '$expected_title'; cleanup aborted."
        fi
        break
      fi
    done

    if (( fixed == 0 )) && [[ "$title" != "$TEACHER_DEMO_TEACHER_CREATED_PREFIX"* ]]; then
      teacher_demo_fail "Demo administrator owns non-demo activity $activity_id ('$title'); cleanup aborted."
    fi

    if [[ -n "${target_activity_ids_set[$activity_id]:-}" ]]; then
      teacher_demo_fail "Duplicate target activity id $activity_id; cleanup aborted."
    fi
    target_activity_ids_set["$activity_id"]=1
    target_activity_ids+=("$activity_id")
    printf 'cleanup_target_activity id=%s title=%s status=%s\n' \
      "$activity_id" "$title" "$status"
  done <<< "$activity_rows"
fi

activity_id_list=''
if (( ${#target_activity_ids[@]} > 0 )); then
  activity_id_list=$(IFS=,; printf '%s' "${target_activity_ids[*]}")
fi
user_id_list=''
if (( ${#demo_user_ids[@]} > 0 )); then
  user_id_list=$(IFS=,; printf '%s' "${!demo_user_ids[*]}")
fi

declare -a registration_ids=()
if [[ -n "$activity_id_list" ]]; then
  registration_rows=$(teacher_demo_query_lines \
    "SELECT r.id, r.activity_id, r.user_id, r.status, u.username FROM registration r JOIN app_user u ON u.id=r.user_id WHERE r.activity_id IN ($activity_id_list) ORDER BY r.id;")
  if [[ -n "$registration_rows" ]]; then
    while IFS=$'\t' read -r registration_id activity_id user_id status username; do
      [[ -n "${registration_id:-}" ]] || continue
      teacher_demo_is_uint "$registration_id" || teacher_demo_fail "Invalid registration id $registration_id."
      teacher_demo_is_uint "$activity_id" || teacher_demo_fail "Invalid registration activity id $activity_id."
      teacher_demo_is_uint "$user_id" || teacher_demo_fail "Invalid registration user id $user_id."
      if [[ -z "${demo_user_ids[$user_id]:-}" ]] || [[ "$username" == "$TEACHER_DEMO_ADMIN_USERNAME" ]]; then
        teacher_demo_fail "Registration $registration_id links target activity $activity_id to non-demo student $username; cleanup aborted."
      fi
      registration_ids+=("$registration_id")
    done <<< "$registration_rows"
  fi
fi

declare -a checkin_session_ids=()
if [[ -n "$activity_id_list" ]]; then
  session_rows=$(teacher_demo_query_lines \
    "SELECT id, activity_id, created_by FROM checkin_session WHERE activity_id IN ($activity_id_list) ORDER BY id;")
  if [[ -n "$session_rows" ]]; then
    while IFS=$'\t' read -r session_id activity_id created_by; do
      [[ -n "${session_id:-}" ]] || continue
      teacher_demo_is_uint "$session_id" || teacher_demo_fail "Invalid check-in session id $session_id."
      if [[ -z "$admin_id" || "$created_by" != "$admin_id" ]]; then
        teacher_demo_fail "Check-in session $session_id was created by unexpected user id $created_by; cleanup aborted."
      fi
      checkin_session_ids+=("$session_id")
    done <<< "$session_rows"
  fi
fi

declare -a operation_log_ids=()
log_where='1=0'
if [[ -n "$activity_id_list" ]]; then
  log_where+=" OR (target_type='ACTIVITY' AND target_id IN ($activity_id_list))"
fi
if [[ -n "$user_id_list" ]]; then
  log_where+=" OR user_id IN ($user_id_list)"
fi
log_rows=$(teacher_demo_query_lines \
  "SELECT id, user_id, action, target_type, target_id FROM operation_log WHERE $log_where ORDER BY id;")
if [[ -n "$log_rows" ]]; then
  while IFS=$'\t' read -r log_id user_id action target_type target_id; do
    [[ -n "${log_id:-}" ]] || continue
    teacher_demo_is_uint "$log_id" || teacher_demo_fail "Invalid operation log id $log_id."
    teacher_demo_is_uint "$user_id" || teacher_demo_fail "Invalid operation log user id $user_id."
    teacher_demo_is_uint "$target_id" || teacher_demo_fail "Invalid operation log target id $target_id."
    if [[ -z "${demo_user_ids[$user_id]:-}" ]]; then
      teacher_demo_fail "Operation log $log_id links demo data to non-demo user id $user_id; cleanup aborted."
    fi
    if [[ "$target_type" != 'ACTIVITY' ]] || [[ -z "${target_activity_ids_set[$target_id]:-}" ]]; then
      teacher_demo_fail "Demo account user id $user_id has operation log $log_id on non-demo target $target_type/$target_id; cleanup aborted."
    fi
    operation_log_ids+=("$log_id")
  done <<< "$log_rows"
fi

if (( ${#demo_user_ids[@]} == 0 && ${#target_activity_ids[@]} == 0 )); then
  printf 'cleanup_targets=0 no_demo_data_found=true no_changes_made=true\n'
  exit 0
fi

printf 'validated_users=%s validated_activities=%s validated_registrations=%s validated_checkin_sessions=%s validated_operation_logs=%s\n' \
  "${#demo_user_ids[@]}" "${#target_activity_ids[@]}" "${#registration_ids[@]}" "${#checkin_session_ids[@]}" "${#operation_log_ids[@]}"
printf 'relation_validation=passed no_external_relations=true\n'

if [[ "$mode" == 'dry-run' ]]; then
  printf 'dry_run=true no_data_modified=true\n'
  exit 0
fi

sql="SELECT GET_LOCK('$TEACHER_DEMO_LOCK_NAME', 30);\nSTART TRANSACTION;\n"
if [[ -n "$user_id_list" || -n "$activity_id_list" ]]; then
  delete_log_where='1=0'
  if [[ -n "$activity_id_list" ]]; then
    delete_log_where+=" OR (target_type='ACTIVITY' AND target_id IN ($activity_id_list))"
  fi
  if [[ -n "$user_id_list" ]]; then
    delete_log_where+=" OR user_id IN ($user_id_list)"
  fi
  sql+="DELETE FROM operation_log WHERE $delete_log_where;\n"
fi
if [[ -n "$activity_id_list" ]]; then
  sql+="DELETE FROM checkin_session WHERE activity_id IN ($activity_id_list);\n"
  sql+="DELETE FROM registration WHERE activity_id IN ($activity_id_list);\n"
  sql+="DELETE FROM activity WHERE id IN ($activity_id_list);\n"
fi
if [[ -n "$user_id_list" ]]; then
  sql+="DELETE FROM app_user WHERE id IN ($user_id_list);\n"
fi
sql+="COMMIT;\nSELECT RELEASE_LOCK('$TEACHER_DEMO_LOCK_NAME');\n"
printf '%b' "$sql" | teacher_demo_mysql >/dev/null

remaining_accounts=$(teacher_demo_query_scalar \
  "SELECT COUNT(*) FROM app_user WHERE username IN ('$TEACHER_DEMO_ADMIN_USERNAME', '$TEACHER_DEMO_STUDENT_A_USERNAME', '$TEACHER_DEMO_STUDENT_B_USERNAME');")
remaining_activities=0
if [[ -n "$activity_id_list" ]]; then
  remaining_activities=$(teacher_demo_query_scalar \
    "SELECT COUNT(*) FROM activity WHERE id IN ($activity_id_list);")
fi
remaining_relations=0
if [[ -n "$activity_id_list" ]]; then
  remaining_relations=$(teacher_demo_query_scalar \
    "SELECT (SELECT COUNT(*) FROM registration WHERE activity_id IN ($activity_id_list)) + (SELECT COUNT(*) FROM checkin_session WHERE activity_id IN ($activity_id_list));")
fi
remaining_logs=0
post_log_where='1=0'
if [[ -n "$activity_id_list" ]]; then
  post_log_where+=" OR (target_type='ACTIVITY' AND target_id IN ($activity_id_list))"
fi
if [[ -n "$user_id_list" ]]; then
  post_log_where+=" OR user_id IN ($user_id_list)"
fi
if [[ "$post_log_where" != '1=0' ]]; then
  remaining_logs=$(teacher_demo_query_scalar \
    "SELECT COUNT(*) FROM operation_log WHERE $post_log_where;")
fi
if [[ "$remaining_accounts" != '0' || "$remaining_activities" != '0' || "$remaining_relations" != '0' || "$remaining_logs" != '0' ]]; then
  teacher_demo_fail "Post-cleanup verification failed: accounts=$remaining_accounts activities=$remaining_activities relations=$remaining_relations logs=$remaining_logs."
fi

printf 'cleanup_complete=true deleted_users=%s deleted_activities=%s deleted_registrations=%s deleted_checkin_sessions=%s deleted_operation_logs=%s\n' \
  "${#demo_user_ids[@]}" "${#target_activity_ids[@]}" "${#registration_ids[@]}" "${#checkin_session_ids[@]}" "${#operation_log_ids[@]}"
