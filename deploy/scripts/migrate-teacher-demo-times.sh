#!/usr/bin/env bash
set +x
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$PROJECT_DIR/.env.production}"
BACKUP_FILE="${MIGRATION_BACKUP_FILE:-$PROJECT_DIR/deploy/backups/campus_events_20270101T150349Z.sql.gz}"
EXPECTED_BACKUP_SHA256="${MIGRATION_EXPECTED_BACKUP_SHA256:-f326f056352da73cff4a928231b2e81b6a43eaf26c3d6ded7bf8e3ead27fae33}"

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

command -v docker >/dev/null 2>&1 || fail 'docker is required.'
[[ -f "$BACKUP_FILE" ]] || fail "Verified backup file is missing: $BACKUP_FILE"

actual_backup_sha256=$(sha256sum "$BACKUP_FILE" | awk '{print $1}')
if [[ "$actual_backup_sha256" != "$EXPECTED_BACKUP_SHA256" ]]; then
  fail "Backup SHA256 mismatch; refusing migration."
fi
printf 'backup_sha256_ok=true\n'

read -r -d '' migration_sql <<'SQL' || true
SET SESSION time_zone = '+08:00';
START TRANSACTION;
SET @id1007=NULL, @title1007=NULL, @org1007=NULL, @status1007=NULL, @cap1007=NULL, @creator1007=NULL, @updated1007=NULL;
SET @id1008=NULL, @title1008=NULL, @org1008=NULL, @status1008=NULL, @cap1008=NULL, @creator1008=NULL, @updated1008=NULL;
SELECT id,title,organizer,status,capacity,created_by,updated_at
  INTO @id1007,@title1007,@org1007,@status1007,@cap1007,@creator1007,@updated1007
  FROM campus_events.activity
 WHERE id=1007 AND title='教师验收演示｜正常报名活动' AND organizer='CampusFlow 教师验收演示'
   AND status='PUBLISHED' AND registration_deadline='2027-01-05 16:51:54'
   AND start_time='2027-01-07 16:51:54' AND end_time='2027-01-07 18:51:54'
 FOR UPDATE;
SELECT id,title,organizer,status,capacity,created_by,updated_at
  INTO @id1008,@title1008,@org1008,@status1008,@cap1008,@creator1008,@updated1008
  FROM campus_events.activity
 WHERE id=1008 AND title='教师验收演示｜名额候补活动' AND organizer='CampusFlow 教师验收演示'
   AND status='PUBLISHED' AND registration_deadline='2027-01-06 16:51:54'
   AND start_time='2027-01-08 16:51:54' AND end_time='2027-01-08 18:51:54'
 FOR UPDATE;
SET @reg_sig_before=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,activity_id,user_id,status,COALESCE(queue_at,'NULL'),COALESCE(registered_at,'NULL'),COALESCE(cancelled_at,'NULL'),COALESCE(checked_in_at,'NULL')) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.registration);
SET @session_sig_before=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,activity_id,created_by,created_at,expires_at,COALESCE(closed_at,'NULL')) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.checkin_session);
SET @user_sig_before=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,username,role,enabled,updated_at) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.app_user);
SET @other_activity_sig_before=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,title,status,registration_deadline,start_time,end_time,capacity,organizer,created_by,COALESCE(published_at,'NULL'),COALESCE(cancelled_at,'NULL'),updated_at) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.activity WHERE id NOT IN (1007,1008));
SET @counts_before=CONCAT((SELECT COUNT(*) FROM campus_events.app_user),'|',(SELECT COUNT(*) FROM campus_events.activity),'|',(SELECT COUNT(*) FROM campus_events.registration),'|',(SELECT COUNT(*) FROM campus_events.checkin_session),'|',(SELECT COUNT(*) FROM campus_events.operation_log));
UPDATE campus_events.activity
   SET registration_deadline='2027-01-14 23:59:00',
       start_time='2027-01-15 09:00:00',
       end_time='2027-01-15 11:00:00',
       updated_at=@updated1007
 WHERE id=1007 AND title='教师验收演示｜正常报名活动' AND organizer='CampusFlow 教师验收演示'
   AND status='PUBLISHED' AND registration_deadline='2027-01-05 16:51:54'
   AND start_time='2027-01-07 16:51:54' AND end_time='2027-01-07 18:51:54';
SET @updated1007_rows=ROW_COUNT();
UPDATE campus_events.activity
   SET registration_deadline='2027-01-14 23:59:00',
       start_time='2027-01-16 09:00:00',
       end_time='2027-01-16 11:00:00',
       updated_at=@updated1008
 WHERE id=1008 AND title='教师验收演示｜名额候补活动' AND organizer='CampusFlow 教师验收演示'
   AND status='PUBLISHED' AND registration_deadline='2027-01-06 16:51:54'
   AND start_time='2027-01-08 16:51:54' AND end_time='2027-01-08 18:51:54';
SET @updated1008_rows=ROW_COUNT();
SET @reg_sig_after=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,activity_id,user_id,status,COALESCE(queue_at,'NULL'),COALESCE(registered_at,'NULL'),COALESCE(cancelled_at,'NULL'),COALESCE(checked_in_at,'NULL')) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.registration);
SET @session_sig_after=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,activity_id,created_by,created_at,expires_at,COALESCE(closed_at,'NULL')) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.checkin_session);
SET @user_sig_after=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,username,role,enabled,updated_at) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.app_user);
SET @other_activity_sig_after=(SELECT SHA2(COALESCE(GROUP_CONCAT(CONCAT_WS('|',id,title,status,registration_deadline,start_time,end_time,capacity,organizer,created_by,COALESCE(published_at,'NULL'),COALESCE(cancelled_at,'NULL'),updated_at) ORDER BY id SEPARATOR ';'),''),256) FROM campus_events.activity WHERE id NOT IN (1007,1008));
SET @counts_after=CONCAT((SELECT COUNT(*) FROM campus_events.app_user),'|',(SELECT COUNT(*) FROM campus_events.activity),'|',(SELECT COUNT(*) FROM campus_events.registration),'|',(SELECT COUNT(*) FROM campus_events.checkin_session),'|',(SELECT COUNT(*) FROM campus_events.operation_log));
SET @target1007_ok=(SELECT COUNT(*)=1 FROM campus_events.activity WHERE id=1007 AND title=@title1007 AND organizer=@org1007 AND status='PUBLISHED' AND registration_deadline='2027-01-14 23:59:00' AND start_time='2027-01-15 09:00:00' AND end_time='2027-01-15 11:00:00' AND registration_deadline < start_time AND start_time < end_time AND NOW() < registration_deadline AND capacity=@cap1007 AND created_by=@creator1007 AND updated_at=@updated1007);
SET @target1008_ok=(SELECT COUNT(*)=1 FROM campus_events.activity WHERE id=1008 AND title=@title1008 AND organizer=@org1008 AND status='PUBLISHED' AND registration_deadline='2027-01-14 23:59:00' AND start_time='2027-01-16 09:00:00' AND end_time='2027-01-16 11:00:00' AND registration_deadline < start_time AND start_time < end_time AND NOW() < registration_deadline AND capacity=@cap1008 AND created_by=@creator1008 AND updated_at=@updated1008);
SET @registrations_ok=(
  (SELECT COUNT(*) FROM campus_events.registration WHERE activity_id=1007)=0
  AND (SELECT COUNT(*) FROM campus_events.registration WHERE activity_id=1008)=2
  AND (SELECT COUNT(*) FROM campus_events.registration r JOIN campus_events.app_user u ON u.id=r.user_id WHERE
      (r.id=1 AND r.activity_id=1008 AND u.username='teacher_demo_a' AND r.status='REGISTERED' AND r.queue_at IS NULL)
      OR
      (r.id=2 AND r.activity_id=1008 AND u.username='teacher_demo_b' AND r.status='WAITLISTED' AND r.queue_at='2026-12-31 16:51:54.053396'))=2
  AND @reg_sig_after=@reg_sig_before
);
SET @checkin_ok=(
  (SELECT COUNT(*) FROM campus_events.checkin_session WHERE activity_id IN (1007,1008))=0
  AND (SELECT COUNT(*) FROM campus_events.registration WHERE activity_id IN (1007,1008) AND (status='CHECKED_IN' OR checked_in_at IS NOT NULL))=0
  AND @session_sig_after=@session_sig_before
);
SET @global_ok=(@counts_after=@counts_before AND @counts_before='6|9|4|3|6' AND @user_sig_after=@user_sig_before AND @other_activity_sig_after=@other_activity_sig_before);
SET @migration_ok=IF(@id1007=1007 AND @id1008=1008 AND @updated1007_rows=1 AND @updated1008_rows=1 AND @target1007_ok=1 AND @target1008_ok=1 AND @registrations_ok=1 AND @checkin_ok=1 AND @global_ok=1,1,0);
SELECT CONCAT('migration_validation_ok=',@migration_ok,'|affected_1007=',@updated1007_rows,'|affected_1008=',@updated1008_rows,'|target_1007_ok=',@target1007_ok,'|target_1008_ok=',@target1008_ok,'|registrations_ok=',@registrations_ok,'|checkin_ok=',@checkin_ok,'|global_ok=',@global_ok,'|counts=',@counts_after);
SET @transaction_control_sql=IF(@migration_ok=1,'COMMIT','ROLLBACK');
PREPARE campusflow_transaction_control FROM @transaction_control_sql;
EXECUTE campusflow_transaction_control;
DEALLOCATE PREPARE campusflow_transaction_control;
SELECT CONCAT('migration_transaction_outcome=',IF(@migration_ok=1,'COMMITTED','ROLLED_BACK'));
SET @failure_signal_sql=IF(@migration_ok=1,'SELECT ''migration_validation_passed''','SELECT (SELECT 1 UNION ALL SELECT 2)');
PREPARE campusflow_failure_signal FROM @failure_signal_sql;
EXECUTE campusflow_failure_signal;
DEALLOCATE PREPARE campusflow_failure_signal;
SQL

if [[ -n "${MIGRATION_MYSQL_CONTAINER:-}" ]]; then
  run_mysql() {
    docker exec -i "$MIGRATION_MYSQL_CONTAINER" sh -c \
      'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot --default-character-set=utf8mb4 --batch --skip-column-names'
  }
else
  run_mysql() {
    (
      cd -- "$PROJECT_DIR"
      docker compose --env-file "$ENV_FILE" exec -T mysql sh -c \
        'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot --default-character-set=utf8mb4 --batch --skip-column-names'
    )
  }
fi

set +e
printf '%s\n' "$migration_sql" | run_mysql
mysql_status=$?
set -e
printf 'migration_client_exit=%s\n' "$mysql_status"
exit "$mysql_status"
