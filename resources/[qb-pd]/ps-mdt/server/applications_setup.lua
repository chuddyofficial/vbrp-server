-- Creates the table used by the Applications tab (vbrp_lspd_apply writes here, the MDT reviews it).
-- Same schema as sql/applications.sql; safe to run on every start.
MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `mdt_applications` (
          `id` int(10) unsigned NOT NULL AUTO_INCREMENT,
          `citizenid` varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL,
          `character_name` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
          `discord` varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
          `answers` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
          `status` varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT 'pending',
          `submitted_at` timestamp NOT NULL DEFAULT current_timestamp(),
          `reviewed_at` timestamp NULL DEFAULT NULL,
          `reviewed_by` varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
          `denied_at` timestamp NULL DEFAULT NULL,
          `review_notes` text CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci DEFAULT NULL,
          PRIMARY KEY (`id`),
          KEY `idx_citizenid` (`citizenid`),
          KEY `idx_status` (`status`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci
    ]])

    -- applicant_notified = 0 marks a decision the applicant has not been told about yet
    -- (vbrp_lspd_apply tells them on their next login). Existing rows default to 1 so nobody is notified about old decisions.
    local hasColumn = MySQL.scalar.await([[
        SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'mdt_applications' AND COLUMN_NAME = 'applicant_notified'
    ]])
    if (tonumber(hasColumn) or 0) == 0 then
        MySQL.query.await('ALTER TABLE `mdt_applications` ADD COLUMN `applicant_notified` tinyint(1) NOT NULL DEFAULT 1')
    end
end)
