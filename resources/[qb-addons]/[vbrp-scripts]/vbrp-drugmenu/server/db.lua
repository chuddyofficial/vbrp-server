DM = DM or {}
DM.dbReady = false

while GetResourceState('oxmysql') ~= 'started' do Wait(0) end

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_drug_log` (
            `id` BIGINT NOT NULL AUTO_INCREMENT,
            `gang` VARCHAR(50) NOT NULL,
            `citizenid` VARCHAR(50) NOT NULL,
            `action` VARCHAR(32) NOT NULL,
            `item` VARCHAR(64) NOT NULL DEFAULT '',
            `amount` INT NOT NULL DEFAULT 0,
            `value` INT NOT NULL DEFAULT 0,
            `note` VARCHAR(120) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_gang_time` (`gang`, `created_at`),
            KEY `idx_action_item_time` (`action`, `item`, `created_at`),
            KEY `idx_gang_cid` (`gang`, `citizenid`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_drug_stock` (
            `gang` VARCHAR(50) NOT NULL,
            `item` VARCHAR(64) NOT NULL,
            `amount` INT NOT NULL DEFAULT 0,
            PRIMARY KEY (`gang`, `item`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_drug_org` (
            `gang` VARCHAR(50) NOT NULL,
            `xp` INT NOT NULL DEFAULT 0,
            `heat` FLOAT NOT NULL DEFAULT 0,
            `heat_at` BIGINT NOT NULL DEFAULT 0,
            `xp_day` INT NOT NULL DEFAULT 0,
            `xp_day_start` BIGINT NOT NULL DEFAULT 0,
            PRIMARY KEY (`gang`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_drug_jobs` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `gang` VARCHAR(50) NOT NULL,
            `citizenid` VARCHAR(50) NOT NULL,
            `recipe` VARCHAR(40) NOT NULL,
            `batches` INT NOT NULL,
            `out_item` VARCHAR(64) NOT NULL,
            `out_amount` INT NOT NULL,
            `ready_at` BIGINT NOT NULL,
            `state` VARCHAR(12) NOT NULL DEFAULT 'queued',
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_gang_state` (`gang`, `state`)
        )
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_drug_perms` (
            `gang` VARCHAR(50) NOT NULL,
            `perm` VARCHAR(40) NOT NULL,
            `min_grade` INT NOT NULL,
            PRIMARY KEY (`gang`, `perm`)
        )
    ]])
    DM.dbReady = true
end)
