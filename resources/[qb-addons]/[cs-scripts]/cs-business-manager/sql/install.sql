CREATE TABLE IF NOT EXISTS `business_accounts` (
  `business_id` VARCHAR(50) NOT NULL,
  `balance` INT(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`business_id`)
);

CREATE TABLE IF NOT EXISTS `business_employees` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `business_id` VARCHAR(50) NOT NULL,
  `identifier` VARCHAR(64) NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `grade` INT(11) NOT NULL DEFAULT 0,
  `hired_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `business_employee_unique` (`business_id`, `identifier`)
);

CREATE TABLE IF NOT EXISTS `business_timeclock` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `business_id` VARCHAR(50) NOT NULL,
  `identifier` VARCHAR(64) NOT NULL,
  `clock_in` DATETIME NOT NULL,
  `clock_out` DATETIME DEFAULT NULL,
  PRIMARY KEY (`id`)
);

CREATE TABLE IF NOT EXISTS `business_transactions` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `business_id` VARCHAR(50) NOT NULL,
  `identifier` VARCHAR(64) DEFAULT NULL,
  `type` VARCHAR(20) NOT NULL,
  `amount` INT(11) NOT NULL,
  `reason` VARCHAR(255) DEFAULT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
);
