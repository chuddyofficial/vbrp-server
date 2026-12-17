-- ============================================================================
--  vbrp-farming  -  client: Vineyard / Winery
--  Server events used:   vbrp-farming:vineyard:begin (action, arg)
--  Server callbacks:     vbrp-farming:cb:vineyardInfo (station), vbrp-farming:cb:vineyardBuy (item, qty)
-- ============================================================================
local V = Config.Vineyard
local BEGIN = 'vbrp-farming:vineyard:begin'
local ped_shop, ped_buyer

local function can() return FC.CanWork(V.job) end

local function fmtTime(sec)
    sec = math.max(0, math.floor(sec or 0))
    return ('%dm %02ds'):format(math.floor(sec / 60), sec % 60)
end

local function info(station, cb)
    FC.QBCore.Functions.TriggerCallback('vbrp-farming:cb:vineyardInfo', function(ok, data)
        if not ok then
            if type(data) == 'string' then FC.Notify(data, 'error') end
            return
        end
        cb(data)
    end, station)
end

local function openMenu(menu)
    local ok = pcall(function() exports['qb-menu']:openMenu(menu) end)
    if not ok then FC.Notify('Menu unavailable.', 'error') end
end

local function closeBtn()
    return { header = 'Close', params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'close' } } }
end

-- ---------------------------------------------------------------------------
--  Menus
-- ---------------------------------------------------------------------------
local function pressMenu()
    info('press', function(d)
        openMenu({
            { header = 'Winery press', txt = ('%s - %d/%d tanks in use'):format(d.title, d.tanksUsed, d.tanks), isMenuHeader = true },
            { header = 'Press grapes', txt = ('Prime: %d | Standard: %d (takes %d-%d grapes)'):format(d.prime, d.std, d.min, d.max),
              params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'begin', action = 'v_press' } } },
            closeBtn(),
        })
    end)
end

local function tanksMenu()
    info('tanks', function(d)
        local menu = { { header = 'Fermentation tanks', txt = d.title, isMenuHeader = true } }
        if #d.batches == 0 then
            menu[#menu + 1] = { header = 'No batches', txt = 'Press some grapes first.', isMenuHeader = true }
        end
        for _, b in ipairs(d.batches) do
            local name = ('Batch #%d (%d bottles)'):format(b.id, b.bottles)
            if b.status == 'pressed' then
                menu[#menu + 1] = { header = name, txt = ('Add yeast. Spoils in %s.'):format(fmtTime(b.spoilIn)),
                    params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'begin', action = 'v_yeast', arg = b.id } } }
            elseif b.status == 'fermenting' then
                menu[#menu + 1] = { header = name, txt = ('Fermenting, ready in %s'):format(fmtTime(b.remaining)), isMenuHeader = true }
            elseif b.status == 'ready' then
                menu[#menu + 1] = { header = name, txt = ('Ready (%s). Needs %d empty bottles.'):format(b.grade or '?', b.bottles),
                    params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'begin', action = 'v_bottle', arg = b.id } } }
            end
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

local function shopMenu()
    info('shop', function(d)
        local menu = { { header = 'Vineyard supplies', txt = d.title, isMenuHeader = true } }
        for _, it in ipairs(d.items) do
            menu[#menu + 1] = { header = it.label, txt = ('$%d each (max %d)'):format(it.price, it.max),
                params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'buy', item = it.item, max = it.max, label = it.label } } }
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

local function buyerMenu()
    info('buyer', function(d)
        local menu = { { header = 'Wine buyer', txt = ('Demand x%.2f | Hourly allowance left: $%d'):format(d.demand, d.capLeft), isMenuHeader = true } }
        local lines = {}
        for _, g in ipairs(d.grades) do lines[#lines + 1] = ('%s: %d x $%d'):format(g.label, g.have, g.unit) end
        menu[#menu + 1] = { header = 'Sell wine', txt = table.concat(lines, ' | '),
            params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'begin', action = 'v_sell' } } }
        for _, c in ipairs(d.contracts) do
            if c.remaining > 0 then
                menu[#menu + 1] = { header = ('Contract: %s'):format(c.restaurant), txt = ('%d x %s or better at $%d each'):format(c.remaining, c.grade, c.unit),
                    params = { event = 'vbrp-farming:vineyard:menu', args = { kind = 'begin', action = 'v_contract', arg = c.idx } } }
            else
                menu[#menu + 1] = { header = ('Contract: %s'):format(c.restaurant), txt = 'Fulfilled', isMenuHeader = true }
            end
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

AddEventHandler('vbrp-farming:vineyard:menu', function(args)
    if type(args) ~= 'table' then return end
    if args.kind == 'begin' then
        FC.Begin(BEGIN, args.action, args.arg)
    elseif args.kind == 'buy' then
        local qty = 1
        if (args.max or 1) > 1 then
            local ok, res = pcall(function()
                return exports['qb-input']:ShowInput({
                    header = args.label, submitText = 'Buy',
                    inputs = { { text = ('Amount (1-%d)'):format(args.max), name = 'qty', type = 'number', isRequired = true } },
                })
            end)
            if not ok or not res or not res.qty then return end
            qty = math.floor(tonumber(res.qty) or 0)
            if qty < 1 or qty > args.max then return FC.Notify('Invalid amount.', 'error') end
        end
        FC.QBCore.Functions.TriggerCallback('vbrp-farming:cb:vineyardBuy', function(ok, msg)
            if msg then FC.Notify(msg, ok and 'success' or 'error') end
        end, args.item, qty)
    end
end)

-- ---------------------------------------------------------------------------
--  Setup
-- ---------------------------------------------------------------------------
local function rowOptions(id)
    return {
        { icon = 'fas fa-seedling', label = 'Pick grapes', canInteract = can, action = function() FC.Begin(BEGIN, 'v_pick', id) end },
        { icon = 'fas fa-cut', label = 'Prune vines', canInteract = can, action = function() FC.Begin(BEGIN, 'v_prune', id) end },
        { icon = 'fas fa-bug', label = 'Treat pests', canInteract = can, action = function() FC.Begin(BEGIN, 'v_pest', id) end },
    }
end

local function setup()
    for id, pt in pairs(V.RowPoints) do
        FC.AddZone('vrow' .. id, vector3(pt.x, pt.y, pt.z), V.rowRadius, rowOptions(id))
    end
    local S = V.stations
    FC.AddZone('vpress', S.press.coords, S.press.radius, { { icon = 'fas fa-wine-bottle', label = 'Winery press', canInteract = can, action = pressMenu } })
    FC.AddZone('vtanks', S.tanks.coords, S.tanks.radius, { { icon = 'fas fa-flask', label = 'Fermentation tanks', canInteract = can, action = tanksMenu } })
    FC.AddZone('vshop', S.shop.coords, S.shop.radius, { { icon = 'fas fa-store', label = 'Vineyard supplies', canInteract = can, action = shopMenu } })
    FC.AddZone('vbuyer', S.buyer.coords, S.buyer.radius, { { icon = 'fas fa-wine-glass', label = 'Wine buyer', canInteract = can, action = buyerMenu } })
end

FC.OnTargetReady(setup)

AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'ox_target' then return end
    Wait(1500)
    setup()
end)

CreateThread(function()
    FC.AddBlip(V.blip)
    local S = V.stations
    ped_shop = FC.SpawnPed(S.shop.ped, S.shop.coords)
    ped_buyer = FC.SpawnPed(S.buyer.ped, S.buyer.coords)
end)
