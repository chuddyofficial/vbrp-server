-- ═══════════════════════════════════════════
--  JOB INTEGRATION
-- ═══════════════════════════════════════════
local QBCore = exports['qb-core']:GetCoreObject()

local repairPay = {} -- [citizenid] = { t = windowStartMs, total = n }

local function now()
    return GetGameTimer()
end

local function playerInGroup(Player, group)
    if not Player then return false end
    return Config.JobMatches(group, Player.PlayerData.job)
end

function Jobs_IsFire(Player) return playerInGroup(Player, "Fire") end
function Jobs_IsPolice(Player) return playerInGroup(Player, "Police") end
function Jobs_IsEMS(Player) return playerInGroup(Player, "EMS") end

-- Fire job and (when Config.FireRequiresOnDuty) clocked in.
function Jobs_IsFireOnDuty(Player)
    if not Jobs_IsFire(Player) then return false end
    if Config.FireRequiresOnDuty and Player.PlayerData.job.onduty == false then return false end
    return true
end

-- Dead / last-stand / cuffed players must not be able to run hydrant actions through a spoofed event.
function Jobs_IsIncapacitated(Player)
    local meta = Player and Player.PlayerData.metadata or {}
    return (meta.isdead or meta.inlaststand or meta.ishandcuffed) and true or false
end

-- Shared gate for the fire-only actions: rate limit, player, job, proximity, coordinates.
-- Returns Player, hydrant or nil (after telling the player why).
local function fireGate(src, coords, enabled)
    if not Validation_CheckRateLimit(src) then return nil end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end

    if not enabled or not Jobs_IsFireOnDuty(Player) then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('fireOnly'), "error")
        return nil
    end
    if Jobs_IsIncapacitated(Player) then return nil end

    if not Validation_IsNearHydrant(src, coords, Config.MaxDistance + 1.0) then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('tooFar'), "error")
        return nil
    end

    local hydrant = State_Get(coords)
    if not hydrant then return nil end
    return Player, hydrant
end

RegisterNetEvent('cs-hydrant:server:lock', function(coords)
    local src = source
    local Player, hydrant = fireGate(src, coords, Config.FireCanLock)
    if not Player then return end

    -- locking a Burst hydrant used to overwrite the burst and hide the damage
    if hydrant.state == HydrantState.Locked or hydrant.state == HydrantState.Burst then return end

    State_Patch(hydrant, { state = HydrantState.Locked, lockedBy = Player.PlayerData.citizenid, openedBy = false, openedAt = false })
    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('locked'), "success")
    Log_PlayerAction('lock', "Hydrant Locked", src, hydrant.coords)
end)

RegisterNetEvent('cs-hydrant:server:unlock', function(coords)
    local src = source
    local Player, hydrant = fireGate(src, coords, Config.FireCanLock)
    if not Player then return end

    -- unlocking a hydrant that is not locked used to reset it to Closed, which "repaired" bursts for free
    if hydrant.state ~= HydrantState.Locked then return end

    State_Patch(hydrant, { state = HydrantState.Closed, lockedBy = false })
    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('unlocked'), "success")
    Log_PlayerAction('lock', "Hydrant Unlocked", src, hydrant.coords)
end)

-- ═══════════════════════════════════════════
--  REPAIR
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:server:requestRepair', function(coords)
    local src = source
    local Player, hydrant = fireGate(src, coords, Config.FireCanRepair)
    if not Player then return end

    if hydrant.state ~= HydrantState.Burst and hydrant.state ~= HydrantState.Jammed then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('nothingToRepair'), "error")
        return
    end

    local nonce = Validation_IssueNonce(src, "repair", hydrant.coords, Config.RepairTime)
    TriggerClientEvent('cs-hydrant:client:startRepair', src, hydrant.coords, nonce)
end)

-- Bounded repair payout (see Config.Repair). Returns the amount paid (0 if none).
-- repairPay is keyed by citizenid and deliberately survives a relog (no reset-by-reconnecting).
local function payRepair(Player, hydrant)
    local cfg = Config.Repair
    if not cfg or not cfg.Enabled then return 0 end

    local cid = Player.PlayerData.citizenid
    local nowMs = now()

    if hydrant.brokenBy and hydrant.brokenBy == cid then return 0 end -- no paying yourself for your own damage
    if not hydrant.brokenAt or (nowMs - hydrant.brokenAt) < cfg.MinBrokenAgeMs then return 0 end
    if hydrant.lastRepairPayAt and (nowMs - hydrant.lastRepairPayAt) < cfg.HydrantCooldownMs then return 0 end

    local window = repairPay[cid]
    if not window or (nowMs - window.t) > 3600000 then
        window = { t = nowMs, total = 0 }
        repairPay[cid] = window
    end

    local amount = math.random(math.min(cfg.PayoutMin, cfg.PayoutMax), math.max(cfg.PayoutMin, cfg.PayoutMax))
    amount = math.min(amount, cfg.MaxPerHour - window.total)
    if amount <= 0 then return 0 end

    window.total = window.total + amount
    hydrant.lastRepairPayAt = nowMs
    Player.Functions.AddMoney(cfg.Account or "bank", amount, "cs-hydrant-repair")
    return amount
end

RegisterNetEvent('cs-hydrant:server:completeRepair', function(coords, nonce)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "repair")
    if not ok then return end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not Jobs_IsFireOnDuty(Player) or Jobs_IsIncapacitated(Player) then return end

    local hydrant = State_Get(entry.coords)
    if not hydrant then return end
    if not Validation_IsNearHydrant(src, hydrant.coords, Config.MaxDistance + 3.0) then return end
    if hydrant.state ~= HydrantState.Burst and hydrant.state ~= HydrantState.Jammed then return end

    -- pay first: it reads brokenAt / brokenBy, which the state change below may reset
    local paid = payRepair(Player, hydrant)

    State_Patch(hydrant, { state = HydrantState.Closed, quality = Config.Quality.Max, openedBy = false, openedAt = false })
    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('repaired'), "success")
    if paid > 0 then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('repairPaid', paid), "success")
    end
    Log_PlayerAction('repair', "Hydrant Repaired", src, hydrant.coords, { { name = "Paid", value = ("$%d"):format(paid), inline = true } })
end)

-- ═══════════════════════════════════════════
--  FLUSH
-- ═══════════════════════════════════════════

RegisterNetEvent('cs-hydrant:server:requestFlush', function(coords)
    local src = source
    local Player, hydrant = fireGate(src, coords, Config.FireCanFlush)
    if not Player then return end

    -- flushing used to work on any state, so it doubled as a free un-burst / un-lock / un-freeze
    if hydrant.state ~= HydrantState.Contaminated then
        TriggerClientEvent('cs-hydrant:client:notify', src, Loc('nothingToFlush'), "error")
        return
    end

    local nonce = Validation_IssueNonce(src, "flush", hydrant.coords, Config.FlushTime)
    TriggerClientEvent('cs-hydrant:client:startFlush', src, hydrant.coords, nonce)
end)

RegisterNetEvent('cs-hydrant:server:completeFlush', function(coords, nonce)
    local src = source
    if not Validation_CheckRateLimit(src) then return end

    local ok, entry = Validation_RedeemNonce(src, nonce, "flush")
    if not ok then return end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not Jobs_IsFireOnDuty(Player) or Jobs_IsIncapacitated(Player) then return end

    local hydrant = State_Get(entry.coords)
    if not hydrant then return end
    if not Validation_IsNearHydrant(src, hydrant.coords, Config.MaxDistance + 3.0) then return end
    if hydrant.state ~= HydrantState.Contaminated then return end

    State_Patch(hydrant, { quality = Config.Quality.Max, state = HydrantState.Closed, openedBy = false, openedAt = false })
    TriggerClientEvent('cs-hydrant:client:notify', src, Loc('flushed'), "success")
    Log_PlayerAction('contamination', "Hydrant Flushed", src, hydrant.coords)
end)

-- ═══════════════════════════════════════════
--  OVERLAY
-- ═══════════════════════════════════════════

QBCore.Functions.CreateCallback('cs-hydrant:server:getHydrantOverlay', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or not (Jobs_IsFire(Player) or Jobs_IsPolice(Player)) then
        cb({})
        return
    end

    local overlay = {}
    for _, hydrant in pairs(State_GetAll()) do
        if hydrant.state ~= HydrantState.Closed then
            overlay[#overlay + 1] = { coords = hydrant.coords, state = hydrant.state }
        end
    end
    cb(overlay)
end)
