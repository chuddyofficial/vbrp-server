-- vbrp-lockpick client
-- exports['vbrp-lockpick']:Start(tier, cb [, opts])   async, cb(success, reason)
-- exports['vbrp-lockpick']:StartAsync(tier [, opts])  blocking (call inside a thread), returns success, reason
-- exports['vbrp-lockpick']:IsActive()
-- opts (optional): { durability = 1.0 multiplier, time = seconds override, label = 'text', token = serverToken }

local active = false
local nuiResult = nil     -- set by the NUI 'done' callback
local reqCounter = 0
local pending = {}        -- [reqId] = { done = false, data... }

local function dbg(...)
    if Config.Debug then print('[vbrp-lockpick]', ...) end
end

local function releaseFocus()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'stop' })
end

RegisterNetEvent('vbrp-lockpick:cl:token', function(reqId, token, why, tier)
    local p = pending[reqId]
    if p then p.done, p.token, p.why, p.tier = true, token, why, tier end
end)

RegisterNetEvent('vbrp-lockpick:cl:endresult', function(reqId, ok, why)
    local p = pending[reqId]
    if p then p.done, p.ok, p.why = true, ok, why end
end)

local function serverCall(eventName, ...)
    reqCounter = reqCounter + 1
    local id = reqCounter
    pending[id] = { done = false }
    TriggerServerEvent(eventName, id, ...)
    local waited = 0
    while not pending[id].done and waited < 5000 do
        Wait(25)
        waited = waited + 25
    end
    local res = pending[id]
    pending[id] = nil
    return res
end

RegisterNUICallback('done', function(data, cb)
    cb('ok')
    if nuiResult == nil then
        nuiResult = {
            success = data and data.success == true,
            reason = data and tostring(data.reason or '') or '',
        }
    end
end)

local function StartAsync(tier, opts)
    if active then return false, 'busy' end
    tier = type(tier) == 'string' and tier:lower() or Config.DefaultTier
    local cfg = Config.Tiers[tier]
    if not cfg then
        tier = Config.DefaultTier
        cfg = Config.Tiers[tier]
    end
    opts = type(opts) == 'table' and opts or {}

    local ped = PlayerPedId()
    if IsEntityDead(ped) then return false, 'dead' end

    active = true
    nuiResult = nil

    -- 1. ask the server for a one-time token (unless the caller's server code already issued one)
    local token = opts.token
    if not token then
        local res = serverCall('vbrp-lockpick:sv:begin', tier)
        if not res.done or not res.token then
            active = false
            dbg('begin refused', res.why)
            return false, res.why or 'no_token'
        end
        token = res.token
        tier = res.tier or tier
        cfg = Config.Tiers[tier] or cfg
    end

    -- 2. run the minigame
    local dur = tonumber(opts.durability) or 1.0
    local timeLimit = tonumber(opts.time)
    if timeLimit == nil then timeLimit = cfg.time end

    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'start',
        tier = tier,
        cfg = cfg,
        durability = math.floor(100 * dur),
        time = timeLimit,
        volume = Config.Volume,
        label = opts.label,
    })

    local t0 = GetGameTimer()
    local failsafe = ((timeLimit and timeLimit > 0) and timeLimit or 180) + 25
    local reason = nil
    while nuiResult == nil do
        Wait(100)
        if IsEntityDead(PlayerPedId()) then reason = 'dead' break end
        if (GetGameTimer() - t0) / 1000.0 > failsafe then reason = 'timeout' break end
    end

    local success = false
    if nuiResult then
        success, reason = nuiResult.success, nuiResult.reason
    end
    nuiResult = nil
    releaseFocus()

    -- 3. report to the server, the server verdict is final
    local verified = false
    if not opts.token then
        local res = serverCall('vbrp-lockpick:sv:end', token, success, reason)
        if res.done then
            verified = res.ok == true
            if success and not verified then reason = res.why end
        else
            TriggerServerEvent('vbrp-lockpick:sv:abort')
        end
    else
        verified = success -- caller handles its own server round trip with the token
    end

    active = false
    return verified, reason
end

local function Start(tier, cb, opts)
    CreateThread(function()
        local ok, reason = StartAsync(tier, opts)
        if cb then cb(ok, reason) end
    end)
end

exports('Start', Start)
exports('StartAsync', StartAsync)
exports('IsActive', function() return active end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then
        SetNuiFocus(false, false)
    end
end)

if Config.Debug then
    RegisterCommand('lockpicktest', function(_, args)
        CreateThread(function()
            local ok, why = StartAsync(args[1] or 'medium')
            print('lockpicktest result', ok, why)
        end)
    end, false)
end
