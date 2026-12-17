while GetResourceState('oxmysql') ~= 'started' do Wait(0) end

CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `drugcreator_growzones` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `x` FLOAT NOT NULL,
            `y` FLOAT NOT NULL,
            `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `drugcreator_growzone_slots` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `zone_id` INT NOT NULL,
            `slot_index` INT NOT NULL,
            `state` VARCHAR(20) NOT NULL DEFAULT 'empty',
            `planted_at` BIGINT DEFAULT NULL,
            `ready_at` BIGINT DEFAULT NULL,
            PRIMARY KEY (`id`),
            UNIQUE KEY `zone_slot` (`zone_id`, `slot_index`),
            CONSTRAINT `fk_drugcreator_slot_zone` FOREIGN KEY (`zone_id`) REFERENCES `drugcreator_growzones` (`id`) ON DELETE CASCADE
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `drugcreator_labs` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `x` FLOAT NOT NULL,
            `y` FLOAT NOT NULL,
            `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `drug_type` VARCHAR(30) NOT NULL DEFAULT 'joint',
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        )
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `drugcreator_recipes` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `lab_id` INT NOT NULL,
            `item_name` VARCHAR(50) NOT NULL,
            `strain_name` VARCHAR(100) NOT NULL,
            `effect_preset` VARCHAR(50) DEFAULT NULL,
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `lab_recipe` (`lab_id`),
            CONSTRAINT `fk_drugcreator_recipe_lab` FOREIGN KEY (`lab_id`) REFERENCES `drugcreator_labs` (`id`) ON DELETE CASCADE
        )
    ]])

    -- Upgrade path for installs that had the table before drug_type/effect_preset existed.
    pcall(function() MySQL.query.await("ALTER TABLE drugcreator_labs ADD COLUMN drug_type VARCHAR(30) NOT NULL DEFAULT 'joint'") end)
    pcall(function() MySQL.query.await("ALTER TABLE drugcreator_recipes ADD COLUMN effect_preset VARCHAR(50) DEFAULT NULL") end)

    TriggerEvent('vbrp-drugcreator:server:dbReady')
end)
