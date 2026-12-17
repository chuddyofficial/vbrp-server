-- vbrp-careers: the resource also runs this itself at start (CREATE TABLE IF NOT EXISTS).
CREATE TABLE IF NOT EXISTS `vbrp_career_progress` (
    `citizenid`  VARCHAR(50) NOT NULL,
    `career`     VARCHAR(50) NOT NULL,
    `xp`         INT NOT NULL DEFAULT 0,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`citizenid`, `career`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
