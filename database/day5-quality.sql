-- Day 5 query index migration. Idempotent on MySQL 5.7.37.

USE campus_events;

SET @index_exists = (
  SELECT COUNT(*)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'registration'
    AND INDEX_NAME = 'idx_registration_user_updated'
);
SET @sql = IF(
  @index_exists = 0,
  'ALTER TABLE registration ADD KEY idx_registration_user_updated (user_id, updated_at, id)',
  'SET @noop = 1'
);
PREPARE statement FROM @sql;
EXECUTE statement;
DEALLOCATE PREPARE statement;

SET @index_exists = (
  SELECT COUNT(*)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'operation_log'
    AND INDEX_NAME = 'idx_operation_log_created'
);
SET @sql = IF(
  @index_exists = 0,
  'ALTER TABLE operation_log ADD KEY idx_operation_log_created (created_at, id)',
  'SET @noop = 1'
);
PREPARE statement FROM @sql;
EXECUTE statement;
DEALLOCATE PREPARE statement;

SET @index_exists = (
  SELECT COUNT(*)
  FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'operation_log'
    AND INDEX_NAME = 'idx_operation_log_action_created'
);
SET @sql = IF(
  @index_exists = 0,
  'ALTER TABLE operation_log ADD KEY idx_operation_log_action_created (action, created_at, id)',
  'SET @noop = 1'
);
PREPARE statement FROM @sql;
EXECUTE statement;
DEALLOCATE PREPARE statement;
