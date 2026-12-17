-- ====================================================
-- Apex Backpack — Database Schema (REFERENCE ONLY)
-- ----------------------------------------------------
-- You do NOT need to run this manually. The table is
-- created automatically on resource start by
-- build/server/database.lua. This file is kept only as
-- documentation / for manual setups.
-- ====================================================

CREATE TABLE IF NOT EXISTS `apex_backpacks` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `backpackID` VARCHAR(64) NOT NULL,
  `owner` VARCHAR(64) DEFAULT NULL,
  `lock_type` ENUM('none','pin','fingerprint') NOT NULL DEFAULT 'none',
  `pin` VARCHAR(16) DEFAULT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `backpackID` (`backpackID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
