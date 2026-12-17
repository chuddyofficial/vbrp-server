CREATE TABLE IF NOT EXISTS `gang_turfs` (
    `name` VARCHAR(50) NOT NULL,
    `owner` VARCHAR(50) NOT NULL DEFAULT 'none',
    PRIMARY KEY (`name`)
);
