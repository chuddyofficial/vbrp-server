-- Logging of drug activity done OUTSIDE the menu (vbrp-drugcreator harvest /
-- lab crafting, qb-gangs pickups / sales) so the Members and History
-- sections can show who produced and sold how much.
--
-- Method: qb-inventory fires 'qb-log:server:CreateLog' for every AddItem /
-- RemoveItem with a "Reason" string. We read the reasons those two resources
-- use (Config.Hooks.reasons). This is a server-only local event: clients
-- cannot trigger it. Nothing in the other resources has to change.
DM = DM or {}

local QBCore = DM.QBCore

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end

function DM.externalLog(src, action, item, amount)
    if not DM.dbReady then return end
    amount = math.floor(tonumber(amount) or 0)
    if amount < 1 or amount > 1000 then return end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local org = DM.getOrg(Player)
    if not org then return end
    local cid = Player.PlayerData.citizenid
    CreateThread(function()
        local value, note = 0, nil
        if action == 'sell_ext' then
            local g = DM.foreign('gangs')
            local d = g and g.Drugs
            if d then value = math.floor(amount * ((d.sellPriceMin or 0) + (d.sellPriceMax or 0)) / 2) end
            note = 'estimated'
        end
        DM.log(org.key, cid, action, item, amount, value, note)
        local xpPer = Config.Reputation.xpExternal[action]
        if xpPer then DM.addXp(org.key, xpPer * amount) end
        if action == 'sell_ext' then DM.addHeat(org.key, Config.Hooks.externalSellHeat * amount) end
    end)
end

AddEventHandler('qb-log:server:CreateLog', function(name, title, _, message)
    if not Config.Hooks.parseInventoryLogs then return end
    if name ~= 'playerinventory' or type(message) ~= 'string' or #message > 2000 then return end

    local reason = message:match('%*%*Reason:%*%*%s*([^\n|]+)')
    if not reason then return end
    local def = Config.Hooks.reasons[trim(reason)]
    if not def or def.title ~= title then return end

    local item = message:match('%*%*Item:%*%*%s*([%w_%-]+)')
    local amount = tonumber(message:match('%*%*Amount:%*%*%s*(%d+)'))
    local inv = message:match('%*%*Inventory:%*%*%s*([^\n|]+)')
    if not item or not amount or not inv then return end
    inv = inv:gsub('%(Slot:%s*%d+%)%s*$', '')
    local src = tonumber(inv:match('%((%d+)%)%s*$'))
    if not src then return end

    DM.externalLog(src, def.action, item, amount)
end)
