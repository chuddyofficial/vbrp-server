-- vbrp-casino
-- The resource creates these tables itself on start; this file is for reference or manual installs.
-- Chips are the existing `casinochips` item from qb-core shared/items.lua.

CREATE TABLE IF NOT EXISTS `vbrp_casino_stations` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `type` ENUM('cashier','slots','blackjack','roulette') NOT NULL,
    `label` VARCHAR(60) NOT NULL,
    `x` FLOAT NOT NULL,
    `y` FLOAT NOT NULL,
    `z` FLOAT NOT NULL,
    `heading` FLOAT NOT NULL DEFAULT 0,
    `created_by` VARCHAR(50) DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_casino_log` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `citizenid` VARCHAR(50) NOT NULL,
    `game` VARCHAR(20) NOT NULL,
    `bet` INT NOT NULL,
    `payout` INT NOT NULL,
    `detail` TEXT DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `citizenid` (`citizenid`),
    KEY `created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Example audit queries
-- Net result per game over the last day (positive = the casino won):
--   SELECT game, SUM(bet) AS wagered, SUM(payout) AS paid_out, SUM(bet) - SUM(payout) AS house_net
--   FROM vbrp_casino_log WHERE created_at > NOW() - INTERVAL 1 DAY AND game <> 'cashier' GROUP BY game;
-- Biggest winners today:
--   SELECT citizenid, SUM(payout) - SUM(bet) AS net FROM vbrp_casino_log
--   WHERE created_at > NOW() - INTERVAL 1 DAY AND game <> 'cashier' GROUP BY citizenid ORDER BY net DESC LIMIT 10;
