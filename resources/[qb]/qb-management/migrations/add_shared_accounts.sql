-- Only needed if you already ran management.sql before shared-account support was added.
-- Safe to re-run.

ALTER TABLE mgmt_businesses MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_ranks MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_timeclock MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_payroll_log MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_ledgers MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_transactions MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_invoices MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_inventory_items MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_purchase_orders MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_shifts MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_applications MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_reviews MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_notes MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_warnings MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_achievements MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_leave_requests MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_announcements MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;
ALTER TABLE mgmt_activity_log MODIFY COLUMN org_type ENUM('job','gang','shared') NOT NULL;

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
