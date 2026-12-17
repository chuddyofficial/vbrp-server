-- vbrp-farming tables. The resource also creates these itself on start (CREATE TABLE IF NOT EXISTS), so running this file is optional.
CREATE TABLE IF NOT EXISTS `vbrp_winery_batches` (
    `id`         INT NOT NULL AUTO_INCREMENT,
    `citizenid`  VARCHAR(50) NOT NULL,
    `quality`    TINYINT UNSIGNED NOT NULL,
    `bottles`    TINYINT UNSIGNED NOT NULL,
    `status`     VARCHAR(12) NOT NULL DEFAULT 'pressed',
    `pressed_at` BIGINT NOT NULL,
    `ready_at`   BIGINT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_owner_status` (`citizenid`, `status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_winery_contracts` (
    `day`       DATE NOT NULL,
    `idx`       TINYINT UNSIGNED NOT NULL,
    `fulfilled` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`day`, `idx`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_vendor_stock` (
    `id`         INT NOT NULL AUTO_INCREMENT,
    `citizenid`  VARCHAR(50) NOT NULL,
    `item`       VARCHAR(32) NOT NULL,
    `qty`        INT NOT NULL,
    `expires_at` BIGINT NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    KEY `idx_owner` (`citizenid`, `item`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_vendor_permits` (
    `citizenid`  VARCHAR(50) NOT NULL,
    `expires_at` BIGINT NOT NULL,
    PRIMARY KEY (`citizenid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
