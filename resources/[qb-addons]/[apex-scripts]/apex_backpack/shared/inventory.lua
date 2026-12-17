-- ====================================================
-- Apex Backpack - Inventory Abstraction Layer  (OPEN SOURCE)
-- ----------------------------------------------------
-- The whole script talks to the inventory through this
-- `Inv` table instead of calling a specific inventory's
-- exports directly. Swap inventories by changing
-- Config.Inventory (or rely on auto-detection).
--
-- ┌──────────────────────────────────────────────────┐
-- │  ADAPTER CONTRACT (implement these per inventory)  │
-- ├──────────────────────────────────────────────────┤
-- │  SERVER:                                           │
-- │   registerStash(id, label, slots, weight)          │
-- │   registerShop(name, { name, inventory, locations })│
-- │   setMetadata(src, slot, metadata)                 │
-- │   removeItem(src, item, count) -> boolean          │
-- │   registerHook(event, cb, opts) -> id | nil        │
-- │   removeHooks(id)                                  │
-- │  SERVER + CLIENT (src is nil on the client):       │
-- │   searchSlots(src, item) -> { {slot,count,metadata} }│
-- │   getCount(src, item) -> number                    │
-- │  CLIENT:                                           │
-- │   openStash(stashId, cfg)  cfg = {label,slots,weight}│
-- │   openShop(shopType, id)                           │
-- ├──────────────────────────────────────────────────┤
-- │  OPTIONAL:                                         │
-- │   openStashFor(src, stashId, cfg)  server opens    │
-- │     the stash. Returns 'verified' (seen open),     │
-- │     true (sent), 'busy' (refused for now) or false │
-- │     (cannot: the client opens it with openStash).  │
-- │   addItem(src, item, count) -> boolean             │
-- │   canCarry(src, item, count) -> boolean            │
-- │   slotName(src, inventoryId, slot) -> item name    │
-- │     (hooks that send a slot NUMBER, not the item)  │
-- │   isInventoryOpen() / closeInventory()  (client)   │
-- │  No openShop/registerShop -> the built-in shop     │
-- │  menu sells instead (needs addItem).               │
-- └──────────────────────────────────────────────────┘
--
-- ⚠ ONLY the ox_inventory adapter is verified. The qb /
-- qs / origen adapters below are written against those
-- inventories' public APIs as a ready-to-use starting
-- point, but you MUST verify them on your server (export
-- names drift between versions). Missing functions warn
-- once and no-op instead of crashing the resource.
--
-- `registerHook` is an ox_inventory feature. On inventories
-- without a hook system it returns nil and the hook-based
-- enforcement (server-side lock gate, container whitelist,
-- one-backpack-on-acquire) is skipped — the client-side
-- gating still applies. See server/server.lua.
-- ====================================================

Inv = Inv or {}

local IsServer = IsDuplicityVersion()

-- ----------------------------------------------------
-- Detection
-- ----------------------------------------------------
-- Auto-detection order. Each entry maps an adapter id to its resource name.
-- ⚠ The third-party inventories come BEFORE ox and qb on purpose. Several of
--   them can declare `provide 'ox_inventory'` / `provide 'qb-inventory'` in
--   their manifest (origen ships both lines), and FXServer then answers
--   GetResourceState('ox_inventory') with 'started' for THEM. Checking ox
--   first would pick the ox adapter on an origen server and call exports
--   origen does not have. ox still wins over qb, so an ox-based server
--   (incl. qbox) is unaffected.
local KNOWN = {
  { id = 'origen', resource = 'origen_inventory' }, -- Origen Network
  { id = 'tgiann', resource = 'tgiann-inventory' }, -- ox-compatible
  { id = 'codem',  resource = 'codem-inventory' },  -- ox-compatible
  { id = 'qs',     resource = 'qs-inventory' },     -- Quasar
  { id = 'ox',     resource = 'ox_inventory' },
  { id = 'qb',     resource = 'qb-inventory' },
  { id = 'ps',     resource = 'ps-inventory' },     -- qb fork
  { id = 'lj',     resource = 'lj-inventory' },     -- qb fork
}

local function detectSystem()
  local forced = Config and Config.Inventory
  if forced and forced ~= 'auto' then return forced end
  for _, entry in ipairs(KNOWN) do
    if GetResourceState(entry.resource) == 'started' then return entry.id end
  end
  return 'ox'  -- safe default
end

Inv.system = detectSystem()

-- Resource name of the active inventory (used to wait for it to start).
local RESOURCE_OF = {}
for _, e in ipairs(KNOWN) do RESOURCE_OF[e.id] = e.resource end
Inv.resource = RESOURCE_OF[Inv.system] or 'ox_inventory'

-- Block until the active inventory has started (server boot ordering).
function Inv.WaitReady()
  while GetResourceState(Inv.resource) ~= 'started' do Wait(250) end
end

-- ====================================================
-- ADAPTERS
-- ====================================================
local adapters = {}

-- ----------------------------------------------------
-- Adapter factories. Most inventories fall into one of
-- a few API families, so registering another is a
-- one-liner (see the bottom of this block).
-- ----------------------------------------------------

-- ox_inventory-style API (ox + ox-compatible inventories).
local function makeOxAdapter(res)
  return {
    searchSlots = function(src, item)
      if IsServer then return exports[res]:Search(src, 'slots', item) or {} end
      return exports[res]:Search('slots', item) or {}
    end,
    getCount = function(src, item)
      if IsServer then return exports[res]:GetItemCount(src, item) or 0 end
      return exports[res]:Search('count', item) or 0
    end,
    registerStash = function(id, label, slots, weight)
      exports[res]:RegisterStash(id, label, slots, weight, false)
    end,
    registerShop = function(name, data)
      exports[res]:RegisterShop(name, data)
    end,
    setMetadata = function(src, slot, metadata)
      exports[res]:SetMetadata(src, slot, metadata)
    end,
    removeItem = function(src, item, count)
      return exports[res]:RemoveItem(src, item, count)
    end,
    registerHook = function(event, cb, opts)
      return exports[res]:registerHook(event, cb, opts)
    end,
    removeHooks = function(hookId)
      return exports[res]:removeHooks(hookId)
    end,
    openStash = function(stashId)
      exports[res]:openInventory('stash', stashId)
    end,
    openShop = function(shopType, id)
      exports[res]:openInventory('shop', { type = shopType, id = id })
    end,
  }
end

-- Slot list (array or slot-keyed map) -> { {slot,count,metadata} }, by slot.
-- `requireName` drops nameless entries (empty slots in a full listing).
local function normalizeSlots(list, item, requireName)
  local out = {}
  for key, it in pairs(type(list) == 'table' and list or {}) do
    if type(it) == 'table' and (it.name == item or (it.name == nil and not requireName)) then
      out[#out + 1] = {
        slot     = it.slot or key,
        name     = it.name or item,
        count    = it.amount or it.count or 1,
        metadata = it.metadata or it.info or {},
      }
    end
  end
  table.sort(out, function(a, b) return (tonumber(a.slot) or 0) < (tonumber(b.slot) or 0) end)
  return out
end

local function sumCounts(slots)
  local n = 0
  for _, s in ipairs(slots) do n = n + (tonumber(s.count) or 0) end
  return n
end

-- true when `res` exports `name`. Indexing a missing export raises in FiveM.
local function hasExport(res, name)
  return (pcall(function() return exports[res][name] end))
end

-- qb-inventory-style API (qb-inventory + same-API forks: ps / lj / ...).
-- Every qb-style build keeps the items in QBCore's PlayerData.items, so
-- slots are read there instead of through exports that came and went
-- between versions. Two families open stashes differently:
--   * qb-inventory 2.x (the 2024 rewrite): ONLY the server export
--     OpenInventory(src, id, data). The old client event no longer exists.
--   * older qb-inventory and its forks: the client event
--     'inventory:server:OpenInventory'.
local function makeQbAdapter(res)
  local QBCore
  local function core()
    if not QBCore then
      local ok, obj = pcall(function() return exports['qb-core']:GetCoreObject() end)
      if ok then QBCore = obj end
    end
    return QBCore
  end

  -- Server: the live player object (nil when not loaded).
  local function getPlayer(src)
    local qb = core()
    return qb and qb.Functions.GetPlayer(src) or nil
  end

  local function playerItems(src)
    if IsServer then
      local p = getPlayer(src)
      return p and p.PlayerData and p.PlayerData.items or {}
    end
    local qb = core()
    local data = qb and qb.Functions.GetPlayerData() or nil
    return data and data.items or {}
  end

  local function itemAt(src, slot)
    local items = playerItems(src)
    return items[tonumber(slot)] or items[tostring(slot)]
  end

  return {
    searchSlots = function(src, item)
      return normalizeSlots(playerItems(src), item, true)
    end,
    getCount = function(src, item)
      return sumCounts(normalizeSlots(playerItems(src), item, true))
    end,
    registerStash = function(id, label, slots, weight)
      if IsServer and hasExport(res, 'CreateInventory') then
        exports[res]:CreateInventory(id, { label = label, maxweight = weight, slots = slots })
      end
    end,
    -- Merges into the slot's info. 2.x SetItemData takes the slot as its 5th
    -- argument; older builds ignore it and write the FIRST item of that name,
    -- so the result is read back and written straight to PlayerData if needed.
    setMetadata = function(src, slot, metadata)
      local it = itemAt(src, slot)
      if not it then return false end
      local merged = {}
      for k, v in pairs(it.info or {}) do merged[k] = v end
      for k, v in pairs(metadata) do merged[k] = v end

      if hasExport(res, 'SetItemData') then
        pcall(function() exports[res]:SetItemData(src, it.name, 'info', merged, slot) end)
        local now = itemAt(src, slot)
        if now and now.info and now.info.identifier == merged.identifier then return true end
      end

      local p = getPlayer(src)
      if not p then return false end
      local items = p.PlayerData.items
      local key = items[tonumber(slot)] and tonumber(slot) or tostring(slot)
      if not items[key] then return false end
      items[key].info = merged
      p.Functions.SetPlayerData('items', items)
      return true
    end,
    removeItem = function(src, item, count)
      if hasExport(res, 'RemoveItem') then
        return exports[res]:RemoveItem(src, item, count, nil, 'apex_backpack') == true
      end
      local p = getPlayer(src)
      return p and p.Functions.RemoveItem(item, count) == true or false
    end,
    addItem = function(src, item, count)
      if hasExport(res, 'AddItem') then
        return exports[res]:AddItem(src, item, count, nil, nil, 'apex_backpack') == true
      end
      local p = getPlayer(src)
      return p and p.Functions.AddItem(item, count) == true or false
    end,
    canCarry = function(src, item, count)
      if not hasExport(res, 'CanAddItem') then return true end
      return exports[res]:CanAddItem(src, item, count) ~= false
    end,
    registerHook = function() return nil end,   -- no ox-style hook system
    removeHooks = function() end,

    -- 2.x: the server opens it. Its OpenInventory returns early while the
    -- player's inventory is flagged open (state.inv_busy), so close that
    -- first, then check the stash really opened for this player.
    openStashFor = function(src, stashId, cfg)
      if not hasExport(res, 'OpenInventory') then return false end
      local state = Player(src).state
      if state.inv_busy then
        TriggerClientEvent('qb-inventory:client:closeInv', src)
        local deadline = GetGameTimer() + 1500
        while state.inv_busy and GetGameTimer() < deadline do Wait(50) end
        -- Still busy: handcuffs and the like set it on purpose.
        if state.inv_busy then return 'busy' end
      end
      exports[res]:OpenInventory(src, stashId, { label = cfg.label, maxweight = cfg.weight, slots = cfg.slots })
      if not hasExport(res, 'GetInventory') then return true end
      local inv = exports[res]:GetInventory(stashId)
      if inv and inv.isOpen == src then return 'verified' end
      return 'busy'   -- someone else has it open (qb told the player)
    end,
    -- Older builds: the client event.
    openStash = function(stashId, cfg)
      TriggerServerEvent('inventory:server:OpenInventory', 'stash', stashId, { maxweight = cfg.weight, slots = cfg.slots })
      TriggerEvent('inventory:client:SetCurrentStash', stashId)
    end,
    -- No registerShop / openShop: the shop event changed between versions,
    -- so the built-in shop menu (client/store.lua) sells instead.
  }
end

-- qs-inventory (Quasar) API.
local function makeQsAdapter(res)
  return {
    searchSlots = function(src, item)
      local r = IsServer and exports[res]:Search(src, 'slots', item) or exports[res]:Search('slots', item)
      return r or {}
    end,
    getCount = function(src, item)
      if IsServer then return exports[res]:GetItemTotalAmount(src, item) or 0 end
      return exports[res]:GetItemTotalAmount(item) or 0
    end,
    registerStash = function() end,   -- qs opens stashes on demand
    registerShop = function(name, data) exports[res]:RegisterShop(name, data) end,
    setMetadata = function(src, slot, metadata) exports[res]:SetItemMetadata(src, slot, metadata) end,
    removeItem = function(src, item, count) return exports[res]:RemoveItem(src, item, count) end,
    registerHook = function() return nil end,
    removeHooks = function() end,
    openStash = function(stashId, cfg)
      exports[res]:RegisterStash(stashId, cfg.slots, cfg.weight)
      TriggerEvent('inventory:client:SetCurrentStash', stashId)
      TriggerServerEvent('inventory:server:OpenInventory', 'stash', stashId)
    end,
    openShop = function(shopType, id)
      TriggerEvent('inventory:client:OpenInventory', 'shop', shopType)
    end,
  }
end

-- origen_inventory (Origen Network) API, from its documented exports:
-- docs.origennetwork.com/scripts/origen_inventory/exports
-- It is NOT ox-shaped even when it provides 'ox_inventory': there is no
-- Search export, stashes register with a data table, slots carry
-- `amount` / `info` like qb, and stashes open from the server.
local function makeOrigenAdapter(res)
  -- Client: every slot of the local player. getPlayerItems is the documented
  -- reader; getInventory (a snapshot that may wrap the slots in .items) is
  -- the fallback. Whichever works first is remembered.
  local reader
  local READERS = {
    getPlayerItems = function() return exports[res]:getPlayerItems() end,
    getInventory   = function()
      local inv = exports[res]:getInventory()
      return type(inv) == 'table' and (inv.items or inv) or nil
    end,
  }
  local function clientItems()
    if reader then
      local ok, items = pcall(READERS[reader])
      if ok and type(items) == 'table' then return items end
      reader = nil
    end
    for _, name in ipairs({ 'getPlayerItems', 'getInventory' }) do
      local ok, items = pcall(READERS[name])
      if ok and type(items) == 'table' then
        reader = name
        return items
      end
    end
    return {}
  end

  local function serverSlots(src, item)
    local ok, slots = pcall(function() return exports[res]:GetItemsByName(src, item) end)
    if ok then return normalizeSlots(slots, item, false) end
    return normalizeSlots(exports[res]:getItems(src), item, true)
  end

  return {
    searchSlots = function(src, item)
      if IsServer then return serverSlots(src, item) end
      return normalizeSlots(clientItems(), item, true)
    end,
    getCount = function(src, item)
      if IsServer then
        local ok, n = pcall(function() return exports[res]:getItemCount(src, item) end)
        if ok and tonumber(n) then return tonumber(n) end
        return sumCounts(serverSlots(src, item))
      end
      return sumCounts(normalizeSlots(clientItems(), item, true))
    end,
    registerStash = function(id, label, slots, weight)
      exports[res]:registerStash(id, { label = label, slots = slots, maxweight = weight })
    end,
    -- setMetadata REPLACES the slot's metadata, so merge into what is there
    -- (origen keeps its own keys on items) instead of wiping it.
    setMetadata = function(src, slot, metadata)
      local merged = {}
      local ok, cur = pcall(function() return exports[res]:getSlot(src, slot) end)
      if ok and type(cur) == 'table' then
        for k, v in pairs(cur.metadata or cur.info or {}) do merged[k] = v end
      end
      for k, v in pairs(metadata) do merged[k] = v end
      return exports[res]:setMetadata(src, slot, merged)
    end,
    removeItem = function(src, item, count)
      return exports[res]:removeItem(src, item, count)
    end,
    addItem = function(src, item, count)
      return exports[res]:addItem(src, item, count)
    end,
    canCarry = function(src, item, count)
      return exports[res]:canCarryItem(src, item, count)
    end,
    registerHook = function(event, cb, opts)
      return exports[res]:registerHook(event, cb, opts)
    end,
    removeHooks = function(hookId)
      return exports[res]:removeHooks(hookId)
    end,
    -- Hook payloads carry the slot number; the item is looked up here.
    slotName = function(src, inventoryId, slot)
      if inventoryId == nil or inventoryId == src or tonumber(inventoryId) == src then
        local it = exports[res]:getSlot(src, slot)
        return type(it) == 'table' and it.name or nil
      end
      for key, it in pairs(exports[res]:getItems(inventoryId) or {}) do
        if type(it) == 'table' and tonumber(it.slot or key) == slot then return it.name end
      end
    end,
    -- The server opens the stash (after the ownership + lock checks in
    -- server.lua). The client checks it really showed up and otherwise
    -- opens it itself with openStash.
    openStashFor = function(src, stashId, cfg)
      exports[res]:OpenInventory(src, stashId, { label = cfg.label, slots = cfg.slots, maxweight = cfg.weight })
      return true
    end,
    openStash = function(stashId, cfg)
      exports[res]:openInventory(stashId, { label = cfg.label, slots = cfg.slots, maxweight = cfg.weight })
    end,
    isInventoryOpen = function()
      return exports[res]:IsInventoryOpen() and true or false
    end,
    closeInventory = function()
      exports[res]:CloseInventory()
    end,
    -- No registerShop / openShop: origen's shops are configured in its own
    -- config, so the built-in shop menu (client/store.lua) sells instead.
  }
end

-- ----------------------------------------------------
-- Registered inventories
--   ✅ verified   ⚠ VERIFY on your server (these advertise
--   compatibility, but export names drift between versions).
-- Add any other inventory in ONE line, e.g.:
--   adapters.myinv = makeOxAdapter('my-inventory')
-- or implement the contract by hand for a bespoke API.
-- ----------------------------------------------------
adapters.ox     = makeOxAdapter('ox_inventory')      -- ✅ verified
adapters.tgiann = makeOxAdapter('tgiann-inventory')  -- ⚠ ox-compatible
adapters.codem  = makeOxAdapter('codem-inventory')   -- ⚠ ox-compatible

adapters.origen = makeOrigenAdapter('origen_inventory') -- ⚠ Origen (documented exports)

adapters.qb = makeQbAdapter('qb-inventory')          -- ⚠ qb-inventory (modern rewrite)
adapters.ps = makeQbAdapter('ps-inventory')          -- ⚠ qb fork (Project Sloth)
adapters.lj = makeQbAdapter('lj-inventory')          -- ⚠ qb fork

adapters.qs = makeQsAdapter('qs-inventory')          -- ⚠ Quasar

-- ====================================================
-- Active adapter + safe dispatch
-- ====================================================
local active = adapters[Inv.system] or adapters.ox
local warned = {}

-- ox is the trusted/verified path, so its errors surface normally. For every
-- other adapter we pcall: a wrong export name warns once instead of crashing
-- the whole resource — keeping the "ready to verify" adapters safe to ship.
local function call(fnName, ...)
  local fn = active[fnName]
  if not fn then
    if not warned[fnName] then
      warned[fnName] = true
      print(('^3[Apex Backpack]^7 inventory adapter "%s" is missing "%s" — feature skipped.'):format(Inv.system, fnName))
    end
    return nil
  end

  if Inv.system == 'ox' then
    return fn(...)
  end

  local ok, res = pcall(fn, ...)
  if not ok then
    if not warned['err:' .. fnName] then
      warned['err:' .. fnName] = true
      print(('^1[Apex Backpack]^7 inventory adapter "%s" errored in "%s" (verify its exports): %s')
        :format(Inv.system, fnName, tostring(res)))
    end
    return nil
  end
  return res
end

-- ----------------------------------------------------
-- Public API
-- ----------------------------------------------------

-- server + client (pass nil src on the client)
function Inv.SearchSlots(src, item) return call('searchSlots', src, item) or {} end
function Inv.GetCount(src, item)    return call('getCount', src, item) or 0 end

-- server
function Inv.RegisterStash(id, label, slots, weight) return call('registerStash', id, label, slots, weight) end
function Inv.RegisterShop(name, data)                return call('registerShop', name, data) end
function Inv.SetMetadata(src, slot, metadata)        return call('setMetadata', src, slot, metadata) end
function Inv.RemoveItem(src, item, count)            return call('removeItem', src, item, count) end
function Inv.RegisterHook(event, cb, opts)           return call('registerHook', event, cb, opts) end
function Inv.RemoveHooks(id)                         return call('removeHooks', id) end
function Inv.AddItem(src, item, count)               return call('addItem', src, item, count) end
-- 'verified' | true | 'busy' | false, and nil when the adapter errored.
function Inv.OpenStashFor(src, stashId, cfg)         return call('openStashFor', src, stashId, cfg) end

-- No canCarry on the adapter (or it errored) -> let addItem decide.
function Inv.CanCarry(src, item, count)
  if not active.canCarry then return true end
  return call('canCarry', src, item, count) ~= false
end

-- Item name in `slot` of an inventory, for hooks that only send the slot.
function Inv.SlotItemName(src, inventoryId, slot)
  if not active.slotName then return nil end
  return call('slotName', src, inventoryId, slot)
end

-- true when the server tries to open container stashes first.
function Inv.ServerOpensStash() return active.openStashFor ~= nil end

-- true when the client can open a container stash itself.
function Inv.ClientOpensStash() return active.openStash ~= nil end

-- true when the inventory runs the shop itself; false -> built-in shop menu.
function Inv.HasShop() return active.openShop ~= nil end

-- Inventories exposing ox-style registerHook. origen documents swapItems,
-- buyItem and openInventory hooks. tgiann / codem MAY also support it —
-- add their id here once you've confirmed it on your build.
local HOOK_CAPABLE = { ox = true, origen = true }

-- true when the active inventory supports ox-style server hooks
function Inv.SupportsHooks() return HOOK_CAPABLE[Inv.system] == true and active.registerHook ~= nil end

-- client
-- cfg = { label, slots, weight } of the container.
function Inv.OpenStash(stashId, cfg)   return call('openStash', stashId, cfg) end
function Inv.OpenShop(shopType, id)    return call('openShop', shopType, id) end

-- Is an inventory on screen? The inventory's own answer when it has one,
-- otherwise "does any NUI hold the focus".
function Inv.IsInventoryOpen()
  if active.isInventoryOpen then
    local open = call('isInventoryOpen')
    if open ~= nil then return open end
  end
  return IsNuiFocused()
end

-- true when the inventory has a close call (and it was made).
function Inv.CloseInventory()
  if not active.closeInventory then return false end
  call('closeInventory')
  return true
end

CreateThread(function()
  print(('^2[Apex Backpack]^7 Inventory adapter: ^3%s^7'):format(Inv.system))
end)
