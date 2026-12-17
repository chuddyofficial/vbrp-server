-- vbrp-shop tables (also created automatically on resource start)
CREATE TABLE IF NOT EXISTS `vbrp_shop_products` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `sku` VARCHAR(64) NOT NULL,
  `kind` VARCHAR(16) NOT NULL DEFAULT 'item',
  `name` VARCHAR(100) NOT NULL,
  `description` VARCHAR(600) NOT NULL DEFAULT '',
  `category` VARCHAR(24) NOT NULL DEFAULT 'items',
  `rarity` VARCHAR(16) NOT NULL DEFAULT 'common',
  `price` INT NOT NULL DEFAULT 0,
  `price_cash` INT NULL,
  `image` VARCHAR(64) NULL,
  `payload` LONGTEXT NULL,
  `req_level` INT NOT NULL DEFAULT 0,
  `req_track` VARCHAR(24) NULL,
  `req_rep` INT NOT NULL DEFAULT 0,
  `stock` INT NULL,
  `per_player_limit` INT NULL,
  `active` TINYINT(1) NOT NULL DEFAULT 1,
  `featured` TINYINT(1) NOT NULL DEFAULT 0,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_sku` (`sku`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_shop_promos` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `code` VARCHAR(32) NULL,
  `title` VARCHAR(100) NOT NULL,
  `discount_pct` INT NOT NULL DEFAULT 0,
  `product_id` INT NULL,
  `category` VARCHAR(24) NULL,
  `starts_at` DATETIME NULL,
  `ends_at` DATETIME NULL,
  `active` TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (`id`),
  KEY `idx_code` (`code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `vbrp_shop_purchases` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `citizenid` VARCHAR(50) NOT NULL,
  `product_id` INT NOT NULL,
  `sku` VARCHAR(64) NOT NULL,
  `qty` INT NOT NULL DEFAULT 1,
  `unit_price` INT NOT NULL DEFAULT 0,
  `total` INT NOT NULL DEFAULT 0,
  `promo_id` INT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'completed',
  `currency` VARCHAR(8) NOT NULL DEFAULT 'coins',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_cid` (`citizenid`),
  KEY `idx_prod` (`product_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
-- Upgrade for tables created by an older build:
-- ALTER TABLE `vbrp_shop_purchases` ADD COLUMN `currency` VARCHAR(8) NOT NULL DEFAULT 'coins';
