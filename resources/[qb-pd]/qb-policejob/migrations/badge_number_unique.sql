-- Run this once against your database if mdt_profiles.badge_number doesn't
-- already have a unique index. Safe to re-run: it no-ops if the key exists.
-- (mdt_profiles is owned by ps-mdt; this only adds an index, no data changes.)

SET @exists := (
    SELECT COUNT(*) FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE()
      AND TABLE_NAME = 'mdt_profiles'
      AND INDEX_NAME = 'badge_number_unique'
);

SET @sql := IF(@exists = 0,
    'ALTER TABLE `mdt_profiles` ADD UNIQUE KEY `badge_number_unique` (`badge_number`)',
    'SELECT 1');

PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
