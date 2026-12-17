-- OPTIONAL. vbrp-gangmenu works with the four existing grades (0 Recruit, 1 Enforcer, 2 Shot Caller, 3 Boss) and with
-- any grades you add to QBCore.Shared.Gangs; nothing in the resource is hard-coded to four.
--
-- If you want a five-rank ladder, replace the `grades` table of a gang in qb-core/shared/gangs.lua with this one.
-- Existing members keep their numeric grade, so BEFORE pasting, move anyone on grade 3 (Boss) to the new Boss grade 4:
--   UPDATE players SET gang = JSON_SET(gang, '$.grade.level', 4, '$.grade.name', 'Boss', '$.grade.isboss', true, '$.isboss', true)
--   WHERE JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = '<gang>' AND JSON_EXTRACT(gang, '$.grade.level') = 3;
-- (online players pick it up after a relog). Then the permission defaults in config.lua apply by level:
-- grade 3 inherits the entry of level 2 (Config.DefaultRankPermissions uses "highest level <= grade"), so adjust in the menu.

grades = {
    ['0'] = { name = 'Recruit' },
    ['1'] = { name = 'Enforcer' },
    ['2'] = { name = 'Shot Caller' },
    ['3'] = { name = 'Underboss' },
    ['4'] = { name = 'Boss', isboss = true },
},
