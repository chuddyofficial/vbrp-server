-- vbrp-minerefinery (tables are also created automatically on resource start)
CREATE TABLE IF NOT EXISTS `vbrp_refinery_contracts` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `tier` VARCHAR(16) NOT NULL,
  `item` VARCHAR(48) NOT NULL,
  `qty` INT NOT NULL,
  `reward_cash` INT NOT NULL,
  `reward_xp` INT NOT NULL DEFAULT 0,
  `reward_rep` INT NOT NULL DEFAULT 0,
  `reward_bc` INT NOT NULL DEFAULT 0,
  `status` VARCHAR(12) NOT NULL DEFAULT 'open',
  `citizenid` VARCHAR(50) NULL,
  `created_at` INT NOT NULL,
  `expires_at` INT NOT NULL,
  `accepted_at` INT NULL,
  `done_at` INT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_status` (`status`, `expires_at`),
  KEY `idx_cid` (`citizenid`, `status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_refinery_daily` (
  `day` INT NOT NULL,
  `item` VARCHAR(48) NOT NULL,
  `qty` INT NOT NULL DEFAULT 0,
  PRIMARY KEY (`day`, `item`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_refinery_flags` (
  `citizenid` VARCHAR(50) NOT NULL,
  `flag` VARCHAR(64) NOT NULL,
  `created_at` INT NOT NULL,
  PRIMARY KEY (`citizenid`, `flag`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;