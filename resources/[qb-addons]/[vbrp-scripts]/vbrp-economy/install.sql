-- vbrp-economy schema v1. The resource creates all of this itself on start; this file is for reference / manual setup.
CREATE TABLE IF NOT EXISTS `vbrp_schema` (`version` INT NOT NULL, `applied_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (`version`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_progress` (
  `citizenid` VARCHAR(50) NOT NULL,
  `track` VARCHAR(32) NOT NULL,
  `xp` BIGINT NOT NULL DEFAULT 0,
  `rep` INT NOT NULL DEFAULT 0,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`citizenid`, `track`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_wallet` (
  `citizenid` VARCHAR(50) NOT NULL,
  `coins` BIGINT NOT NULL DEFAULT 0,
  `lifetime_earned` BIGINT NOT NULL DEFAULT 0,
  `lifetime_spent` BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`citizenid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_transactions` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `citizenid` VARCHAR(50) NOT NULL,
  `kind` VARCHAR(24) NOT NULL,
  `amount` BIGINT NOT NULL,
  `balance_after` BIGINT NOT NULL DEFAULT 0,
  `reason` VARCHAR(255) DEFAULT NULL,
  `actor` VARCHAR(80) DEFAULT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_tx_citizen` (`citizenid`, `id`),
  KEY `idx_tx_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_stats` (
  `citizenid` VARCHAR(50) NOT NULL,
  `stat` VARCHAR(64) NOT NULL,
  `value` BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`citizenid`, `stat`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_achievements` (
  `citizenid` VARCHAR(50) NOT NULL,
  `achievement` VARCHAR(64) NOT NULL,
  `unlocked_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`citizenid`, `achievement`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_settings` (
  `k` VARCHAR(100) NOT NULL,
  `v` LONGTEXT DEFAULT NULL,
  `updated_by` VARCHAR(80) DEFAULT NULL,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`k`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_boosters` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `citizenid` VARCHAR(50) NOT NULL,
  `kind` VARCHAR(24) NOT NULL,
  `multiplier` DECIMAL(6,2) NOT NULL DEFAULT 1.00,
  `expires_at` BIGINT NOT NULL,
  `source` VARCHAR(80) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_boost_citizen` (`citizenid`),
  KEY `idx_boost_expires` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_audit` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `actor` VARCHAR(80) DEFAULT NULL,
  `action` VARCHAR(64) NOT NULL,
  `target` VARCHAR(80) DEFAULT NULL,
  `detail` LONGTEXT DEFAULT NULL,
  `severity` TINYINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_audit_created` (`created_at`),
  KEY `idx_audit_action` (`action`),
  KEY `idx_audit_target` (`target`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_payouts` (
  `citizenid` VARCHAR(50) NOT NULL,
  `source` VARCHAR(48) NOT NULL,
  `hour_bucket` BIGINT NOT NULL,
  `amount` BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (`citizenid`, `source`, `hour_bucket`),
  KEY `idx_payout_bucket` (`hour_bucket`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO `vbrp_schema` (`version`) VALUES (1);
