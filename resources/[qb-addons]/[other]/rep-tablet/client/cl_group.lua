-- Job Center list + crews (groups). The server side (sv_group.lua) is unchanged: same events, same exports.
local inJob = false
local requestCoolDown = false
local isGroupLeader = false
local vpn = false
local groupID = 0
local request = nil

function VpnActive() return vpn end

local function CheckVPN()
    if not PlayerData or not PlayerData.items then return false end
    for _, itemData in pairs(PlayerData.items) do
        if itemData.name == (Config.VpnItem or 'vpn') then return true end
    end
    return false
end

exports('IsGroupLeader', function() return isGroupLeader end)
exports('GetGroupID', function() return groupID end)

-- ---------------------------------------------------------------------------
--  Job Center list for the page
-- ---------------------------------------------------------------------------
function BuildJobList()
    local list = {}
    for key, v in pairs(Config.JobCenter) do
        if vpn or not v.vpn then
            list[#list + 1] = {
                key = key, label = v.label, icon = v.icon, category = v.category or 'trade', order = v.order or 100, blurb = v.blurb or '',
                pay = v.pay or 'mid', payText = v.payText, track = v.track, minLevel = v.minLevel, jobReq = v.jobReq, itemReq = v.itemReq, itemLabel = v.itemLabel,
                steps = v.steps or {}, crew = v.crew == true, mem = v.mem or 1, count = v.count or 0, vpn = v.vpn == true,
                hasGps = v.x ~= nil and v.y ~= nil, x = v.x, y = v.y,
            }
        end
    end
    table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.label < b.label end)
    return list
end

function HasCrewJobs()
    for _, v in pairs(Config.JobCenter) do
        if v.crew == true and (vpn or not v.vpn) then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
--  requests (accept / deny cards on the tablet)
-- ---------------------------------------------------------------------------
local function ReQuest(title, text, icon, color, timeout)
    if request then request:resolve(false) end
    request = promise.new()
    SendNUIMessage({ type = 'request', data = { title = title or 'Tablet', text = text or '', icon = icon or 'fas fa-users', color = color or '#ffb020', timeout = timeout } })
    local result = Citizen.Await(request)
    return result
end
exports('ReQuest', ReQuest)

local function answer(value)
    if request then
        local p = request
        request = nil
        p:resolve(value)
    end
end
RegisterNUICallback('AcceptNotification', function(_, cb) answer(true) cb({}) end)
RegisterNUICallback('DenyNotification', function(_, cb) answer(false) cb({}) end)

-- ---------------------------------------------------------------------------
--  crew state -> page
-- ---------------------------------------------------------------------------
local function normaliseStage(stage)
    local out = {}
    if type(stage) ~= 'table' then return out end
    for _, v in pairs(stage) do
        out[#out + 1] = { id = v.id, name = v.name, isDone = v.isDone == true, count = v.count or 0, max = v.max or 1 }
    end
    table.sort(out, function(a, b) return tostring(a.id or a.name) < tostring(b.id or b.name) end)
    return out
end

function PushCrew()
    if not IsTabletOpen() then return end
    local job = LocalPlayer.state.nghe
    if not job and groupID == 0 then
        SendNUIMessage({ type = 'crew', data = { mode = 'none' } })
        return
    end
    Core.Functions.TriggerCallback('rep-tablet:callback:getGroupsApp', function(mine, data)
        local me = GetPlayerServerId(PlayerId())
        if mine and data then
            local members = {}
            for _, m in ipairs(data.members or {}) do
                members[#members + 1] = { name = m.name, leader = m.player == data.leader, you = m.player == me, vpn = m.vpn == true }
            end
            SendNUIMessage({ type = 'crew', data = {
                mode = data.status and 'working' or 'room', job = data.job, name = data.gName, id = data.id, leader = data.leader == me,
                members = members, stage = normaliseStage(data.stage), max = Config.JobCenter[data.job] and Config.JobCenter[data.job].mem or 4,
            } })
        else
            local groups = {}
            for _, g in pairs(data or {}) do
                if type(g) == 'table' and g.job == job then
                    groups[#groups + 1] = { id = g.id, name = g.gName, users = g.users, busy = g.status == true }
                end
            end
            table.sort(groups, function(a, b) return a.id < b.id end)
            SendNUIMessage({ type = 'crew', data = { mode = 'lobby', job = job, groups = groups, max = Config.JobCenter[job] and Config.JobCenter[job].mem or 4 } })
        end
    end)
end

-- ---------------------------------------------------------------------------
--  page -> crews
-- ---------------------------------------------------------------------------
RegisterNUICallback('crew.refresh', function(_, cb) PushCrew() cb({}) end)

-- take a Job Center job: the lobby for that job opens in Crews
RegisterNUICallback('crew.signin', function(data, cb)
    local key = type(data) == 'table' and data.key
    local def = key and Config.JobCenter[key]
    if not def or not def.crew or (def.vpn and not vpn) then return cb({ ok = false }) end
    LocalPlayer.state:set('nghe', key, false)
    PushCrew()
    cb({ ok = true })
end)

RegisterNUICallback('crew.create', function(_, cb)
    TriggerServerEvent('rep-tablet:server:createJobGroup', vpn, LocalPlayer.state.nghe)
    isGroupLeader = true
    cb({})
end)

RegisterNUICallback('crew.join', function(data, cb)
    if requestCoolDown then
        Core.Functions.Notify('Wait a moment before asking again.', 'error')
        return cb({})
    end
    requestCoolDown = true
    Core.Functions.Notify('Request sent.', 'success')
    TriggerServerEvent('rep-tablet:server:requestJoinGroup', { id = data and data.id })
    SetTimeout(5000, function() requestCoolDown = false end)
    cb({})
end)

RegisterNUICallback('crew.leave', function(_, cb)
    cb({})
    local ok = ReQuest('Crews', 'Leave the crew?', 'fas fa-right-from-bracket')
    if ok then
        isGroupLeader = false
        TriggerServerEvent('rep-tablet:server:LeaveGroup', groupID)
    end
end)

RegisterNUICallback('crew.disband', function(_, cb)
    cb({})
    local ok = ReQuest('Crews', 'Disband the crew?', 'fas fa-users-slash')
    if ok then
        isGroupLeader = false
        TriggerServerEvent('rep-tablet:server:DisbandGroup', groupID)
    end
end)

RegisterNUICallback('crew.ready', function(_, cb)
    cb({})
    if groupID == 0 then return end
    local ok = ReQuest('Start the job', 'Begin this job with your crew?', 'fas fa-briefcase')
    if ok then
        local def = Config.JobCenter[LocalPlayer.state.nghe]
        if def and def.startEvent then TriggerEvent(def.startEvent) end
        TriggerEvent('rep-tablet:client:readyforjob')
    else
        SendNUIMessage({ type = 'cancelReady' })
    end
end)

RegisterNUICallback('crew.checkout', function(_, cb)
    if groupID ~= 0 or inJob then
        TriggerServerEvent('rep-tablet:server:checkout', groupID)
    end
    LocalPlayer.state:set('nghe', nil, false)
    if groupID == 0 then TriggerEvent('rep-tablet:client:checkout') end
    PushCrew()
    cb({})
end)

-- ---------------------------------------------------------------------------
--  events from the server (same names as always)
-- ---------------------------------------------------------------------------
RegisterNetEvent('rep-tablet:client:closeAllNotification', function()
    SendNUIMessage({ type = 'closeRequest' })
end)

RegisterNetEvent('rep-tablet:client:RefreshGroupsApp', function(reset)
    if reset then inJob = false end
    if inJob and not reset then return end
    PushCrew()
end)

RegisterNetEvent('rep-tablet:client:signIn', function(key)
    LocalPlayer.state:set('nghe', key, false)
    PushCrew()
end)

RegisterNetEvent('rep-tablet:client:signOff', function()
    if groupID ~= 0 or inJob then
        TriggerServerEvent('rep-tablet:server:checkout', groupID)
    end
    LocalPlayer.state:set('nghe', nil, false)
    if groupID == 0 then TriggerEvent('rep-tablet:client:checkout') end
    PushCrew()
end)

RegisterNetEvent('rep-tablet:client:AddGroupStage', function(data)
    inJob = data and data.status == true
    PushCrew()
end)

RegisterNetEvent('rep-tablet:client:UpdateGroupId', function(id)
    groupID = id
    if id == 0 then isGroupLeader = false end
end)

RegisterNetEvent('rep-tablet:client:requestJoinGroup', function(target)
    local ok = ReQuest('Crews', ('%s wants to join your crew.'):format(target), 'fas fa-user-plus')
    TriggerServerEvent('rep-tablet:client:requestJoin', target, ok == true)
end)

RegisterNetEvent('rep-tablet:client:notReady', function()
    SendNUIMessage({ type = 'cancelReady' })
end)

RegisterNetEvent('rep-tablet:client:updateGroupJob', function(data)
    if type(data) ~= 'table' then return end
    -- only the live counters change; the rest of the list stays as configured here
    for key, v in pairs(data) do
        if Config.JobCenter[key] and type(v) == 'table' then Config.JobCenter[key].count = v.count or 0 end
    end
    if IsTabletOpen() then SendNUIMessage({ type = 'jobs', data = BuildJobList() }) end
end)

RegisterNetEvent('rep-tablet:client:Join', function(id)
    groupID = id
    TriggerServerEvent('rep-tablet:server:Join', id, vpn)
end)

RegisterNetEvent('rep-tablet:client:request', function(title, text, icon, color, timeout)
    ReQuest(title, text, icon, color, timeout)
end)

RegisterNetEvent('rep-tablet:client:checkout', function() end)
RegisterNetEvent('rep-tablet:client:JoinSuccess', function() end)

-- ---------------------------------------------------------------------------
--  VPN state
-- ---------------------------------------------------------------------------
RegisterNetEvent('QBCore:Player:SetPlayerData', function(val)
    PlayerData = val
    Wait(100)
    local result = CheckVPN()
    if vpn ~= result then
        vpn = result
        TriggerServerEvent('rep-tablet:server:updateVPN', result)
        if IsTabletOpen() then SendNUIMessage({ type = 'jobs', data = BuildJobList() }) end
    end
end)

AddEventHandler('onResourceStart', function(resource)
    if GetCurrentResourceName() == resource then
        PlayerData = Core.Functions.GetPlayerData()
        vpn = CheckVPN()
        LocalPlayer.state.nghe = nil
    end
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    Wait(5000)
    PlayerData = Core.Functions.GetPlayerData()
    vpn = CheckVPN()
end)
