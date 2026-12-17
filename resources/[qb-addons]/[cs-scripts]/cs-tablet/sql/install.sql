CREATE TABLE IF NOT EXISTS `tablet_notes` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(64) NOT NULL,
  `title` VARCHAR(100) NOT NULL,
  `content` TEXT NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `identifier` (`identifier`)
);

CREATE TABLE IF NOT EXISTS `tablet_reports` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `case_number` VARCHAR(20) NOT NULL,
  `title` VARCHAR(150) NOT NULL,
  `content` TEXT NOT NULL,
  `author_identifier` VARCHAR(64) NOT NULL,
  `author_name` VARCHAR(100) NOT NULL,
  `job` VARCHAR(50) NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'open',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `case_number` (`case_number`)
);

CREATE TABLE IF NOT EXISTS `tablet_warrants` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `target_identifier` VARCHAR(64) NOT NULL,
  `target_name` VARCHAR(100) NOT NULL,
  `reason` VARCHAR(255) NOT NULL,
  `issued_by_identifier` VARCHAR(64) NOT NULL,
  `issued_by_name` VARCHAR(100) NOT NULL,
  `status` VARCHAR(20) NOT NULL DEFAULT 'active',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `target_identifier` (`target_identifier`)
);

CREATE TABLE IF NOT EXISTS `tablet_announcements` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `title` VARCHAR(150) NOT NULL,
  `content` TEXT NOT NULL,
  `author_name` VARCHAR(100) NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
);
