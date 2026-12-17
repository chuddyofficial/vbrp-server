-- ============================================================================
--  LOOT ENGINE (server)
--  Validates the config tables at startup, rolls weighted loot, enforces the
--  server-wide rare caps (persisted through resource KVP) and hands rewards out
--  through qb-inventory, giving only what actually fits.
-- ============================================================================
local QBCore = exports['qb-core']:GetCoreObject()

Loot = {}
Loot.Tables = {}     -- [name] = validated entries
Loot.RareTables = {} -- [name] = validated entries

local RARE_KVP = 'vbrp_scavenge_rare_state'
local rareState = { day = '', hour = '', dayCounts = {}, hourCounts = {} }

-- ---------------------------------------------------------------------------
--  Startup validation / compilation
-- ---------------------------------------------------------------------------
local function compileList(list, label, warned)
    local out = {}
    if type(list) ~= 'table' then return out end

    for i, e in ipairs(list) do
        local item = type(e.item) == 'string' and e.item:lower() or nil
        local min = math.floor(tonumber(e.min) or 1)
        local max = math.floor(tonumber(e.max) or min)
        local weight = tonumber(e.weight) or 0

        if not item or weight <= 0 or min < 1 or max < min then
            print(('^3[vbrp-scavenge] %s entry #%d is invalid (item/min/max/weight) and was skipped^0'):format(label, i))
        elseif item ~= 'cash' and not QBCore.Shared.Items[item] then
            if not warned[item] then
                warned[item] = true
                print(('^3[vbrp-scavenge] item "%s" (%s) is not defined in QBCore.Shared.Items - entries using it are skipped until it is added (see items_to_add.lua)^0'):format(item, label))
            end
        else
            out[#out + 1] = {
                item = item,
                min = min,
                max = max,
                weight = weight,
                info = type(e.info) == 'table' and e.info or nil,
                hourlyCap = tonumber(e.hourlyCap),
                dailyCap = tonumber(e.dailyCap),
                idx = i,
            }
        end
    end
    return out
end

function Loot.Build()
    local warned = {}
    Loot.Tables = {}
    Loot.RareTables = {}

    for name, list in pairs(Config.LootTables) do
        Loot.Tables[name] = compileList(list, 'LootTables.' .. name, warned)
    end
    for name, list in pairs(Config.RareTables) do
        Loot.RareTables[name] = compileList(list, 'RareTables.' .. name, warned)
    end

    for typeName, ct in pairs(Config.Containers) do
        if not Loot.Tables[ct.lootTable] then
            print(('^1[vbrp-scavenge] container type "%s" points at missing loot table "%s"^0'):format(typeName, tostring(ct.lootTable)))
        elseif #Loot.Tables[ct.lootTable] == 0 then
            print(('^3[vbrp-scavenge] loot table "%s" (type "%s") has no usable entries - every search will be empty^0'):format(ct.lootTable, typeName))
        end
        local rareName = ct.rareTable or 'default'
        if not Loot.RareTables[rareName] then
            print(('^3[vbrp-scavenge] container type "%s" points at missing rare table "%s"^0'):format(typeName, rareName))
        end
    end
end

-- ---------------------------------------------------------------------------
--  Weighted pick
-- ---------------------------------------------------------------------------
local function pickWeighted(list, eligible)
    local total = 0
    for i = 1, #list do
        local e = list[i]
        if not eligible or eligible(e) then total = total + e.weight end
    end
    if total <= 0 then return nil end

    local roll = math.random() * total
    local acc, last = 0, nil
    for i = 1, #list do
        local e = list[i]
        if not eligible or eligible(e) then
            acc = acc + e.weight
            last = e
            if roll < acc then return e end
        end
    end
    return last -- floating point edge case
end

-- ---------------------------------------------------------------------------
--  Normal loot roll. Returns { empty = bool, entries = { {item, amount, info}, ... } }
--  `mods` is the player's skill modifiers (see server/main.lua).
-- ---------------------------------------------------------------------------
function Loot.RollContainer(ct, mods)
    local list = Loot.Tables[ct.lootTable]
    if not list or #list == 0 then return { empty = true, entries = {} } end

    local emptyChance = Utils.Clamp((ct.emptyChance or 0) * (mods.empty or 1.0), 0.0, 0.95)
    if Utils.Chance(emptyChance) then return { empty = true, entries = {} } end

    local rolls = Utils.RandInt(ct.rolls and ct.rolls.min or 1, ct.rolls and ct.rolls.max or 1)
    if Utils.Chance(mods.extraRoll or 0) then rolls = rolls + 1 end
    rolls = Utils.Clamp(rolls, 1, Config.Loot.maxRolls)

    local agg, order = {}, {}
    for _ = 1, rolls do
        local e = pickWeighted(list)
        if e then
            local amount = Utils.RandInt(e.min, e.max)
            local k = e.info and (e.item .. '#' .. e.idx) or e.item
            if agg[k] then
                agg[k].amount = agg[k].amount + amount
            else
                agg[k] = { item = e.item, amount = amount, info = e.info }
                order[#order + 1] = agg[k]
            end
        end
    end

    return { empty = (#order == 0), entries = order }
end

-- ---------------------------------------------------------------------------
--  Rare loot (server-wide caps persisted through KVP)
-- ---------------------------------------------------------------------------
local function rollover()
    local day = os.date('%Y-%m-%d')
    local hour = os.date('%Y-%m-%d %H')
    if rareState.day ~= day then
        rareState.day = day
        rareState.dayCounts = {}
    end
    if rareState.hour ~= hour then
        rareState.hour = hour
        rareState.hourCounts = {}
    end
end

local function saveRare()
    SetResourceKvp(RARE_KVP, json.encode(rareState))
end

function Loot.LoadRareState()
    local raw = GetResourceKvpString(RARE_KVP)
    if raw and raw ~= '' then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' then
            rareState.day = tostring(data.day or '')
            rareState.hour = tostring(data.hour or '')
            rareState.dayCounts = type(data.dayCounts) == 'table' and data.dayCounts or {}
            rareState.hourCounts = type(data.hourCounts) == 'table' and data.hourCounts or {}
        end
    end
    rollover()
end

local function capAvailable(e)
    if e.dailyCap and (tonumber(rareState.dayCounts[e.item]) or 0) >= e.dailyCap then return false end
    if e.hourlyCap and (tonumber(rareState.hourCounts[e.item]) or 0) >= e.hourlyCap then return false end
    return true
end

-- Returns { item, amount, info } or nil. Does NOT record the find - call Loot.RecordRare once
-- the reward was actually handed over, so a full inventory does not waste a cap slot.
function Loot.RollRare(ct, mods)
    if not Config.Rare.enabled then return nil end
    local list = Loot.RareTables[ct.rareTable or 'default']
    if not list or #list == 0 then return nil end

    local chance = (ct.rareChance or 0) * (mods.rare or 1.0) * (Config.Rare.chanceMultiplier or 1.0)
    if not Utils.Chance(chance) then return nil end

    rollover()
    local e = pickWeighted(list, capAvailable)
    if not e then
        Utils.Dbg('rare find rolled but every rare entry is capped')
        return nil
    end
    return { item = e.item, amount = Utils.RandInt(e.min, e.max), info = e.info }
end

function Loot.RecordRare(item)
    rollover()
    rareState.dayCounts[item] = (tonumber(rareState.dayCounts[item]) or 0) + 1
    rareState.hourCounts[item] = (tonumber(rareState.hourCounts[item]) or 0) + 1
    saveRare()
end

-- ---------------------------------------------------------------------------
--  Handing out rewards
-- ---------------------------------------------------------------------------
local function giveItem(src, item, amount, info, reason)
    local def = QBCore.Shared.Items[item]
    if not def then return 0 end

    if def.unique then
        -- unique items occupy one slot each
        local given = 0
        for _ = 1, amount do
            if exports['qb-inventory']:CanAddItem(src, item, 1)
                and exports['qb-inventory']:AddItem(src, item, 1, false, Utils.ShallowCopy(info), reason) then
                given = given + 1
            else
                break
            end
        end
        return given
    end

    -- stackable: give the largest amount that fits
    local n = amount
    while n > 0 do
        if exports['qb-inventory']:CanAddItem(src, item, n) then
            if exports['qb-inventory']:AddItem(src, item, n, false, Utils.ShallowCopy(info), reason) then
                return n
            end
        end
        n = n - 1
    end
    return 0
end

-- Gives every entry; returns gave, left (each a list of { item, amount }).
function Loot.Give(src, Player, entries, reason)
    local gave, left = {}, {}
    for _, e in ipairs(entries) do
        local given = 0
        if e.item == 'cash' then
            if Player.Functions.AddMoney('cash', e.amount, reason) == true then
                given = e.amount
            end
        else
            given = giveItem(src, e.item, e.amount, e.info, reason)
        end

        if given > 0 then gave[#gave + 1] = { item = e.item, amount = given } end
        if given < e.amount then left[#left + 1] = { item = e.item, amount = e.amount - given } end
    end
    return gave, left
end

-- "2x Plastic, 1x Empty Bottle, $4"
function Loot.Describe(list)
    local parts = {}
    for _, e in ipairs(list) do
        if e.item == 'cash' then
            parts[#parts + 1] = ('$%d'):format(e.amount)
        else
            local def = QBCore.Shared.Items[e.item]
            parts[#parts + 1] = ('%dx %s'):format(e.amount, def and def.label or e.item)
        end
    end
    return table.concat(parts, ', ')
end
