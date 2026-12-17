-- Auto badge numbers + live training/partner unit tags for on-duty LEO.
--
-- Badge numbers ("PD-142") are permanent per-citizen and stored in ps-mdt's
-- mdt_profiles.badge_number column (already existed, was unused/unpopulated).
-- Unit tags ("PD-U1") are a live, session-only pairing indicator shown while
-- two officers are grouped as a training pair or a manual partner ride; they
-- are not persisted and free up automatically when the pairing ends.

local FTO_GRADE = 5
local MIN_TRAINEE_GRADE = 0
local MAX_TRAINEE_GRADE = 4
local MIN_PARTNER_GRADE = 2

-- citizenid -> { unitNumber = n, kind = 'training'|'partner', partnerCitizenId = ... }
local ActiveUnits = {}
local nextUnitNumber = 1
local freedUnitNumbers = {}

local function allocateUnitNumber()
    if #freedUnitNumbers > 0 then
        return table.remove(freedUnitNumbers)
    end
    local n = nextUnitNumber
    nextUnitNumber += 1
    return n
end

local function freeUnitNumber(n)
    freedUnitNumbers[#freedUnitNumbers + 1] = n
end

local function getOnDutyLeoPlayers()
    local list = {}
    for _, Player in pairs(QBCore.Functions.GetQBPlayers()) do
        if Player and Player.PlayerData.job.type == 'leo' and Player.PlayerData.job.onduty then
            list[#list + 1] = Player
        end
    end
    return list
end

local function isPersistentBadgeMissing(citizenid)
    local row = MySQL.single.await('SELECT badge_number FROM mdt_profiles WHERE citizenid = ?', { citizenid })
    return not row or not row.badge_number
end

local function nextBadgeNumber()
    local highest = MySQL.scalar.await(
        "SELECT MAX(CAST(SUBSTRING_INDEX(badge_number, '-', -1) AS UNSIGNED)) FROM mdt_profiles WHERE badge_number LIKE 'PD-%'")
    return 'PD-' .. tostring((tonumber(highest) or 0) + 1)
end

--- Ensures this officer has a permanent badge number, assigning one the first
--- time they're ever seen on-duty. Never overwrites an existing badge. Retries
--- a few times on a badge-number collision (two officers going on-duty in the
--- same instant) - harmless if migrations/badge_number_unique.sql hasn't been
--- run yet, since a plain (non-unique) key just means the retry never triggers.
local function ensureBadgeNumber(Player)
    local citizenid = Player.PlayerData.citizenid
    if not isPersistentBadgeMissing(citizenid) then return end

    local fullname = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname

    local badge
    for attempt = 1, 5 do
        badge = nextBadgeNumber()
        -- ps-mdt's EnsureProfileData is a bare global inside that resource's own
        -- scope (not exported), so write mdt_profiles directly here.
        local ok = pcall(function()
            MySQL.insert.await(
                'INSERT INTO mdt_profiles (citizenid, fullname, badge_number, rank, department) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE badge_number = COALESCE(badge_number, VALUES(badge_number)), fullname = VALUES(fullname), rank = VALUES(rank), department = VALUES(department)',
                { citizenid, fullname, badge, Player.PlayerData.job.grade.name, Player.PlayerData.job.name })
        end)
        if ok then break end
        -- Duplicate badge_number (unique key present + race) - loop and try the next number.
    end

    -- Mirror onto qb-core metadata so client-side code can read it without a DB
    -- round trip, and so it survives even if ps-mdt isn't installed.
    Player.Functions.SetMetaData('badgeNumber', badge)

    -- The call sign is no longer auto-filled with the badge number ("PD-142"): officers pick a NATO call sign
    -- (Alpha ... Zulu) from the dropdown on the MDT dashboard. The badge number stays separate.
end

local function pushUnitTag(Player, unitNumber, kind)
    local citizenid = Player.PlayerData.citizenid
    ActiveUnits[citizenid] = { unitNumber = unitNumber, kind = kind }
    Player.Functions.SetMetaData('unitTag', 'PD-U' .. tostring(unitNumber))
    TriggerClientEvent('qb-policejob:client:unitTagUpdated', Player.PlayerData.source, 'PD-U' .. tostring(unitNumber), kind)
end

local function clearUnitTag(Player)
    local citizenid = Player.PlayerData.citizenid
    local active = ActiveUnits[citizenid]
    if not active then return end
    ActiveUnits[citizenid] = nil
    Player.Functions.SetMetaData('unitTag', nil)
    TriggerClientEvent('qb-policejob:client:unitTagUpdated', Player.PlayerData.source, nil, nil)
end

--- Scans all on-duty LEO and pairs any (grade 0-4) trainee with an on-duty FTO
--- (grade 5) that isn't already paired, tagging both PD-U#. Called whenever
--- duty status changes for any LEO.
local function recalculateTrainingPairs()
    local onDuty = getOnDutyLeoPlayers()
    local trainees, ftos = {}, {}

    for _, Player in ipairs(onDuty) do
        -- Don't disturb an existing manual partner ride.
        local active = ActiveUnits[Player.PlayerData.citizenid]
        if active and active.kind == 'partner' then goto continue end

        local grade = Player.PlayerData.job.grade.level
        if grade >= MIN_TRAINEE_GRADE and grade <= MAX_TRAINEE_GRADE then
            trainees[#trainees + 1] = Player
        elseif grade == FTO_GRADE then
            ftos[#ftos + 1] = Player
        end
        ::continue::
    end

    -- Unpair anyone whose training partner is no longer eligible/on-duty.
    for citizenid, active in pairs(ActiveUnits) do
        if active.kind == 'training' then
            local stillOnDuty = false
            for _, Player in ipairs(onDuty) do
                if Player.PlayerData.citizenid == citizenid then stillOnDuty = true break end
            end
            if not stillOnDuty then
                freeUnitNumber(active.unitNumber)
                ActiveUnits[citizenid] = nil
            end
        end
    end

    -- Pair up remaining unpaired trainees with an available FTO.
    for _, fto in ipairs(ftos) do
        if not ActiveUnits[fto.PlayerData.citizenid] then
            for _, trainee in ipairs(trainees) do
                if not ActiveUnits[trainee.PlayerData.citizenid] then
                    local unitNumber = allocateUnitNumber()
                    pushUnitTag(fto, unitNumber, 'training')
                    pushUnitTag(trainee, unitNumber, 'training')
                    break
                end
            end
        end
    end

    -- Clean up training tags left on players who no longer have a live partner
    -- (e.g. their FTO/trainee went off-duty and no replacement was found).
    for _, Player in ipairs(onDuty) do
        local active = ActiveUnits[Player.PlayerData.citizenid]
        if active and active.kind == 'training' then
            local partnerStillPresent = false
            for _, other in ipairs(onDuty) do
                local otherActive = ActiveUnits[other.PlayerData.citizenid]
                if otherActive and otherActive.kind == 'training' and otherActive.unitNumber == active.unitNumber and other.PlayerData.citizenid ~= Player.PlayerData.citizenid then
                    partnerStillPresent = true
                    break
                end
            end
            if not partnerStillPresent then
                freeUnitNumber(active.unitNumber)
                clearUnitTag(Player)
            end
        end
    end
end

AddEventHandler('QBCore:Server:SetDuty', function(_, _)
    -- Deliberately no direct handling here: qb-core fires this before updating
    -- PlayerData, so a short delay ensures job.onduty reflects the new state.
    SetTimeout(250, function()
        local anyLeoChanged = false
        for _, Player in pairs(QBCore.Functions.GetQBPlayers()) do
            if Player.PlayerData.job.type == 'leo' then anyLeoChanged = true end
        end
        if anyLeoChanged then recalculateTrainingPairs() end
    end)
end)

AddEventHandler('QBCore:Server:OnJobUpdate', function(source, job)
    if job.type ~= 'leo' then return end
    local Player = QBCore.Functions.GetPlayer(source)
    if Player and job.onduty then
        ensureBadgeNumber(Player)
    end
    recalculateTrainingPairs()
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return end
    local active = ActiveUnits[Player.PlayerData.citizenid]
    if active then
        freeUnitNumber(active.unitNumber)
        ActiveUnits[Player.PlayerData.citizenid] = nil
    end
    recalculateTrainingPairs()
end)

-- Manual partner ride: two officers, both grade >= MIN_PARTNER_GRADE, both
-- on-duty, neither already in a unit. Started/ended from the client (e.g. a
-- ox_target or MDT action) via these events.
RegisterNetEvent('qb-policejob:server:startPartnerRide', function(targetId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local Target = QBCore.Functions.GetPlayer(tonumber(targetId))
    if not Player or not Target then return end

    if Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.on_duty_police_only'), 'error')
        return
    end
    if Target.PlayerData.job.type ~= 'leo' or not Target.PlayerData.job.onduty then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.partner_not_onduty'), 'error')
        return
    end
    if Player.PlayerData.job.grade.level < MIN_PARTNER_GRADE or Target.PlayerData.job.grade.level < MIN_PARTNER_GRADE then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.partner_rank'), 'error')
        return
    end
    if ActiveUnits[Player.PlayerData.citizenid] or ActiveUnits[Target.PlayerData.citizenid] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.already_in_unit'), 'error')
        return
    end

    local unitNumber = allocateUnitNumber()
    pushUnitTag(Player, unitNumber, 'partner')
    pushUnitTag(Target, unitNumber, 'partner')
    TriggerClientEvent('QBCore:Notify', src, Lang:t('success.partner_ride_started'), 'success')
    TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('success.partner_ride_started'), 'success')
end)

RegisterNetEvent('qb-policejob:server:endPartnerRide', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local active = ActiveUnits[Player.PlayerData.citizenid]
    if not active or active.kind ~= 'partner' then return end

    -- Find and release the partner too.
    for citizenid, other in pairs(ActiveUnits) do
        if other.kind == 'partner' and other.unitNumber == active.unitNumber and citizenid ~= Player.PlayerData.citizenid then
            local OtherPlayer = QBCore.Functions.GetPlayerByCitizenId(citizenid)
            if OtherPlayer then clearUnitTag(OtherPlayer) end
        end
    end

    freeUnitNumber(active.unitNumber)
    clearUnitTag(Player)
    recalculateTrainingPairs()
end)

QBCore.Functions.CreateCallback('qb-policejob:server:getOnDutyLeoForPartner', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb({}) end
    local list = {}
    for _, other in ipairs(getOnDutyLeoPlayers()) do
        if other.PlayerData.citizenid ~= Player.PlayerData.citizenid and not ActiveUnits[other.PlayerData.citizenid] then
            list[#list + 1] = {
                source = other.PlayerData.source,
                name = other.PlayerData.charinfo.firstname .. ' ' .. other.PlayerData.charinfo.lastname,
                callsign = other.PlayerData.metadata.callsign or 'N/A',
            }
        end
    end
    cb(list)
end)
