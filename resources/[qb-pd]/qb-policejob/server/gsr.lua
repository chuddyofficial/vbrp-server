-- Gunshot residue (GSR) test.
-- Every player's client reports when they fire a gun (rate limited, and only accepted if the player actually owns a
-- firearm item). The server stores its OWN timestamp per source; the test never trusts the officer's client about the
-- target's state, and the officer's client never sends the target.

local Items = exports['qb-core']:GetShared('Items')
local lastShot = {}      -- [src] = os.time() of last accepted shot report
local lastReport = {}    -- [src] = GetGameTimer() of last report (rate limit)
local lastUse = {}       -- [src] = GetGameTimer() of last kit use (rate limit)

local function Notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary')
end

local function OwnsFirearm(Player)
    for _, it in pairs(Player.PlayerData.items or {}) do
        local def = it and Items[it.name]
        if def and def.type == 'weapon' and def.ammotype then return true end
    end
    return false
end

RegisterNetEvent('evidence:server:GSRShot', function()
    local src = source
    if not Config.GSR or not Config.GSR.Enabled then return end
    local now = GetGameTimer()
    if lastReport[src] and now - lastReport[src] < (Config.GSR.ReportMinIntervalMs or 1500) then return end
    lastReport[src] = now
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not OwnsFirearm(Player) then return end
    lastShot[src] = os.time()
end)

-- other scripts (sinks, showers, clothing change...) can call exports['qb-policejob']:ClearGSR(src)
exports('ClearGSR', function(src)
    lastShot[src] = nil
end)

local function HasResidue(target)
    local t = lastShot[target]
    if not t then return false end
    return (os.time() - t) <= (Config.GSR.WindowMinutes or 30) * 60
end

local function FindNearest(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local origin = GetEntityCoords(ped)
    local best, bestDist = nil, (Config.GSR.Range or 3.0) + 0.0
    for _, id in ipairs(QBCore.Functions.GetPlayers()) do
        id = tonumber(id)
        if id and id ~= src then
            local tped = GetPlayerPed(id)
            if tped and tped ~= 0 then
                local d = #(GetEntityCoords(tped) - origin)
                if d <= bestDist then best, bestDist = id, d end
            end
        end
    end
    return best
end

QBCore.Functions.CreateUseableItem('gsr_kit', function(source, item)
    local src = source
    if not Config.GSR or not Config.GSR.Enabled then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local job = Player.PlayerData.job
    if job.type ~= 'leo' or not job.onduty then
        Notify(src, Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    local now = GetGameTimer()
    if lastUse[src] and now - lastUse[src] < (Config.GSR.UseCooldownMs or 3000) then return end
    lastUse[src] = now

    local slot = item and item.slot
    local held = slot and Player.PlayerData.items[slot]
    if not held or held.name ~= 'gsr_kit' then
        local found = exports['qb-inventory']:GetItemByName(src, 'gsr_kit')
        if not found then return end
        slot = found.slot
    end

    local target = FindNearest(src)
    if not target then
        Notify(src, Lang:t('error.none_nearby'), 'error')
        return
    end
    local TPlayer = QBCore.Functions.GetPlayer(target)
    if not TPlayer then return end

    if Config.GSR.ConsumeKit then
        if not exports['qb-inventory']:RemoveItem(src, 'gsr_kit', 1, slot, 'qb-policejob:gsr_test') then return end
    end

    local positive = HasResidue(target)
    local ci = TPlayer.PlayerData.charinfo or {}
    local name = ((ci.firstname or '?') .. ' ' .. (ci.lastname or '?'))
    if positive then
        Notify(src, 'GSR test on ' .. name .. ': POSITIVE - recent gunshot residue detected.', 'error')
    else
        Notify(src, 'GSR test on ' .. name .. ': NEGATIVE - no residue detected.', 'success')
    end
    Notify(target, 'An officer took a gunshot residue swab from you.', 'primary')
    TriggerEvent('qb-log:server:CreateLog', 'police', 'GSR Test', positive and 'red' or 'green',
        ('**Officer:** %s (%s)\n**Subject:** %s (%s)\n**Result:** %s'):format(
            GetPlayerName(src), Player.PlayerData.citizenid, name, TPlayer.PlayerData.citizenid, positive and 'POSITIVE' or 'NEGATIVE'))
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    lastShot[src] = nil
end)

AddEventHandler('playerDropped', function()
    local src = source
    lastShot[src], lastReport[src], lastUse[src] = nil, nil, nil
end)
