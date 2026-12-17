Config = {}

-- Grove Street LTD (cdn-fuel station #2, "Grove Street LTD"), counter at -40.94, -1751.7, 28.42
Config.ArenaCenter = vector3(-52.0, -1758.0, 28.3)
Config.ArenaRadius = 110.0 -- leaving this radius while a wave is active cancels the session

-- Ped spawn points around the LTD and the surrounding Grove Street blocks, not just the forecourt
Config.SpawnPoints = {
    vector4(-40.94, -1751.7, 28.42, 320.72), -- at the counter
    vector4(-65.53, -1782.58, 28.3, 45.0),
    vector4(-36.36, -1751.52, 28.3, 220.0),
    vector4(-91.29, -1759.09, 28.2, 90.0),
    vector4(-53.03, -1737.5, 28.2, 160.0),
    vector4(-92.8, -1751.89, 28.2, 300.0),
    vector4(-14.0, -1735.0, 29.8, 250.0),
    vector4(-22.0, -1806.0, 27.0, 30.0),
    vector4(-101.0, -1719.0, 27.4, 130.0),
    vector4(-113.0, -1784.0, 27.0, 70.0),
    vector4(-15.0, -1775.0, 29.4, 180.0),
    vector4(-83.0, -1710.0, 26.6, 200.0),
    vector4(-124.0, -1745.0, 26.8, 340.0),
    vector4(-70.0, -1810.0, 26.5, 110.0),
    vector4(-6.0, -1752.0, 29.6, 270.0),
    vector4(-30.0, -1697.0, 26.4, 20.0),
    vector4(-140.0, -1760.0, 27.2, 90.0),
    vector4(-95.0, -1690.0, 26.0, 150.0),
    vector4(-45.0, -1825.0, 26.4, 240.0),
    vector4(-130.0, -1810.0, 26.6, 300.0),
}

Config.PedModels = {
    `g_m_y_ballaeast_01`,
    `g_m_y_ballaorig_01`,
    `g_m_y_ballasout_01`,
}

-- Each spawned ped rolls one of these at random, so a wave is a mix of different guns
-- rather than everyone carrying the same weapon.
Config.Weapons = {
    `WEAPON_PISTOL`,
    `WEAPON_PISTOL50`,
    `WEAPON_MICROSMG`,
    `WEAPON_SMG`,
    `WEAPON_SAWNOFFSHOTGUN`,
    `WEAPON_PUMPSHOTGUN`,
    `WEAPON_ASSAULTRIFLE`,
}

-- Wave scaling: base ped count + this many extra per wave, capped at MaxPedsPerWave
Config.BasePedsPerWave = 15
Config.ExtraPedsPerWave = 5
Config.MaxPedsPerWave = 120

Config.PedHealth = 200
Config.PedArmor = 25
Config.PedAccuracy = 40 -- percent, increases slightly with wave number
Config.MaxPedAccuracy = 75

-- LSPD backup: fights the Ballas alongside you, their kills count toward the wave clear too.
Config.EnableBackup = false
Config.BaseBackupPerWave = 3
Config.ExtraBackupPerWave = 1
Config.MaxBackupPerWave = 8

Config.BackupPedModels = {
    `s_m_y_cop_01`,
    `s_f_y_cop_01`,
}
Config.BackupWeapon = `WEAPON_PISTOL`
Config.BackupHealth = 200
Config.BackupArmor = 50
Config.BackupAccuracy = 55

Config.RewardPerWave = 100 -- cash, paid on wave clear
Config.MaxPaidWavesPerHour = 12 -- paid waves per player per hour (further waves can still be played, they just pay nothing)
Config.MinWaveSeconds = 20 -- a wave cleared faster than this pays nothing (a wave cannot really be fought that quickly)
Config.RewardMoneyType = 'cash'

-- How long (ms) with zero living Ballas before the next wave auto-starts
Config.NextWaveDelay = 5000

-- Bucket range reserved for this minigame so it never collides with qb-multicharacter's
-- random per-player buckets or any other resource using routing buckets.
Config.BucketRangeStart = 715000
