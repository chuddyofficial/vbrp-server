-- Tiny generic key/value store used by qb-policejob for small persisted
-- settings (currently: the roll-call briefing board). Run this once.

CREATE TABLE IF NOT EXISTS `kvp_store` (
  `key` varchar(100) NOT NULL,
  `value` longtext NOT NULL,
  PRIMARY KEY (`key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
