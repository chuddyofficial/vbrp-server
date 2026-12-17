-- vbrp-doorlock creates this table by itself on start; this file is only for manual installs.
CREATE TABLE IF NOT EXISTS `vbrp_doors` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `name` VARCHAR(60) NOT NULL,
    `doors` LONGTEXT NOT NULL,                          -- JSON: [{ "model": hash, "x": 0, "y": 0, "z": 0, "heading": 0 }, ...]
    `lock_type` VARCHAR(16) NOT NULL DEFAULT 'standard', -- 'standard' | 'keypad'
    `locked` TINYINT(1) NOT NULL DEFAULT 1,
    `access` LONGTEXT NOT NULL,                         -- JSON: { jobs, jobTypes, gangs, citizenids, items, bypass }
    `code` VARCHAR(8) DEFAULT NULL,                     -- keypad code, digits only, never sent to clients
    `settings` LONGTEXT NOT NULL,                       -- JSON: { maxDistance, autoLockSeconds, slides, garage, onDutyOnly, alertJob }
    `created_by` VARCHAR(50) DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
