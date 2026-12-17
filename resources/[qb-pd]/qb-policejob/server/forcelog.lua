local sharedWeapons = exports['qb-core']:GetShared('Weapons')

-- Rate-limit per officer so drawing/holstering repeatedly doesn't spam records.
local lastLogged = {}
local LOG_COOLDOWN_MS = 30000

RegisterNetEvent('qb-policejob:server:logWeaponDraw', function(weaponHash)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then return end

    local now = GetGameTimer()
    if lastLogged[src] and (now - lastLogged[src]) < LOG_COOLDOWN_MS then return end
    lastLogged[src] = now

    local weaponInfo = sharedWeapons[weaponHash]
    local weaponLabel = weaponInfo and weaponInfo.label or ('Unknown (%s)'):format(tostring(weaponHash))
    local officerName = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    local callsign = Player.PlayerData.metadata.callsign or 'N/A'

    MySQL.insert(
        'INSERT INTO mdt_reports (title, type, contentplaintext, author, authorplaintext) VALUES (?, ?, ?, ?, ?)',
        { 'Use of Force - Weapon Drawn (Auto-Logged)', 'Incident Report',
          ('%s (%s) drew %s while on duty. This is an automatic draft entry - edit with full incident details.'):format(officerName, callsign, weaponLabel),
          Player.PlayerData.citizenid, officerName })
end)
