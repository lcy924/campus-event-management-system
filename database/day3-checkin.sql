-- Day 3 check-in migration. This script is idempotent on MySQL 5.7.37.
-- The application account does not need ALTER privilege; db.ps1 runs it as root.

USE campus_events;

CREATE TABLE IF NOT EXISTS checkin_session (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  activity_id BIGINT UNSIGNED NOT NULL,
  token_hash BINARY(32) NOT NULL,
  created_by BIGINT UNSIGNED NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expires_at DATETIME NOT NULL,
  closed_at DATETIME NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uk_checkin_session_token_hash (token_hash),
  KEY idx_checkin_session_activity (activity_id, closed_at, expires_at, id),
  KEY idx_checkin_session_creator (created_by),
  CONSTRAINT fk_checkin_session_activity
    FOREIGN KEY (activity_id) REFERENCES activity (id),
  CONSTRAINT fk_checkin_session_creator
    FOREIGN KEY (created_by) REFERENCES app_user (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @checked_in_column_exists = (
  SELECT COUNT(*)
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'registration'
    AND COLUMN_NAME = 'checked_in_at'
);
SET @sql = IF(
  @checked_in_column_exists = 0,
  'ALTER TABLE registration ADD COLUMN checked_in_at DATETIME NULL AFTER cancelled_at',
  'SET @noop = 1'
);
PREPARE statement FROM @sql;
EXECUTE statement;
DEALLOCATE PREPARE statement;

SET @checkin_index_exists = (
  SELECT COUNT(*)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'registration'
    AND INDEX_NAME = 'idx_registration_checkin'
);
SET @sql = IF(
  @checkin_index_exists = 0,
  'ALTER TABLE registration ADD KEY idx_registration_checkin (activity_id, status, checked_in_at, id)',
  'SET @noop = 1'
);
PREPARE statement FROM @sql;
EXECUTE statement;
DEALLOCATE PREPARE statement;
