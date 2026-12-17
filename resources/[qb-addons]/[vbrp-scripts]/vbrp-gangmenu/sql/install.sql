-- vbrp-gangmenu: the resource creates these itself at start (CREATE TABLE IF NOT EXISTS). Provided for manual installs.
-- It also relies on qb-management (mgmt_ledgers, mgmt_transactions) and player_vehicles, which already exist.

CREATE TABLE IF NOT EXISTS `vbrp_gang_stats` (
    `gang` VARCHAR(50) NOT NULL,
    `rep` INT NOT NULL DEFAULT 0,
    `level` INT NOT NULL DEFAULT 1,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`gang`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_logs` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `gang` VARCHAR(50) NOT NULL,
    `citizenid` VARCHAR(50) DEFAULT NULL,
    `action` VARCHAR(40) NOT NULL,
    `details` TEXT DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `gang_time` (`gang`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_rep_log` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `gang` VARCHAR(50) NOT NULL,
    `amount` INT NOT NULL,
    `reason` VARCHAR(80) DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `gang_time` (`gang`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_ranks` (
    `gang` VARCHAR(50) NOT NULL,
    `grade` INT NOT NULL,
    `label` VARCHAR(40) DEFAULT NULL,
    `permissions` TEXT DEFAULT NULL,
    `withdraw_limit` INT DEFAULT NULL,
    PRIMARY KEY (`gang`, `grade`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_settings` (
    `gang` VARCHAR(50) NOT NULL,
    `motto` VARCHAR(80) DEFAULT NULL,
    `description` VARCHAR(400) DEFAULT NULL,
    `color` VARCHAR(7) DEFAULT NULL,
    `updated_by` VARCHAR(50) DEFAULT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`gang`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_fund_tx` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `gang` VARCHAR(50) NOT NULL,
    `citizenid` VARCHAR(50) NOT NULL,
    `type` ENUM('deposit','withdraw') NOT NULL,
    `amount` INT NOT NULL,
    `account` VARCHAR(20) NOT NULL,
    `status` ENUM('pending','done','failed') NOT NULL DEFAULT 'pending',
    `receipt` VARCHAR(30) DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `gang_time` (`gang`, `created_at`),
    KEY `member_time` (`gang`, `citizenid`, `type`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_gang_seen` (
    `citizenid` VARCHAR(50) NOT NULL,
    `gang` VARCHAR(50) NOT NULL,
    `last_seen` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`citizenid`),
    KEY `gang` (`gang`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
