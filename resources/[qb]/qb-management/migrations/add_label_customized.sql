-- Only needed if you already ran management.sql before `label_customized` was added.
-- Safe to re-run: skips silently if the column already exists.

SET @col_exists = (
    SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'mgmt_businesses' AND COLUMN_NAME = 'label_customized'
);

SET @sql = IF(@col_exists = 0,
    'ALTER TABLE mgmt_businesses ADD COLUMN label_customized TINYINT(1) NOT NULL DEFAULT 0 AFTER label',
    'SELECT 1');

PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
