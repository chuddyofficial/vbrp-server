-- ============================================================================
--  vbrp-mining  -  server: rock nodes, drops, mining actions, stats, exports
--  Node state (charges, depletion, respawn, who is working it) exists ONLY here. Clients get "depleted / back"
--  broadcasts so they can hide the rock prop; they never send or decide state.
-- ============================================================================
local QBCore = VM.QBCore
local N = {}                 -- [nodeId] = { charges, depleted, respawnAt (ms), nextAt (ms), busy = src }
local Totals = { strikes = 0, ore = 0, rare = 0, legendary = 0, depleted = 0 }
local PerSite = {}           -- [siteId] = { strikes, ore, depleted }
VM.Shift = VM.Shift or {}    -- [citizenid] = { startedAt, strikes, ore, rare, legendary, hauled, xp }

local function rnd(a, b) return math.random(math.floor(a), math.floor(b)) end

local function rollCharges(node)
    local site = Config.SiteById[node.site]
    return rnd(site.charges[1], site.charges[2])
end

for _, node in ipairs(Config.NodeList) do
    N[node.id] = { charges = rollCharges(node), depleted = false, respawnAt = 0, nextAt = 0 }
end
for _, site in ipairs(Config.Sites) do
    PerSite[site.id] = { strikes = 0, ore = 0, depleted = 0 }
end

local function itemLabel(item)
    local def = QBCore.Shared.Items[item]
    return def and def.label or item
end

-- ---------------------------------------------------------------------------
--  Drop table math
-- ---------------------------------------------------------------------------
local function setting(key, default)
    local v = VM.Eco('GetSetting', key, default)
    if v == nil then return default end
    return v
end

local function numSetting(key, default, lo, hi)
    local v = tonumber(setting(key, default))
    if not v or not VM.Finite(v) then return default end
    if v < lo then v = lo elseif v > hi then v = hi end
    return v
end

local function luckFor(src)
    if not src then return 1.0 end
    local list = VM.Eco('GetBoosters', src)
    local best = 1.0
    if type(list) == 'table' then
        for _, b in ipairs(list) do
            if b.kind == 'mining_luck' and tonumber(b.multiplier) and b.multiplier > best then best = b.multiplier end
        end
    end
    return math.min(best, 10.0)
end

--- Effective entries of one node type (after settings, multipliers and luck).
local function effectiveEntries(typeName, luck)
    local tbl = Config.DropTables[typeName]
    if not tbl then return {}, 0 end
    local rareM = numSetting('mining.rare_mult', 1.0, 0.0, 100.0)
    local legM  = numSetting('mining.legendary_mult', 1.0, 0.0, 100.0)
    luck = luck or 1.0
    local out, total = {}, 0.0
    for _, e in ipairs(tbl) do
        local w = numSetting('mining.drop.' .. e.item, e.weight, 0.0, 100000.0)
        if e.tier == 'rare' then w = w * rareM * luck
        elseif e.tier == 'legendary' then w = w * legM * luck
        elseif e.tier == 'uncommon' then w = w * math.sqrt(luck) end
        out[#out + 1] = { item = e.item, tier = e.tier, base = e.weight, weight = w, min = e.qty[1], max = e.qty[2] }
        total = total + w
    end
    for _, o in ipairs(out) do o.chance = total > 0 and (o.weight / total * 100.0) or 0.0 end
    return out, total
end

local function pickEntry(entries, total)
    if total <= 0 then return nil end
    local r = math.random() * total
    for _, e in ipairs(entries) do
        r = r - e.weight
        if r <= 0 then return e end
    end
    return entries[#entries]
end

--- Quantity after every multiplier (common/uncommon only; rare+ are always 1).
local function rollQty(e, qtyMult)
    if e.tier == 'rare' or e.tier == 'legendary' then return 1 end
    local x = rnd(e.min, e.max) * qtyMult * numSetting('mining.reward_mult', 1.0, 0.0, 20.0)
    local q = math.floor(x)
    if math.random() < (x - q) then q = q + 1 end
    return math.max(1, q)
end

-- ---------------------------------------------------------------------------
--  Node state + broadcasting
-- ---------------------------------------------------------------------------
local function broadcastNode(id, available)
    TriggerClientEvent('vbrp-mining:client:node', -1, id, available)
end

CreateThread(function()
    while true do
        Wait(5000)
        local now = GetGameTimer()
        for id, st in pairs(N) do
            if st.depleted and now >= st.respawnAt then
                st.depleted = false
                st.charges = rollCharges(Config.Nodes[id])
                broadcastNode(id, true)
            end
        end
    end
end)

QBCore.Functions.CreateCallback('vbrp-mining:cb:snapshot', function(src, cb)
    local list = {}
    for id, st in pairs(N) do
        if st.depleted then list[#list + 1] = id end
    end
    cb(list)
end)

local function nodeBusyElsewhere(st, src)
    if not st.busy or st.busy == src then return false end
    local a = VM.GetActive(st.busy)
    if a and a.kind == 'mine' then return true end
    st.busy = nil
    return false
end

-- ---------------------------------------------------------------------------
--  Start a strike
-- ---------------------------------------------------------------------------
local function deny(src, msg)
    if msg then VM.Toast(src, 'error', 'Mining', msg, 4000) end
    TriggerClientEvent('vbrp-mining:client:idle', src)
end

RegisterNetEvent('vbrp-mining:server:start', function(nodeId, toolName)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if type(nodeId) ~= 'string' or #nodeId > 32 or type(toolName) ~= 'string' or #toolName > 24 then
        VM.Flag(src, 'bad_args', 'start args wrong type', 2)
        return
    end
    local node, tool = Config.Nodes[nodeId], Config.Tools[toolName]
    if not node or not tool then
        VM.Flag(src, 'bad_node', ('node=%s tool=%s'):format(nodeId:sub(1, 32), toolName:sub(1, 24)), 2)
        return deny(src)
    end

    local ok, why = VM.CanStart(src)
    if not ok then
        if why == 'rate' or why == 'cooldown' then return deny(src, Config.Text.onCooldown) end
        return deny(src)
    end
    if not VM.Capable(Player) then return deny(src) end

    if not VM.Near(src, node.coords, Config.Anti.reach) then
        VM.Flag(src, 'far_node', ('node=%s'):format(nodeId), 2)
        return deny(src, Config.Text.tooFar)
    end

    local st, site = N[nodeId], Config.SiteById[node.site]
    if st.depleted then return deny(src, Config.Text.depleted) end
    if nodeBusyElsewhere(st, src) then return deny(src, Config.Text.busy) end
    if GetGameTimer() < st.nextAt then return deny(src, Config.Text.onCooldown) end

    local level = VM.MiningLevel(src)
    if level < site.minLevel then return deny(src, Config.Text.needLevel:format(site.minLevel)) end
    if level < tool.minLevel then return deny(src, Config.Text.needLevel:format(tool.minLevel)) end
    if site.requireLight and not VM.HasAny(src, Config.GearLight) then return deny(src, Config.Text.needLight) end

    local slot = VM.FindTool(src, toolName)
    if not slot then return deny(src, Config.Text.needTool) end

    local a = VM.BeginAction(src, 'mine', tool.durationMs, {
        node = nodeId, tool = toolName, slot = slot,
        release = function(s) if st.busy == s then st.busy = nil end end,
    })
    st.busy = src
    TriggerClientEvent('vbrp-mining:client:start', src, a.nonce, tool.durationMs, toolName, 'Mining ' .. site.label .. '...')
end)

-- ---------------------------------------------------------------------------
--  Finish a strike: everything is decided here
-- ---------------------------------------------------------------------------
local function hasBonusGear(src)
    return VM.HasAny(src, Config.GearHelmet) and VM.Count(src, Config.GearGloves) > 0
end

local function shiftFor(Player)
    local cid = Player.PlayerData.citizenid
    local s = VM.Shift[cid]
    if s then
        s.strikes, s.ore, s.rare, s.legendary, s.hauled, s.xp = s.strikes or 0, s.ore or 0, s.rare or 0, s.legendary or 0, s.hauled or 0, s.xp or 0
    end
    return s
end

local function grantDrops(src, Player, node, a)
    local tool = Config.Tools[a.tool]
    local onDuty = VM.IsOnDutyMiner(Player)
    local gear = tool.needsGearForBonus and hasBonusGear(src) or false
    local qtyMult, bonusChance, wearMult = tool.qtyMult, tool.bonusRollChance, 1.0
    if gear then
        qtyMult = tool.gearQtyMult or qtyMult
        bonusChance = tool.gearBonusRollChance or bonusChance
        wearMult = tool.gearWearMult or 1.0
    end
    if a.tool == 'pickaxe' and VM.Count(src, Config.GearGloves) > 0 then wearMult = wearMult * Config.GlovesWearMult end
    if onDuty then qtyMult = qtyMult * Config.Rewards.dutyQtyMult end

    local entries, total = effectiveEntries(node.type, luckFor(src))
    local rolls = 1 + ((bonusChance > 0 and math.random() < bonusChance) and 1 or 0)
    local planned, budget = {}, Config.Anti.maxUnitsPerAction
    for _ = 1, rolls do
        local e = pickEntry(entries, total)
        if e then
            local q = math.min(rollQty(e, qtyMult), budget)
            if q > 0 then
                budget = budget - q
                local p = planned[e.item]
                if p then p.qty = p.qty + q else planned[e.item] = { item = e.item, tier = e.tier, qty = q } end
            end
        end
    end

    local got = {}
    for _, p in pairs(planned) do
        local n = VM.MaxAddable(src, p.item, p.qty)
        if n > 0 and VM.AddItem(src, p.item, n, 'mining:' .. node.type) then
            got[#got + 1] = { item = p.item, tier = p.tier, qty = n }
        end
    end
    return got, wearMult
end

RegisterNetEvent('vbrp-mining:server:finish', function(nonce)
    local src = source
    local Player = VM.GetPlayer(src)
    if not Player then return end
    local a, reason = VM.TakeAction(src, nonce, 'mine')
    if not a then
        TriggerClientEvent('vbrp-mining:client:idle', src)
        return
    end
    local node, tool = Config.Nodes[a.node], Config.Tools[a.tool]
    local st = N[a.node]
    local function abort(msg)
        if msg then VM.Toast(src, 'error', 'Mining', msg, 4000) end
        TriggerClientEvent('vbrp-mining:client:idle', src)
    end

    if not VM.Capable(Player) then return abort() end
    if not VM.Near(src, node.coords, Config.Anti.reach) then
        VM.Flag(src, 'moved_away', ('node=%s'):format(a.node), 1)
        return abort(Config.Text.tooFar)
    end
    if st.depleted then return abort(Config.Text.depleted) end
    if not VM.ToolAtSlot(src, a.tool, a.slot) then return abort(Config.Text.needTool) end

    local got, wearMult = grantDrops(src, Player, node, a)
    if #got == 0 then return abort(Config.Text.invFull) end

    -- consume the strike
    st.nextAt = GetGameTimer() + Config.Anti.nodeCooldownMs
    st.charges = st.charges - 1
    local depletedNow = st.charges <= 0
    if depletedNow then
        local site = Config.SiteById[node.site]
        st.depleted = true
        st.respawnAt = GetGameTimer() + rnd(site.respawn[1], site.respawn[2]) * 1000
        Totals.depleted = Totals.depleted + 1
        PerSite[node.site].depleted = PerSite[node.site].depleted + 1
        broadcastNode(a.node, false)
    end

    -- durability
    local wear = math.max(1, math.floor(tool.wear * wearMult + 0.5))
    local left = VM.WearTool(src, a.tool, a.slot, wear)
    if left <= 0 then
        VM.Toast(src, 'error', 'Mining', Config.Text.broke:format(tool.label), 6000)
    elseif left <= 15 then
        VM.Toast(src, 'info', 'Mining', Config.Text.wearWarn:format(tool.label, left), 5000)
    end

    -- tally
    local units, rare, legendary, rareItems = 0, 0, 0, {}
    for _, g in ipairs(got) do
        units = units + g.qty
        if g.tier == 'rare' then rare = rare + g.qty; rareItems[#rareItems + 1] = g
        elseif g.tier == 'legendary' then legendary = legendary + g.qty; rareItems[#rareItems + 1] = g end
    end
    Totals.strikes, Totals.ore = Totals.strikes + 1, Totals.ore + units
    Totals.rare, Totals.legendary = Totals.rare + rare, Totals.legendary + legendary
    PerSite[node.site].strikes = PerSite[node.site].strikes + 1
    PerSite[node.site].ore = PerSite[node.site].ore + units

    VM.Eco('IncStat', src, 'mining_nodes', 1)
    VM.Eco('IncStat', src, 'mining_ore', units)
    if rare > 0 then VM.Eco('IncStat', src, 'mining_rare', rare) end
    if legendary > 0 then VM.Eco('IncStat', src, 'mining_legendary', legendary) end

    -- xp / rep
    local xp = tool.xp + rare * Config.Rewards.xpRare + legendary * Config.Rewards.xpLegendary
    if VM.IsOnDutyMiner(Player) then xp = xp * Config.Rewards.dutyXpMult end
    xp = math.max(1, math.floor(xp + 0.5))
    local res = VM.Eco('AwardXP', src, Config.Track, xp, 'mining:' .. node.type)
    local gained = (type(res) == 'table' and res.ok and res.gained) or 0
    if Config.Rewards.generalXpShare > 0 then
        local gx = math.floor(xp * Config.Rewards.generalXpShare)
        if gx > 0 then VM.Eco('AwardXP', src, 'general', gx, 'mining') end
    end
    local rep = (depletedNow and Config.Rewards.repOnDepleteNode or 0)
        + rare * Config.Rewards.repRare + legendary * Config.Rewards.repLegendary
    if rep > 0 then VM.Eco('AwardRep', src, Config.Track, math.min(rep, 25), 'mining:' .. node.type) end

    -- shift stats
    local sh = shiftFor(Player)
    if sh then
        sh.strikes, sh.ore = sh.strikes + 1, sh.ore + units
        sh.rare, sh.legendary, sh.xp = sh.rare + rare, sh.legendary + legendary, sh.xp + gained
    end

    -- toasts, coins, logs
    local parts = {}
    for _, g in ipairs(got) do parts[#parts + 1] = ('%dx %s'):format(g.qty, itemLabel(g.item)) end
    VM.Toast(src, 'success', 'Mined', table.concat(parts, ', '), 4000)

    local who = Player.PlayerData.charinfo and (Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname) or Player.PlayerData.citizenid
    VM.Eco('LogAggregate', 'mining', 'Mining summary', who, { strikes = 1, ore = units, rare = rare, legendary = legendary }, 10066329)

    for _, g in ipairs(rareItems) do
        local range = g.tier == 'legendary' and Config.Rewards.coinsLegendary or Config.Rewards.coinsRare
        local coins = rnd(range[1], range[2])
        local okC = VM.Eco('AddCoins', src, coins, ('mining %s find: %s'):format(g.tier, g.item), 'vbrp-mining')
        local label = g.tier == 'legendary' and 'LEGENDARY FIND!' or 'Rare find!'
        VM.Toast(src, 'reward', label, ('%dx %s%s'):format(g.qty, itemLabel(g.item), okC and (' (+' .. coins .. ' BC)') or ''), 8000)
        VM.Eco('Log', 'mining', g.tier == 'legendary' and 'Legendary mining find' or 'Rare mining find', {
            { name = 'Player', value = who .. ' (' .. Player.PlayerData.citizenid .. ')', inline = true },
            { name = 'Item', value = ('%dx %s'):format(g.qty, g.item), inline = true },
            { name = 'Site', value = a.node, inline = true },
            { name = 'Tool', value = a.tool, inline = true },
            { name = 'Coins', value = tostring(okC and coins or 0), inline = true },
        }, g.tier == 'legendary' and 16766720 or 3447003)
    end

    TriggerClientEvent('vbrp-mining:client:idle', src)
end)

-- ---------------------------------------------------------------------------
--  /mining : personal stats
-- ---------------------------------------------------------------------------
RegisterCommand('mining', function(src)
    if src == 0 then return end
    local Player = VM.GetPlayer(src)
    if not Player then return end
    if not VM.RateOK(src, 'mining_stats', 10, 3) then return end
    local prog = VM.Eco('GetProgress', src, Config.Track) or {}
    local sh = shiftFor(Player)
    local data = {
        level = prog.level or 0, xp = prog.xp or 0, nextLevelXp = prog.nextLevelXp or 0,
        rep = prog.rep or 0, repTier = prog.repTier or 'Newcomer',
        nodes = VM.Eco('GetStat', src, 'mining_nodes') or 0,
        ore = VM.Eco('GetStat', src, 'mining_ore') or 0,
        rare = VM.Eco('GetStat', src, 'mining_rare') or 0,
        legendary = VM.Eco('GetStat', src, 'mining_legendary') or 0,
        hauled = VM.Eco('GetStat', src, 'mining_hauled') or 0,
        luck = luckFor(src),
        job = Player.PlayerData.job and Player.PlayerData.job.name or '',
        onDuty = VM.IsOnDutyMiner(Player),
        shift = sh and { strikes = sh.strikes, ore = sh.ore, rare = sh.rare, legendary = sh.legendary, hauled = sh.hauled, xp = sh.xp,
            minutes = math.floor((os.time() - (sh.startedAt or os.time())) / 60) } or nil,
    }
    TriggerClientEvent('vbrp-mining:client:stats', src, data)
end, false)

-- ---------------------------------------------------------------------------
--  Admin helper: print real coordinates to fix the config (admins only, server checked)
-- ---------------------------------------------------------------------------
RegisterCommand('vbrp-miningpos', function(src)
    if src == 0 then return end
    local isAdmin = VM.Eco('IsAdmin', src)
    if isAdmin ~= true then return end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local line = ('vector4(%.2f, %.2f, %.2f, %.1f)'):format(c.x, c.y, c.z, h)
    print('[vbrp-mining] pos ' .. line)
    VM.Toast(src, 'info', 'Mining', line, 10000)
end, false)

-- ---------------------------------------------------------------------------
--  Exports
-- ---------------------------------------------------------------------------
exports('GetDropTable', function()
    local out = {}
    for typeName in pairs(Config.DropTables) do
        local entries = effectiveEntries(typeName, 1.0)
        out[typeName] = entries
    end
    return out
end)

--- flat view for admin tools: [item] = { tier, base (lowest configured), effective (override or nil), override = bool }
exports('GetDropItems', function()
    local out = {}
    for typeName, tbl in pairs(Config.DropTables) do
        for _, e in ipairs(tbl) do
            local o = out[e.item]
            if not o then o = { item = e.item, tier = e.tier, base = e.weight, tables = {} }; out[e.item] = o end
            o.tables[#o.tables + 1] = typeName
            if e.weight > o.base then o.base = e.weight end
            local ov = tonumber(setting('mining.drop.' .. e.item, nil))
            o.override = ov
            o.effective = ov or e.weight
        end
    end
    return out
end)

exports('GetNodeStats', function()
    local now = GetGameTimer()
    local sites = {}
    for _, site in ipairs(Config.Sites) do
        local total, avail, nextIn = 0, 0, nil
        for _, id in ipairs(site.nodeIds) do
            total = total + 1
            local st = N[id]
            if st.depleted then
                local s = math.max(0, math.floor((st.respawnAt - now) / 1000))
                if not nextIn or s < nextIn then nextIn = s end
            else
                avail = avail + 1
            end
        end
        local ps = PerSite[site.id]
        sites[site.id] = {
            label = site.label, dropTable = site.dropTable, minLevel = site.minLevel,
            total = total, available = avail, depleted = total - avail, nextRespawnSec = nextIn,
            strikes = ps.strikes, ore = ps.ore, nodesDepleted = ps.depleted,
        }
    end
    return { sites = sites, totals = { strikes = Totals.strikes, ore = Totals.ore, rare = Totals.rare, legendary = Totals.legendary, nodesDepleted = Totals.depleted } }
end)