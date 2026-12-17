-- Police duty kit: issued when a 'leo' job is on duty, reclaimed when it is not (any path).
-- Reconciles on every job/duty update (QBCore:Server:OnJobUpdate), on QBCore:Server:SetDuty, on load and every 45s.
-- Only issued gear is taken: weapons / unique items carry info.issued = 'duty'; stackables are tracked in metadata 'dutykit'.

local Items = exports['qb-core']:GetShared('Items')
local ISSUE_REASON = 'qb-policejob:dutykit:issue'
local RECLAIM_REASON = 'qb-policejob:dutykit:reclaim'
local busy = {}

local function Notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary')
end

local function ShouldHaveKit(Player)
    local job = Player.PlayerData.job
    return job and job.type == 'leo' and job.onduty == true
end

local function GetKitState(Player)
    local st = Player.PlayerData.metadata and Player.PlayerData.metadata['dutykit']
    if type(st) ~= 'table' then return { active = false, issued = {} } end
    if type(st.issued) ~= 'table' then st.issued = {} end
    return st
end

local function IsMarked(item)
    return item and type(item.info) == 'table' and item.info.issued == 'duty'
end

local function HasMarked(Player)
    for _, it in pairs(Player.PlayerData.items or {}) do
        if IsMarked(it) then return true end
    end
    return false
end

local function IssueKit(src, Player)
    if not Config.DutyKit or not Config.DutyKit.Enabled then return end
    local state = GetKitState(Player)
    if state.active then return end -- double-issue prevention: kit already on this officer
    local grade = tonumber(Player.PlayerData.job.grade and Player.PlayerData.job.grade.level) or 0
    local issued, failed = {}, {}

    for i = 1, #Config.DutyKit.Items do
        local entry = Config.DutyKit.Items[i]
        local def = Items[entry.item]
        local amount = math.floor(tonumber(entry.amount) or 1)
        if def and amount > 0 and grade >= (tonumber(entry.minGrade) or 0) then
            local skip = false
            if def.unique or entry.weapon then
                -- never stack a second marked copy of a unique item
                for _, it in pairs(Player.PlayerData.items or {}) do
                    if it.name == entry.item and IsMarked(it) then skip = true break end
                end
            end
            if not skip then
                local info = { issued = 'duty' } -- qb-inventory adds serie/quality for weapons itself
                local ok = exports['qb-inventory']:AddItem(src, entry.item, amount, false, info, ISSUE_REASON)
                if ok then
                    issued[entry.item] = (issued[entry.item] or 0) + amount
                else
                    failed[#failed + 1] = def.label or entry.item
                end
            end
        elseif not def then
            print(('[qb-policejob] DutyKit: unknown item "%s" skipped'):format(tostring(entry.item)))
        end
    end

    Player.Functions.SetMetaData('dutykit', { active = true, issued = issued, at = os.time() })
    Notify(src, 'Duty kit issued. Return it when you clock out.', 'success')
    if #failed > 0 then
        Notify(src, 'No room for: ' .. table.concat(failed, ', ') .. '. Free up space and re-clock to be issued the rest.', 'error')
    end
end

local function ReclaimKit(src, Player)
    local state = GetKitState(Player)
    local removed = 0

    -- 1) marked weapons / unique items (by slot); un-equip weapons first so no ghost weapon stays in hand
    local toRemove = {}
    for slot, it in pairs(Player.PlayerData.items or {}) do
        if IsMarked(it) then
            toRemove[#toRemove + 1] = { slot = tonumber(slot) or slot, name = it.name, amount = it.amount or 1, weapon = it.type == 'weapon' }
        end
    end
    for _, r in ipairs(toRemove) do
        if r.weapon then
            TriggerClientEvent('qb-weapons:client:CheckWeapon', src, r.name)
        end
    end
    for _, r in ipairs(toRemove) do
        if exports['qb-inventory']:RemoveItem(src, r.name, r.amount, r.slot, RECLAIM_REASON) then
            removed = removed + 1
            if state.issued[r.name] then state.issued[r.name] = nil end -- accounted for
        end
    end

    -- 2) stackables: remove up to the issued amount, whatever is left of it
    for name, count in pairs(state.issued) do
        local def = Items[name]
        if def and not def.unique and def.type ~= 'weapon' then
            local have = exports['qb-inventory']:GetItemCount(src, name) or 0
            local take = math.min(have, tonumber(count) or 0)
            if take > 0 and exports['qb-inventory']:RemoveItem(src, name, take, false, RECLAIM_REASON) then
                removed = removed + 1
            end
        end
    end

    Player.Functions.SetMetaData('dutykit', { active = false, issued = {} })
    if removed > 0 then Notify(src, 'Duty kit returned to the department.', 'primary') end
end

local function Reconcile(src)
    if busy[src] then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not Player.PlayerData.items then return end
    busy[src] = true
    local ok, err = pcall(function()
        if ShouldHaveKit(Player) then
            IssueKit(src, Player)
        else
            local state = GetKitState(Player)
            if state.active or next(state.issued) ~= nil or HasMarked(Player) then
                ReclaimKit(src, Player)
            end
        end
    end)
    busy[src] = nil
    if not ok then print('[qb-policejob] DutyKit error: ' .. tostring(err)) end
end

-- every duty/job/gang/all update goes through OnJobUpdate (qb-core re-fires it from OnPlayerUpdated); this covers the
-- terminal, radial, /duty, phone/multijob SetJobDuty, setjob and the first update after login
AddEventHandler('QBCore:Server:OnJobUpdate', function(src)
    if not src then return end
    SetTimeout(250, function() Reconcile(src) end)
end)

AddEventHandler('QBCore:Server:SetDuty', function(src)
    if src then Reconcile(src) end
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local src = Player and Player.PlayerData and Player.PlayerData.source
    if src then SetTimeout(3000, function() Reconcile(src) end) end -- inventory is loaded by then
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)

-- safety net for any path that changes duty without firing the events above
CreateThread(function()
    while true do
        Wait(45000)
        for _, Player in pairs(QBCore.Functions.GetQBPlayers()) do
            if Player and Player.PlayerData and Player.PlayerData.source then
                Reconcile(Player.PlayerData.source)
            end
        end
    end
end)
