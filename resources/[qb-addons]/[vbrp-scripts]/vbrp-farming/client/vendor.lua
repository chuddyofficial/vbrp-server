-- ============================================================================
--  vbrp-farming  -  client: Food vendor
--  Server events used:   vbrp-farming:vendor:begin (action, arg)
--  Server callbacks:     vbrp-farming:cb:vendorInfo (station), vbrp-farming:cb:vendorBuy (item, qty), vbrp-farming:cb:vendorPermit ()
--  Stations without configured coordinates are skipped (see OWNER_COORDINATES.txt).
-- ============================================================================
local F = Config.Vendor
local BEGIN = 'vbrp-farming:vendor:begin'
local EVT = 'vbrp-farming:vendor:menu'

local function can() return FC.CanWork(F.job) end

local function fmtTime(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec >= 3600 then return ('%dh %02dm'):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60)) end
    return ('%dm %02ds'):format(math.floor(sec / 60), sec % 60)
end

local function info(station, cb)
    FC.QBCore.Functions.TriggerCallback('vbrp-farming:cb:vendorInfo', function(ok, data)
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

local function closeBtn() return { header = 'Close', params = { event = EVT, args = { kind = 'close' } } } end

local function supplierMenu()
    info('supplier', function(d)
        local menu = {
            { header = 'Food supplier', txt = d.permit > 0 and ('Permit valid for %s'):format(fmtTime(d.permit)) or 'No valid vendor permit', isMenuHeader = true },
            { header = 'Buy vendor permit', txt = ('$%d for %d hours'):format(d.permitPrice, d.permitHours), params = { event = EVT, args = { kind = 'permit' } } },
        }
        for _, it in ipairs(d.items) do
            menu[#menu + 1] = { header = it.label, txt = ('$%d each (max %d)'):format(it.price, it.max),
                params = { event = EVT, args = { kind = 'buy', item = it.item, max = it.max, label = it.label } } }
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

local function grillMenu()
    info('grill', function(d)
        local menu = { { header = 'Cooking grill', txt = d.permit > 0 and 'Permit OK' or 'No valid vendor permit', isMenuHeader = true } }
        for _, r in ipairs(d.recipes) do
            menu[#menu + 1] = { header = r.label, txt = r.needs, params = { event = EVT, args = { kind = 'begin', action = 'f_cook', arg = r.key } } }
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

local function standMenu()
    info('stand', function(d)
        local menu = { { header = 'Vendor stand', txt = ('Hourly allowance left: $%d | Cart capacity %d'):format(d.capLeft, d.capacity), isMenuHeader = true } }
        menu[#menu + 1] = { header = 'Load food onto the cart', txt = 'Moves the food you carry onto the cart', params = { event = EVT, args = { kind = 'begin', action = 'f_load' } } }
        menu[#menu + 1] = { header = 'Serve a customer', txt = 'Sells one item from the cart', params = { event = EVT, args = { kind = 'begin', action = 'f_serve' } } }
        for _, s in ipairs(d.stock) do
            menu[#menu + 1] = { header = ('%d x %s'):format(s.qty, s.label), txt = ('Freshest batch ends in %s'):format(fmtTime(s.freshFor)), isMenuHeader = true }
        end
        menu[#menu + 1] = closeBtn()
        openMenu(menu)
    end)
end

AddEventHandler(EVT, function(args)
    if type(args) ~= 'table' then return end
    if args.kind == 'begin' then
        FC.Begin(BEGIN, args.action, args.arg)
    elseif args.kind == 'permit' then
        FC.QBCore.Functions.TriggerCallback('vbrp-farming:cb:vendorPermit', function(ok, msg)
            if msg then FC.Notify(msg, ok and 'success' or 'error') end
        end)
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
        FC.QBCore.Functions.TriggerCallback('vbrp-farming:cb:vendorBuy', function(ok, msg)
            if msg then FC.Notify(msg, ok and 'success' or 'error') end
        end, args.item, qty)
    end
end)

local function setup()
    local S = F.stations
    if S.supplier.coords then
        FC.AddZone('fsupplier', S.supplier.coords, S.supplier.radius, { { icon = 'fas fa-box', label = 'Food supplier', canInteract = can, action = supplierMenu } })
    end
    if S.grill.coords then
        FC.AddZone('fgrill', S.grill.coords, S.grill.radius, { { icon = 'fas fa-fire', label = 'Cooking grill', canInteract = can, action = grillMenu } })
    end
    if S.stand.coords then
        FC.AddZone('fstand', S.stand.coords, S.stand.radius, { { icon = 'fas fa-hotdog', label = 'Vendor stand', canInteract = can, action = standMenu } })
    end
end

FC.OnTargetReady(setup)

AddEventHandler('onClientResourceStart', function(res)
    if res ~= 'ox_target' then return end
    Wait(1500)
    setup()
end)

CreateThread(function()
    local S = F.stations
    local bs = S[F.blip.station]
    if bs and bs.coords then
        FC.AddBlip({ coords = bs.coords, sprite = F.blip.sprite, colour = F.blip.colour, scale = F.blip.scale, label = F.blip.label })
    end
    if S.supplier.coords and S.supplier.ped then FC.SpawnPed(S.supplier.ped, S.supplier.coords) end
end)
