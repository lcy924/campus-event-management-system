-- Production-only initialization hardening for a brand-new data volume.
-- This disables the two public course-demo users without deleting any rows.
-- Existing databases must be handled separately by an explicit administrator.

USE campus_events;

UPDATE app_user
SET enabled = 0
WHERE username IN ('admin', 'student');
