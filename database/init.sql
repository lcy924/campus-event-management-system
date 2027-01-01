-- Campus Events day-1 schema and seed data.
-- Compatible with MySQL 8.0+ and the MySQL 5.7 instance available on this machine.
-- The runtime database account is provisioned by scripts/db.ps1 from local .env.

SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS campus_events
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE campus_events;

CREATE TABLE IF NOT EXISTS app_user (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  username VARCHAR(50) NOT NULL,
  password_hash VARCHAR(100) NOT NULL,
  real_name VARCHAR(50) NOT NULL,
  role VARCHAR(20) NOT NULL,
  enabled TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_app_user_username (username),
  KEY idx_app_user_role (role)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS activity (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  title VARCHAR(120) NOT NULL,
  category VARCHAR(50) NOT NULL,
  description TEXT NOT NULL,
  location VARCHAR(160) NOT NULL,
  start_time DATETIME NOT NULL,
  end_time DATETIME NOT NULL,
  registration_deadline DATETIME NOT NULL,
  capacity INT UNSIGNED NOT NULL,
  organizer VARCHAR(100) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
  created_by BIGINT UNSIGNED NOT NULL,
  published_at DATETIME NULL,
  cancelled_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_activity_status_start (status, start_time),
  KEY idx_activity_category (category),
  KEY idx_activity_created_by (created_by),
  CONSTRAINT fk_activity_creator
    FOREIGN KEY (created_by) REFERENCES app_user (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS registration (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  activity_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  status VARCHAR(20) NOT NULL,
  queue_at DATETIME(6) NULL,
  registered_at DATETIME NULL,
  cancelled_at DATETIME NULL,
  checked_in_at DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_registration_activity_user (activity_id, user_id),
  KEY idx_registration_waitlist (activity_id, status, queue_at, id),
  KEY idx_registration_checkin (activity_id, status, checked_in_at, id),
  KEY idx_registration_user (user_id, status, updated_at, id),
  KEY idx_registration_user_updated (user_id, updated_at, id),
  CONSTRAINT fk_registration_activity
    FOREIGN KEY (activity_id) REFERENCES activity (id),
  CONSTRAINT fk_registration_user
    FOREIGN KEY (user_id) REFERENCES app_user (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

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

CREATE TABLE IF NOT EXISTS operation_log (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id BIGINT UNSIGNED NOT NULL,
  username VARCHAR(50) NOT NULL,
  action VARCHAR(40) NOT NULL,
  target_type VARCHAR(40) NOT NULL,
  target_id BIGINT UNSIGNED NOT NULL,
  detail VARCHAR(255) NOT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_operation_log_user (user_id),
  KEY idx_operation_log_target (target_type, target_id),
  KEY idx_operation_log_created (created_at, id),
  KEY idx_operation_log_action_created (action, created_at, id),
  CONSTRAINT fk_operation_log_user
    FOREIGN KEY (user_id) REFERENCES app_user (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Public course-demo accounts. Only BCrypt hashes are stored in the schema;
-- these fixed demo credentials are not real user or production credentials.
INSERT INTO app_user (id, username, password_hash, real_name, role, enabled)
VALUES
  (1, 'admin', '$2a$10$ISbzCt5O31rBDVvixfPzHeBi4YLyJYKaOq2/Q9xJ.z.NcAAsfZvI2', '系统管理员', 'ADMIN', 1),
  (2, 'student', '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS', '林同学', 'STUDENT', 1)
ON DUPLICATE KEY UPDATE
  password_hash = VALUES(password_hash),
  real_name = VALUES(real_name),
  role = VALUES(role),
  enabled = VALUES(enabled);

-- Idempotent sample events for the hall. Explicit ids prevent duplicate seed
-- rows when this script is re-run; dates are relative to first initialization.
INSERT IGNORE INTO activity
  (id, title, category, description, location, start_time, end_time, registration_deadline,
   capacity, organizer, status, created_by, published_at)
VALUES
  (1001, '人工智能与校园生活主题讲座', '学术讲座',
   '从大模型、计算机视觉到智能校园服务，邀请计算机学院教师分享人工智能在真实学习场景中的应用，并留出互动问答时间。',
   '图书馆报告厅', DATE_ADD(NOW(), INTERVAL 3 DAY), DATE_ADD(NOW(), INTERVAL 3 DAY) + INTERVAL 2 HOUR,
   DATE_ADD(NOW(), INTERVAL 2 DAY), 180, '计算机学院学生会', 'PUBLISHED', 1, NOW()),
  (1002, '冬日校园音乐夜', '文艺演出',
   '校园乐队、民乐社与街舞社联合呈现的冬季专场演出。现场设置自由点歌与社团互动区，欢迎带上同学一起参加。',
   '大学生活动中心剧场', DATE_ADD(NOW(), INTERVAL 5 DAY), DATE_ADD(NOW(), INTERVAL 5 DAY) + INTERVAL 150 MINUTE,
   DATE_ADD(NOW(), INTERVAL 4 DAY), 320, '校大学生艺术团', 'PUBLISHED', 1, NOW()),
  (1003, '秋季师生篮球友谊赛', '体育运动',
   '以学院为单位的五人制篮球友谊赛，鼓励跨年级组队。比赛采用小组循环加淘汰赛制，现场提供饮用水与基础医疗服务。',
   '东区篮球场', DATE_ADD(NOW(), INTERVAL 7 DAY), DATE_ADD(NOW(), INTERVAL 7 DAY) + INTERVAL 3 HOUR,
   DATE_ADD(NOW(), INTERVAL 5 DAY), 120, '校体育运动委员会', 'PUBLISHED', 1, NOW()),
  (1004, '社区图书整理志愿服务', '志愿服务',
   '走进学校周边社区图书室，协助完成图书分类、上架和借阅标签更新。累计服务时长将计入志愿服务记录。',
   '青禾社区文化站', DATE_ADD(NOW(), INTERVAL 2 DAY), DATE_ADD(NOW(), INTERVAL 2 DAY) + INTERVAL 3 HOUR,
   DATE_ADD(NOW(), INTERVAL 1 DAY), 40, '青年志愿者协会', 'PUBLISHED', 1, NOW()),
  (1005, '社团开放日：找到你的同频伙伴', '社团活动',
   '二十余个学生社团集中展示特色项目，现场可体验手作、摄影、辩论和机器人互动，并了解本学期社团活动安排。',
   '中心广场', DATE_ADD(NOW(), INTERVAL 4 DAY), DATE_ADD(NOW(), INTERVAL 4 DAY) + INTERVAL 4 HOUR,
   DATE_ADD(NOW(), INTERVAL 3 DAY), 500, '校学生社团联合会', 'PUBLISHED', 1, NOW()),
  (1006, '校园创新项目路演训练营', '创新创业',
   '面向有初步项目想法的大学生团队，围绕问题定义、商业模式和路演表达开展半天训练，优秀项目可获得导师持续辅导。',
   '创新实践中心 204', DATE_ADD(NOW(), INTERVAL 9 DAY), DATE_ADD(NOW(), INTERVAL 9 DAY) + INTERVAL 4 HOUR,
   DATE_ADD(NOW(), INTERVAL 7 DAY), 80, '创新创业学院', 'PUBLISHED', 1, NOW());
