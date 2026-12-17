CREATE TABLE IF NOT EXISTS `cs_hydrants` (
    `coords_key` VARCHAR(64) NOT NULL PRIMARY KEY,
    `x` FLOAT NOT NULL,
    `y` FLOAT NOT NULL,
    `z` FLOAT NOT NULL,
    `district_id` VARCHAR(32) NOT NULL DEFAULT 'default',
    `state` VARCHAR(16) NOT NULL DEFAULT 'Closed',
    `pressure` FLOAT NOT NULL DEFAULT 100,
    `quality` FLOAT NOT NULL DEFAULT 100,
    `locked_by` VARCHAR(64) DEFAULT NULL,
    `opened_by` VARCHAR(64) DEFAULT NULL,
    `opened_at` BIGINT DEFAULT NULL,
    `updated_at` BIGINT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `cs_hydrant_districts` (
    `district_id` VARCHAR(32) NOT NULL PRIMARY KEY,
    `supply_pressure` FLOAT NOT NULL DEFAULT 100,
    `outage` TINYINT(1) NOT NULL DEFAULT 0,
    `updated_at` BIGINT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `cs_hydrant_stats` (
    `citizenid` VARCHAR(64) NOT NULL PRIMARY KEY,
    `hydrants_opened` INT NOT NULL DEFAULT 0,
    `liters_drunk` INT NOT NULL DEFAULT 0,
    `bursts_caused` INT NOT NULL DEFAULT 0,
    `xp` INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
