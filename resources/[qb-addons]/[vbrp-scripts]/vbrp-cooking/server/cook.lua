-- ============================================================================
--  vbrp-cooking  -  server: menu, cook orders, skill, eating
--  An order (start) is validated once; every dish is then confirmed separately (unit). Ingredients for ONE dish are
--  removed only when that dish completes, so cancelling never costs more than the dish you actually made.
-- ============================================================================
local QBCore = VC.QBCore
local Items = QBCore.Shared.Items

local Recipes = {}          -- id -> recipe
for _, r in ipairs(Config.Recipes) do Recipes[r.id] = r end

local Active = {}           -- src -> order
local Eating = {}           -- src -> eat state
local lastStart = {}
local skillCache = {}       -- citizenid -> xp
local tokenSeq = 0

local function inv() return exports['qb-inventory'] end

local function count(src, item)
    local ok, n = pcall(function() return inv():GetItemCount(src, item) end)
    return (ok and tonumber(n)) or 0
end

local function itemLabel(name)
    local it = Items[name]
    return it and it.label or name
end

-- ---------------------------------------------------------------------------
--  Skill
-- ---------------------------------------------------------------------------
local function levelFor(xp)
    local lvl = 0
    for i, need in ipairs(Config.Levels) do
        if xp >= need then lvl = i - 1 end
    end
    return lvl
end

local function getXp(cid)
    if skillCache[cid] ~= nil then return skillCache[cid] end
    local xp = MySQL.scalar.await('SELECT xp FROM vbrp_cook_skill WHERE citizenid = ?', { cid })
    skillCache[cid] = tonumber(xp) or 0
    return skillCache[cid]
end

local function skillInfo(cid)
    local xp = getXp(cid)
    local lvl = levelFor(xp)
    local base = Config.Levels[lvl + 1] or 0
    local nextXp = Config.Levels[lvl + 2]
    return { xp = xp, level = lvl, base = base, next = nextXp, max = nextXp == nil }
end

local function addXp(src, Player, amount)
    if amount <= 0 then return end
    local cid = Player.PlayerData.citizenid
    local before = levelFor(getXp(cid))
    skillCache[cid] = getXp(cid) + amount
    MySQL.update('INSERT INTO vbrp_cook_skill (citizenid, xp) VALUES (?, ?) ON DUPLICATE KEY UPDATE xp = ?', { cid, skillCache[cid], skillCache[cid] })
    local after = levelFor(skillCache[cid])
    if after > before then
        VC.Toast(src, 'success', 'Cooking', ('Cooking level %d reached!'):format(after), 6000)
    end
    if Config.Economy.enabled and GetResourceState(Config.Economy.resource) == 'started' then
        local share = math.floor(amount * (Config.Economy.ratio or 0.5) + 0.5)
        if share > 0 then
            pcall(function() exports[Config.Economy.resource]:AwardXP(src, Config.Economy.track, share, 'cooking') end)
        end
    end
end

QBCore.Commands.Add(Config.Commands.skill, 'Show your cooking level', {}, false, function(src)
    local Player = VC.GetPlayer(src)
    if not Player then return end
    local s = skillInfo(Player.PlayerData.citizenid)
    VC.Toast(src, 'primary', 'Cooking', ('Level %d  -  %d XP%s'):format(s.level, s.xp, s.next and (' (next at ' .. s.next .. ')') or ' (max)'))
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player then skillCache[Player.PlayerData.citizenid] = nil end
end)

-- ---------------------------------------------------------------------------
--  Menu
-- ---------------------------------------------------------------------------
local function buildRecipe(src, r, lvl)
    local ing, maxCraft = {}, Config.MaxQuantity
    local names = {}
    for item in pairs(r.ing) do names[#names + 1] = item end
    table.sort(names)
    for _, item in ipairs(names) do
        local need = r.ing[item]
        local have = count(src, item)
        ing[#ing + 1] = { item = item, label = itemLabel(item), img = Items[item] and Items[item].image or '', need = need, have = have }
        maxCraft = math.min(maxCraft, math.floor(have / need))
    end
    local res = Items[r.result.item]
    return {
        id = r.id, label = r.label, method = r.method, time = r.time, level = r.level, xp = r.xp,
        locked = lvl < r.level, skill = r.skill ~= nil, ing = ing, max = maxCraft,
        result = { item = r.result.item, label = itemLabel(r.result.item), img = res and res.image or '', amount = r.result.amount },
    }
end

lib.callback.register('vbrp-cooking:cb:menu', function(src, stationId)
    if not VC.RateOK(src) then return nil end
    local Player = VC.GetPlayer(src)
    local st = VC.Stations[tonumber(stationId) or -1]
    if not Player or not st then return nil end
    if not VC.NearStation(src, st, 1.5) then return nil end
    if not VC.JobAllowed(Player, st.job) then return { error = 'This station is restricted' } end
    local s = skillInfo(Player.PlayerData.citizenid)
    local list = {}
    for _, r in ipairs(Config.Recipes) do
        if r.station == st.type then list[#list + 1] = buildRecipe(src, r, s.level) end
    end
    local tinfo = Config.StationTypes[st.type]
    return {
        station = { id = st.id, label = st.label, type = st.type, typeLabel = tinfo.label, action = tinfo.action },
        skill = s, recipes = list, maxQty = Config.MaxQuantity,
    }
end)

-- ---------------------------------------------------------------------------
--  Orders
-- ---------------------------------------------------------------------------
local function newToken()
    tokenSeq = tokenSeq + 1
    return ('%x%06x%06x'):format(tokenSeq, math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
end

local function stale(o)
    return GetGameTimer() > o.unitStart + o.recipe.time + Config.StaleExtraSec * 1000
end

local function getOrder(src)
    local o = Active[src]
    if o and stale(o) then Active[src] = nil; return nil end
    return o
end

lib.callback.register('vbrp-cooking:cb:start', function(src, stationId, recipeId, qty)
    if not VC.RateOK(src) then return { ok = false, msg = 'Slow down' } end
    local Player = VC.GetPlayer(src)
    if not Player then return { ok = false } end
    if getOrder(src) then return { ok = false, msg = 'You are already cooking' } end
    local now = GetGameTimer()
    if lastStart[src] and now - lastStart[src] < Config.StartGapMs then return { ok = false, msg = 'Slow down' } end

    local st = VC.Stations[tonumber(stationId) or -1]
    local r = type(recipeId) == 'string' and Recipes[recipeId] or nil
    qty = tonumber(qty)
    if not st or not r or not qty or qty ~= math.floor(qty) or qty < 1 or qty > Config.MaxQuantity then return { ok = false } end
    if r.station ~= st.type then return { ok = false } end
    if not VC.Capable(Player) then return { ok = false, msg = 'You cannot cook right now' } end
    if not VC.NearStation(src, st) then return { ok = false, msg = 'Too far from the station' } end
    if not VC.JobAllowed(Player, st.job) then return { ok = false, msg = 'This station is restricted' } end
    if levelFor(getXp(Player.PlayerData.citizenid)) < r.level then return { ok = false, msg = 'Cooking level too low' } end

    for item, need in pairs(r.ing) do
        if count(src, item) < need * qty then return { ok = false, msg = 'Missing ingredients' } end
    end

    lastStart[src] = now
    local o = { token = newToken(), station = st, recipe = r, qty = qty, done = 0, unitStart = now }
    Active[src] = o
    local anim = r.anim or Config.StationTypes[st.type].anim
    return { ok = true, token = o.token, qty = qty, time = r.time, skill = r.skill, anim = anim,
             stand = { x = st.sx, y = st.sy, z = st.sz, h = st.sh }, face = { x = st.x, y = st.y, z = st.z } }
end)

local function giveBack(src, removed)
    for item, n in pairs(removed) do
        pcall(function() inv():AddItem(src, item, n, false, false, 'vbrp-cooking:rollback') end)
    end
end

local function rand(a, b) return math.random(a, b) end

--- One finished dish. Returns the table the client expects.
lib.callback.register('vbrp-cooking:cb:unit', function(src, token, passed)
    if not VC.RateOK(src) then return { ok = false } end
    local Player = VC.GetPlayer(src)
    local o = getOrder(src)
    if not Player or not o or type(token) ~= 'string' or o.token ~= token then
        Active[src] = nil
        return { ok = false }
    end
    local r, st = o.recipe, o.station
    local now = GetGameTimer()
    if now - o.unitStart < r.time * Config.MinElapsedFactor then
        Active[src] = nil
        print(('^1[vbrp-cooking]^0 %s (%d) finished a dish too fast'):format(GetPlayerName(src) or '?', src))
        return { ok = false }
    end
    if not VC.Capable(Player) or not VC.NearStation(src, st, 1.5) then
        Active[src] = nil
        return { ok = false }
    end

    -- all ingredients for this dish must still be there
    for item, need in pairs(r.ing) do
        if count(src, item) < need then Active[src] = nil; return { ok = false, msg = 'Missing ingredients' } end
    end

    -- decide the outcome
    local burnt = false
    local quality = nil
    local lvl = levelFor(getXp(Player.PlayerData.citizenid))
    local bonus = lvl * Config.Quality.perLevel
    if r.skill then
        if passed == true then
            quality = rand(Config.Quality.pass[1], Config.Quality.pass[2])
        else
            if math.random() < math.min(1.0, r.burn * Config.GlobalBurnChance) then
                burnt = true
            else
                quality = rand(Config.Quality.fail[1], Config.Quality.fail[2])
            end
        end
    else
        quality = rand(Config.Quality.noCheck[1], Config.Quality.noCheck[2])
    end
    if quality then quality = math.max(1, math.min(100, math.floor(quality + bonus + 0.5))) end

    local outItem, outAmount = r.result.item, r.result.amount
    local info = false
    if burnt then
        outItem, outAmount = Config.BurntItem, 1
    elseif quality and Config.Foods[outItem] then
        info = { quality = quality }
    end

    -- space check BEFORE taking anything
    local okAdd, canAdd = pcall(function() return inv():CanAddItem(src, outItem, outAmount) end)
    if not okAdd or canAdd ~= true then
        Active[src] = nil
        return { ok = false, full = true, msg = 'Your inventory is full' }
    end

    -- take ingredients (roll back on any failure)
    local removed = {}
    for item, need in pairs(r.ing) do
        local okRem, res = pcall(function() return inv():RemoveItem(src, item, need, false, 'vbrp-cooking:' .. r.id) end)
        if not okRem or res ~= true then
            giveBack(src, removed)
            Active[src] = nil
            return { ok = false }
        end
        removed[item] = need
    end

    local okGive, res = pcall(function() return inv():AddItem(src, outItem, outAmount, false, info, 'vbrp-cooking:' .. r.id) end)
    if not okGive or res ~= true then
        giveBack(src, removed)
        Active[src] = nil
        return { ok = false, full = true, msg = 'Your inventory is full' }
    end

    o.done = o.done + 1
    o.unitStart = GetGameTimer()
    local finished = o.done >= o.qty
    if finished then Active[src] = nil end

    if not burnt then addXp(src, Player, r.xp) end

    -- can the next dish still be made?
    local more = not finished
    if more then
        for item, need in pairs(r.ing) do
            if count(src, item) < need then more = false; break end
        end
        if not more then Active[src] = nil; finished = true end
    end

    return {
        ok = true, burnt = burnt, quality = quality, label = itemLabel(outItem), amount = outAmount,
        done = o.done, finished = finished, more = more,
    }
end)

RegisterNetEvent('vbrp-cooking:server:cancel', function(token)
    local src = source
    local o = Active[src]
    if o and type(token) == 'string' and o.token == token then Active[src] = nil end
end)

-- ---------------------------------------------------------------------------
--  Eating
-- ---------------------------------------------------------------------------
for name, food in pairs(Config.Foods) do
    if Items[name] then
        QBCore.Functions.CreateUseableItem(name, function(src, item)
            local Player = VC.GetPlayer(src)
            if not Player or Eating[src] or not VC.Capable(Player) then return end
            local q = item and item.info and tonumber(item.info.quality)
            local time = food.drink and Config.DrinkTime or Config.EatTime
            Eating[src] = { item = name, slot = item and item.slot, quality = q, time = time, started = GetGameTimer() }
            TriggerClientEvent('vbrp-cooking:client:eat', src, name, time, food.label or 'Eating...', food.drink == true)
        end)
    else
        print(('^3[vbrp-cooking]^0 Config.Foods item "%s" is not in qb-core items.lua'):format(name))
    end
end

RegisterNetEvent('vbrp-cooking:server:eatCancel', function()
    Eating[source] = nil
end)

RegisterNetEvent('vbrp-cooking:server:eatDone', function()
    local src = source
    local e = Eating[src]
    Eating[src] = nil
    if not e then return end
    local Player = VC.GetPlayer(src)
    if not Player or not VC.Capable(Player) then return end
    if GetGameTimer() - e.started < e.time * 0.8 then return end
    local food = Config.Foods[e.item]
    if not food then return end

    local okRem, res = pcall(function() return inv():RemoveItem(src, e.item, 1, e.slot or false, 'vbrp-cooking:eat') end)
    if not okRem or res ~= true then return end

    local scale = 1.0
    if e.quality then
        local q = math.max(0, math.min(100, e.quality)) / 100
        scale = Config.QualityFoodScale.min + (Config.QualityFoodScale.max - Config.QualityFoodScale.min) * q
    end
    local md = Player.PlayerData.metadata
    local hunger = math.max(0, math.min(100, (tonumber(md.hunger) or 0) + math.floor(food.hunger * scale + 0.5)))
    local thirst = math.max(0, math.min(100, (tonumber(md.thirst) or 0) + math.floor(food.thirst * scale + 0.5)))
    Player.Functions.SetMetaData('hunger', hunger)
    if food.thirst ~= 0 then Player.Functions.SetMetaData('thirst', thirst) end
    TriggerClientEvent('hud:client:UpdateNeeds', src, hunger, thirst)
    if food.stress and food.stress > 0 then
        TriggerClientEvent('vbrp-cooking:client:relieve', src, food.stress)
    end
end)

function VC.OnDropped(src)
    Active[src] = nil
    Eating[src] = nil
    lastStart[src] = nil
end


-- ---------------------------------------------------------------------------
--  Fridge / pantry: a shared stash per station (the station's job or gang restriction applies)
-- ---------------------------------------------------------------------------
RegisterNetEvent('vbrp-cooking:server:openStorage', function(stationId)
    local src = source
    if not VC.RateOK(src) then return end
    local Player = VC.GetPlayer(src)
    local st = VC.Stations[tonumber(stationId) or -1]
    if not Player or not st then return end
    local t = Config.StationTypes[st.type]
    if not t or not t.storage then return end
    if not VC.NearStation(src, st, 1.5) then return VC.Toast(src, 'error', 'Cooking', 'You are too far away') end
    if not VC.JobAllowed(Player, st.job) then return VC.Toast(src, 'error', 'Cooking', 'This ' .. t.label:lower() .. ' is restricted') end
    exports['qb-inventory']:OpenInventory(src, ('cook_%s_%d'):format(st.type, st.id), {
        label = st.label ~= '' and st.label or t.label,
        maxweight = t.weight or 80000,
        slots = t.slots or 40,
    })
end)

-- ---------------------------------------------------------------------------
--  /cookitems [amount] [player id]  (staff): one stack of every item the recipes use or make
-- ---------------------------------------------------------------------------
local function cookingItemNames()
    local seen, list = {}, {}
    local function add(name)
        if name and not seen[name] and Items[name] then seen[name] = true; list[#list + 1] = name end
    end
    for _, r in ipairs(Config.Recipes) do
        for item in pairs(r.ing or {}) do add(item) end
        add(r.result and r.result.item)
    end
    add(Config.BurntItem)
    table.sort(list)
    return list
end

QBCore.Commands.Add(Config.Commands.giveitems, 'Give every cooking ingredient and dish (staff)', {
    { name = 'amount', help = 'Amount of each item (default 10, max 100)' },
    { name = 'id', help = 'Player ID (default: you)' },
}, false, function(src, args)
    if not VC.IsStaff(src) then return end
    local amount = math.max(1, math.min(100, math.floor(tonumber(args[1]) or 10)))
    local target = tonumber(args[2]) or src
    if not VC.GetPlayer(target) then return VC.Toast(src, 'error', 'Cooking', 'No such player') end
    local given, failed = 0, 0
    for _, name in ipairs(cookingItemNames()) do
        local ok = false
        local good, res = pcall(function() return exports['qb-inventory']:AddItem(target, name, amount, false, false, 'vbrp-cooking:cookitems') end)
        ok = good and res
        if ok then given = given + 1 else failed = failed + 1 end
    end
    VC.Toast(src, failed == 0 and 'success' or 'error', 'Cooking',
        ('Gave %d items x%d to %d%s'):format(given, amount, target, failed > 0 and (' (' .. failed .. ' did not fit)') or ''))
    print(('[vbrp-cooking] %s gave all cooking items x%d to %d'):format(GetPlayerName(src) or src, amount, target))
end, Config.Permission)