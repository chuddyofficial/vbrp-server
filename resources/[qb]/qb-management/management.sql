-- qb-management :: full schema
-- Safe to run on an existing install: uses IF NOT EXISTS everywhere.
-- "org_type" is 'job', 'gang', or 'shared', and "org_name" is the org's unique key throughout:
-- for job/gang it's the QBCore job/gang name; for shared accounts it's a generated slug
-- (see mgmt_account_members below) since those are player-created, not fixed framework entities.
-- The same tables serve business, gang, and player-pooled account management.

CREATE TABLE IF NOT EXISTS `mgmt_businesses` (
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `label` varchar(100) NOT NULL,
  `label_customized` tinyint(1) NOT NULL DEFAULT 0,
  `logo_url` varchar(255) DEFAULT NULL,
  `color` varchar(20) DEFAULT '#f44336',
  `description` text DEFAULT NULL,
  `banner_url` varchar(255) DEFAULT NULL,
  `opening_hour` tinyint(2) DEFAULT 0,
  `closing_hour` tinyint(2) DEFAULT 24,
  `tax_percent` decimal(5,2) NOT NULL DEFAULT 0.00,
  `discord_webhook` varchar(255) DEFAULT NULL,
  `rating` decimal(3,2) NOT NULL DEFAULT 5.00,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`org_type`, `org_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Per-rank config: pay rates + granular permissions, replacing the single "isboss" bool.
CREATE TABLE IF NOT EXISTS `mgmt_ranks` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `grade` int(11) NOT NULL,
  `hourly_pay` int(11) NOT NULL DEFAULT 0,
  `bonus_percent` decimal(5,2) NOT NULL DEFAULT 0.00,
  `overtime_percent` decimal(5,2) NOT NULL DEFAULT 50.00,
  `holiday_pay_percent` decimal(5,2) NOT NULL DEFAULT 0.00,
  `permissions` longtext NOT NULL DEFAULT '{}',
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `org_grade` (`org_type`, `org_name`, `grade`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Membership for org_type='shared' accounts only (job/gang membership comes from QBCore's own
-- players.job/players.gang columns, so this table is never populated for those two types).
-- role 'owner' behaves like isboss (all permissions, can rename/delete/invite/kick); 'member' sits
-- at virtual grade 0 and is governed by mgmt_ranks(org_type='shared', grade=0).permissions, exactly
-- like a non-boss job rank.
CREATE TABLE IF NOT EXISTS `mgmt_account_members` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `role` enum('owner','member') NOT NULL DEFAULT 'member',
  `spending_limit` bigint(20) NOT NULL DEFAULT 0,
  `spent_today` bigint(20) NOT NULL DEFAULT 0,
  `spent_reset_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `added_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `org_citizen` (`org_name`, `citizenid`),
  KEY `citizenid` (`citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Time clock

CREATE TABLE IF NOT EXISTS `mgmt_timeclock` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `clock_in` timestamp NOT NULL DEFAULT current_timestamp(),
  `clock_out` timestamp NULL DEFAULT NULL,
  `seconds_worked` int(11) NOT NULL DEFAULT 0,
  `paid` tinyint(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Payroll

CREATE TABLE IF NOT EXISTS `mgmt_payroll_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `hours` decimal(6,2) NOT NULL,
  `hourly_pay` int(11) NOT NULL,
  `bonus` int(11) NOT NULL DEFAULT 0,
  `overtime` int(11) NOT NULL DEFAULT 0,
  `total` int(11) NOT NULL,
  `run_by` varchar(11) DEFAULT NULL,
  `date` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Finance: multiple named sub-ledgers per business, all summing to the QBCore society account.

CREATE TABLE IF NOT EXISTS `mgmt_ledgers` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `ledger_name` enum('checking','savings','petty_cash','payroll_reserve','emergency_fund') NOT NULL,
  `balance` bigint(20) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `org_ledger` (`org_type`, `org_name`, `ledger_name`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mgmt_transactions` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `ledger_name` varchar(30) NOT NULL DEFAULT 'checking',
  `type` enum('deposit','withdraw','payroll','invoice','purchase','transfer','refund') NOT NULL,
  `amount` bigint(20) NOT NULL,
  `reason` varchar(150) DEFAULT NULL,
  `citizenid` varchar(11) DEFAULT NULL,
  `receipt_id` varchar(20) DEFAULT NULL,
  `date` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_date` (`org_type`, `org_name`, `date`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Invoices (business -> citizen)

CREATE TABLE IF NOT EXISTS `mgmt_invoices` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `reason` varchar(150) NOT NULL,
  `amount` bigint(20) NOT NULL,
  `status` enum('pending','paid','declined','expired') NOT NULL DEFAULT 'pending',
  `due_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `resolved_at` timestamp NULL DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_status` (`org_type`, `org_name`, `status`),
  KEY `citizenid` (`citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Inventory management (on top of the existing qb-inventory stash; this tracks metadata,
-- reorder thresholds, and purchase/supplier history the stash itself doesn't).

CREATE TABLE IF NOT EXISTS `mgmt_inventory_items` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `item_name` varchar(50) NOT NULL,
  `low_stock_threshold` int(11) NOT NULL DEFAULT 10,
  `unit_cost` int(11) NOT NULL DEFAULT 0,
  `times_sold` int(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `org_item` (`org_type`, `org_name`, `item_name`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mgmt_purchase_orders` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `requested_by` varchar(11) NOT NULL,
  `item_name` varchar(50) NOT NULL,
  `quantity` int(11) NOT NULL,
  `unit_cost` int(11) NOT NULL DEFAULT 0,
  `status` enum('pending','approved','rejected','fulfilled') NOT NULL DEFAULT 'pending',
  `resolved_by` varchar(11) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `resolved_at` timestamp NULL DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_status` (`org_type`, `org_name`, `status`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Scheduling

CREATE TABLE IF NOT EXISTS `mgmt_shifts` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `starts_at` timestamp NOT NULL,
  `ends_at` timestamp NOT NULL,
  `status` enum('scheduled','accepted','swap_requested','completed','missed') NOT NULL DEFAULT 'scheduled',
  `swap_with` varchar(11) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Applications

CREATE TABLE IF NOT EXISTS `mgmt_applications` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `applicant_name` varchar(100) NOT NULL,
  `age` int(11) DEFAULT NULL,
  `experience` text DEFAULT NULL,
  `availability` varchar(150) DEFAULT NULL,
  `answers` longtext DEFAULT NULL,
  `status` enum('pending','interview','accepted','denied') NOT NULL DEFAULT 'pending',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `resolved_at` timestamp NULL DEFAULT NULL,
  `review_notes` text DEFAULT NULL,
  `reviewed_by` varchar(100) DEFAULT NULL,
  `reviewed_at` timestamp NULL DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_status` (`org_type`, `org_name`, `status`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Performance: reviews, notes, warnings, achievements

CREATE TABLE IF NOT EXISTS `mgmt_reviews` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `reviewed_by` varchar(11) NOT NULL,
  `attendance` tinyint(1) NOT NULL DEFAULT 5,
  `professionalism` tinyint(1) NOT NULL DEFAULT 5,
  `activity` tinyint(1) NOT NULL DEFAULT 5,
  `teamwork` tinyint(1) NOT NULL DEFAULT 5,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mgmt_notes` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `author` varchar(11) NOT NULL,
  `note` text NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mgmt_warnings` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `issued_by` varchar(11) NOT NULL,
  `reason` varchar(200) NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mgmt_achievements` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `achievement` varchar(50) NOT NULL,
  `awarded_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  UNIQUE KEY `org_citizen_achievement` (`org_type`, `org_name`, `citizenid`, `achievement`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Vacation / leave requests

CREATE TABLE IF NOT EXISTS `mgmt_leave_requests` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `citizenid` varchar(11) NOT NULL,
  `starts_at` timestamp NOT NULL,
  `ends_at` timestamp NOT NULL,
  `reason` varchar(200) DEFAULT NULL,
  `status` enum('pending','approved','denied') NOT NULL DEFAULT 'pending',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_citizen` (`org_type`, `org_name`, `citizenid`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Announcements

CREATE TABLE IF NOT EXISTS `mgmt_announcements` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `author` varchar(11) NOT NULL,
  `message` text NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_name` (`org_type`, `org_name`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Activity feed (drives the dashboard's "Recent Activity" widget)

CREATE TABLE IF NOT EXISTS `mgmt_activity_log` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `org_type` enum('job','gang','shared') NOT NULL,
  `org_name` varchar(50) NOT NULL,
  `message` varchar(200) NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  PRIMARY KEY (`id`) USING BTREE,
  KEY `org_name` (`org_type`, `org_name`)
) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
