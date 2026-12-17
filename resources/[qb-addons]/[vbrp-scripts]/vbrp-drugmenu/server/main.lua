DM = DM or {}

local QBCore = DM.QBCore

-- action -> permission required
local readPerms = {
    open = 'manage_drugs',
    overview = 'manage_drugs',
    inventory = 'view_inventory',
    production = 'manage_drugs',
    processing = 'view_inventory',
    distribution = 'view_inventory',
    sales = 'view_sales',
    supply = 'view_inventory',
    members = 'view_members',
    locations = 'manage_drugs',
    history = 'view_history',
    permissions = 'manage_drugs',
}
local writePerms = {
    deposit = 'deposit',
    withdraw = 'withdraw',
    distribute = 'distribute',
    procStart = 'process',
    procCollect = 'process',
    sell = 'sell',
    buySupply = 'buy_supplies',
    savePerm = 'manage_perms',
}

-- Single entry point for the NUI. The client only names an action and sends
-- plain parameters; permission, position, quantity and price are decided here.
QBCore.Functions.CreateCallback('vbrp-drugmenu:server:call', function(source, cb, action, payload)
    if type(action) ~= 'string' then cb({ ok = false, error = 'Bad request' }) return end
    if type(payload) ~= 'table' then payload = {} end
    if not DM.dbReady then cb({ ok = false, error = 'The drug system is still starting.' }) return end

    local isWrite = writePerms[action] ~= nil
    local perm = isWrite and writePerms[action] or readPerms[action]
    if not perm then cb({ ok = false, error = 'Unknown action' }) return end

    local rateKey = isWrite and 'w' or ('r:' .. action)
    local rateMs = isWrite and Config.RateLimit.write or Config.RateLimit.read
    if not DM.rate(source, rateKey, rateMs) then cb({ ok = false, error = 'Slow down.' }) return end

    local ctx, err = DM.auth(source, perm)
    if not ctx then cb({ ok = false, error = err or 'Not authorised' }) return end

    local handler = isWrite and DM.write[action] or DM.read[action]
    local ok, res = pcall(handler, ctx, payload)
    if not ok then
        print(('[vbrp-drugmenu] %s failed: %s'):format(action, tostring(res)))
        cb({ ok = false, error = 'Internal error' })
        return
    end
    if isWrite then cb(res) else cb({ ok = true, data = res }) end
end)

------------------------------------------------------------
-- Log retention
------------------------------------------------------------
CreateThread(function()
    DM.waitDb()
    while true do
        pcall(function()
            MySQL.update.await('DELETE FROM vbrp_drug_log WHERE created_at < (NOW() - INTERVAL ? DAY)', { Config.Log.retentionDays })
            local count = tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM vbrp_drug_log')) or 0
            if count > Config.Log.maxRows then
                MySQL.update.await(('DELETE FROM vbrp_drug_log ORDER BY id ASC LIMIT %d'):format(math.floor(count - Config.Log.maxRows)))
            end
            MySQL.update.await("DELETE FROM vbrp_drug_jobs WHERE state = 'collected' AND created_at < (NOW() - INTERVAL 7 DAY)")
        end)
        Wait(Config.Log.pruneEveryMin * 60 * 1000)
    end
end)

------------------------------------------------------------
-- Exports for other resources (e.g. a gang dashboard)
------------------------------------------------------------
exports('CanUseMenu', function(src)
    local ctx = DM.auth(src, 'manage_drugs')
    return ctx ~= nil
end)

exports('HasDrugPermission', function(src, perm)
    if type(perm) ~= 'string' then return false end
    local ctx = DM.auth(src, perm)
    return ctx ~= nil
end)

exports('GetOrgReputation', function(orgKey)
    if type(orgKey) ~= 'string' then return nil end
    DM.waitDb()
    local row = DM.orgRow(orgKey)
    local level = DM.levelInfo(row.xp)
    return { xp = row.xp, level = level, bonuses = DM.bonuses(level) }
end)

exports('GetOrgHeat', function(orgKey)
    if type(orgKey) ~= 'string' then return nil end
    DM.waitDb()
    return DM.heatNow(DM.orgRow(orgKey))
end)

exports('GetOrgStock', function(orgKey)
    if type(orgKey) ~= 'string' then return {} end
    DM.waitDb()
    return DM.stockAll(orgKey)
end)

exports('AddOrgHeat', function(orgKey, amount)
    if type(orgKey) ~= 'string' or type(amount) ~= 'number' then return end
    DM.waitDb()
    DM.addHeat(orgKey, amount)
end)

exports('AddOrgXp', function(orgKey, amount)
    if type(orgKey) ~= 'string' or type(amount) ~= 'number' then return 0 end
    DM.waitDb()
    return DM.addXp(orgKey, amount)
end)

-- For the optional patches in the README: exports['vbrp-drugmenu']:LogExternal(src, 'harvest', item, amount)
exports('LogExternal', function(src, action, item, amount)
    if type(src) ~= 'number' or type(action) ~= 'string' or type(item) ~= 'string' then return end
    local externalActions = { harvest = true, process_ext = true, pickup_ext = true, sell_ext = true }
    if not externalActions[action] then return end
    DM.externalLog(src, action, item, amount)
end)
