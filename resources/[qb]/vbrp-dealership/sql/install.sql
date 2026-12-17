-- vbrp-dealership
-- The resource creates these tables itself on start; this file is for reference or manual installs.
-- It uses the existing player_vehicles table (including its balance / paymentamount / paymentsleft / financetime columns).

CREATE TABLE IF NOT EXISTS `vbrp_dealer_prices` (
    `model` VARCHAR(50) NOT NULL,
    `price` INT NOT NULL,
    `updated_by` VARCHAR(50) DEFAULT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`model`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `vbrp_vehicle_loans` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `plate` VARCHAR(15) NOT NULL,
    `citizenid` VARCHAR(50) NOT NULL,
    `model` VARCHAR(50) NOT NULL,
    `price` INT NOT NULL,
    `down_payment` INT NOT NULL,
    `interest_rate` DECIMAL(6,4) NOT NULL,
    `total_owed` INT NOT NULL,
    `payment_amount` INT NOT NULL,
    `payments_total` INT NOT NULL,
    `payments_left` INT NOT NULL,
    `balance` INT NOT NULL,
    `next_due` INT NOT NULL,
    `missed` INT NOT NULL DEFAULT 0,
    `status` ENUM('active','paid','repossessed') NOT NULL DEFAULT 'active',
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `status_due` (`status`, `next_due`),
    KEY `citizenid` (`citizenid`),
    KEY `plate` (`plate`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
