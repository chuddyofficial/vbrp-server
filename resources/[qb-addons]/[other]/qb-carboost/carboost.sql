CREATE TABLE IF NOT EXISTS `carboost_plates` (
    `citizenid` VARCHAR(50) NOT NULL,
    `plate` VARCHAR(15) NOT NULL,
    `boosted_at` INT NOT NULL,
    PRIMARY KEY (`citizenid`, `plate`)
);
