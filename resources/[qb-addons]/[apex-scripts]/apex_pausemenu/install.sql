-- ============================================================
--  apex_pausemenu — Advanced Pause Menu
--  Database table (oxmysql).
--
--  This import is OPTIONAL: the resource auto-creates the table on
--  first start (see server/server.lua loadAll). Run it manually only
--  if your DB user cannot CREATE TABLE at runtime.
--
--  One row per collection (id = 'rules' | 'pages' | 'keybinds' |
--  'announcements'); `data` holds the JSON array. Rows are seeded from
--  Config.defaults on first boot and upserted on every admin save.
-- ============================================================

CREATE TABLE IF NOT EXISTS `apex_pausemenu_data` (
    `id`   VARCHAR(32) NOT NULL,
    `data` LONGTEXT    NOT NULL,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
