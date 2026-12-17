-- ====================================================
-- Apex Backpack - Configuration File  (OPEN SOURCE)
-- ----------------------------------------------------
-- Everything in this file is safe to edit. It stays
-- open-source even in the escrowed build.
-- ====================================================

Config = {}

-- Locale / language: 'en' | 'pt' | 'es' | 'fr' | 'de'
Config.locale = 'en'

-- Framework detection: 'auto', 'esx', 'qbcore'
-- 'auto' will detect automatically which framework is running
-- VBRP: forced to QBCore (qb-core "Kakarot" fork).
Config.Framework = 'qbcore'

-- Inventory backend:
--   'auto' | 'ox' | 'qb' | 'ps' | 'lj' | 'qs' | 'tgiann' | 'codem' | 'origen'
-- 'auto' detects the running inventory. Only 'ox' (ox_inventory) is
-- officially verified; the others are ready-to-use adapters in
-- shared/inventory.lua that you should confirm on your server.
-- Adding another inventory is a one-liner there.
-- VBRP: forced to the qb-inventory adapter (APCode qb-inventory 2.x rework).
-- Its exports were checked against shared/inventory.lua (OpenInventory,
-- CreateInventory, GetInventory.isOpen, SetItemData(slot), CanAddItem,
-- AddItem, RemoveItem). Still unverified in game: only ox is vendor-verified.
Config.Inventory = 'qb'

-- ====================================================
-- UI THEME  (injected into the NUI on load)
-- The "brand" colour drives the whole interface ramp;
-- the rest are surfaces / text / semantic accents.
-- ====================================================
Config.theme = {
  brand        = '#1F5EFF',
  brandDark    = '#0048F0',
  bg           = '#0A0A0B',
  bgCard       = '#1A1A1B',
  bgRaised     = '#232325',
  bgSidebar    = '#131314',
  border       = '#1F1F21',
  borderHi     = '#2A2A2D',
  text         = '#F4F4F5',
  textSub      = 'rgba(244,244,245,.55)',
  info         = '#4E9CE5',
  success      = '#34C77B',
  warning      = '#E5A93C',
  error        = '#E5564B',
}

-- ====================================================
-- NOTIFICATIONS & TEXT UI
-- These feed shared/integrations.lua (also open source).
-- Pick a built-in provider below, or set provider = 'custom'
-- and implement Integrations.OnNotify (see integrations.lua)
-- to route notifications through ANY resource you want.
-- ====================================================
Config.notify = {
  -- 'auto'   -> match the detected framework/inventory
  -- 'ox'     -> ox_lib  (lib.notify)
  -- 'qb'     -> QBCore  (QBCore:Notify)
  -- 'esx'    -> ESX     (esx:showNotification)
  -- 'custom' -> only the Integrations.OnNotify hook (no built-in call)
  provider = 'qb',          -- VBRP: route through QBCore:Notify (same look as every other script)

  position = 'top-right',   -- ox_lib notify position
  duration = 5000,          -- default duration (ms)
  title    = 'Backpack',    -- default notification title
}

Config.textui = {
  position = 'left-center', -- ox_lib showTextUI position
  icon     = 'fas fa-suitcase-rolling',
}

-- ====================================================
-- WORLD PROP (visible backpack on the player's back)
-- ----------------------------------------------------
-- Defaults used by any backpack whose visual is type
-- 'prop' but doesn't override model / pos / rot itself.
-- ====================================================
Config.Prop = {
  enabled = true,
  model   = 'p_michael_backpack_s',
  pos     = { 0.07, -0.11, -0.05 },  -- attach offset on the spine bone (24818)
  rot     = { 0.0, 90.0, 175.0 },    -- attach rotation
}

-- ====================================================
-- STORE / SHOP
-- ----------------------------------------------------
-- One unified config. `ped`, `blip` and the interaction
-- settings are shared DEFAULTS; add as many shops as you
-- want under `locations`. Each location needs coords +
-- heading and may override ped / blip / useTarget /
-- interactionDistance individually.
-- ====================================================
Config.EnableStore = true

Config.Store = {
  -- Default NPC spawned at every shop.
  -- Set `ped = false` on a location to spawn no NPC there.
  ped = {
    model      = 'u_m_y_baygor',
    invincible = true,
    frozen     = true,
    canRagdoll = false,
  },

  -- Default map blip for every shop.
  -- Set `blip = false` on a location to hide its blip.
  blip = {
    sprite     = 850,
    color      = 18,
    scale      = 0.8,
    name       = 'Backpack Shop',
    display    = 4,
    shortRange = true,
  },

  -- Interaction defaults (overridable per location).
  useTarget           = false,  -- true = ox_target, false = [E] prompt. VBRP: KEEP false (ox_target is not installed)
  interactionDistance = 2.0,

  -- Inventories without a shop we can drive (origen, qb / ps / lj) sell
  -- through a built-in menu instead. It charges the first of these accounts that can pay
  -- (QBCore names; on ESX 'cash' is the 'money' account).
  accounts = { 'cash', 'bank' },

  -- One entry per physical shop. `coords` + `heading` are REQUIRED;
  -- `ped`, `blip`, `useTarget` and `interactionDistance` are optional
  -- per-location overrides of the defaults above.
  locations = {
    {
      coords  = vector3(399.507690, 96.725281, 101.481323),
      heading = 65.79,
    },

    -- Add more shops by copying the block above, e.g.:
    -- {
    --   coords    = vector3(25.70, -1347.30, 29.50),
    --   heading   = 270.0,
    --   blip      = { name = 'VIP Backpacks', color = 5 }, -- optional override
    --   useTarget = true,                                  -- optional override
    -- },
  },
}

-- ====================================================
-- RULES / ANTI-BUG
-- ----------------------------------------------------
-- These are enforced server-side through ox_inventory's
-- hook system. On inventories without hooks (qb/qs/...),
-- the acquire-time blocks are skipped and the shop block
-- is the main guard — see shared/inventory.lua.
-- ====================================================

-- Carry at most one backpack at a time.
-- Blocked at: shop purchase + acquiring a 2nd backpack into your
-- inventory (move/give/pickup) via the swapItems hook.
-- Set false to allow players to carry several backpacks (the lock
-- UI then asks which backpack a padlock/biometric applies to).
Config.OneBackpackOnly = false

-- Forbid placing a backpack/wallet INSIDE another backpack/wallet
-- (prevents infinite-nesting dupes & stuck containers).
Config.PreventNesting = true

-- Forbid stashing a backpack/wallet inside ANY external stash
-- (trunks, other players' stashes, etc.) so a locked container
-- can't be hidden/duplicated outside the owner's reach.
-- Set false to allow it. (ox_inventory only.)
Config.PreventStashingContainers = false

-- ====================================================
-- LOCK SYSTEM  (PIN padlock + biometric fingerprint)
-- Locks are applied by USING the matching item on a
-- backpack you are carrying. One lock per backpack.
-- ====================================================
Config.Lock = {
  pinLength          = 4,              -- digits on the PIN pad
  maxPinAttempts     = 3,              -- wrong tries before the UI closes
  fingerprintScanMs  = 2600,           -- scan animation length (ms)
  consumeOnApply     = true,           -- consume the lock item when applied

  padlockItem        = 'apex_padlock',      -- item that adds a PIN lock
  fingerprintItem    = 'apex_fingerprint',  -- item that adds a biometric lock
}

-- ====================================================
-- BACKPACKS  (escalating tiers)
-- ----------------------------------------------------
-- item      : ox_inventory item name (must exist in items.lua)
-- label     : display name
-- slots     : container slot count
-- weight    : max weight in grams (1000 = 1 kg)
-- image     : icon filename in ox_inventory/web/images
-- price     : shop price
-- canLock   : allow PIN / fingerprint locks on this tier
-- whitelist : OPTIONAL { 'item_a', 'item_b' } -> ONLY these allowed
-- blacklist : OPTIONAL { 'item_a' }           -> these are rejected
--             (use one or the other; whitelist wins if both set)
-- visual    : how the backpack shows on the player's back:
--   { type = 'prop',  model?, pos?, rot? }
--       A 3D object attached to the spine. model/pos/rot are optional;
--       omit them to use Config.Prop's defaults.
--   { type = 'clothing', drawable, texture, drawableFemale?, textureFemale? }
--       A ped component in slot 5 (the "bags / parachutes" slot). The
--       player's original slot-5 item is saved and restored on removal.
--       ⚠ The drawable/texture IDs depend on the ped model + installed
--       clothing packs — the values below are PLACEHOLDERS; tune them
--       in-game (female IDs fall back to the male IDs if omitted).
-- ====================================================
Config.Backpacks = {
  { item = 'apex_backpack_scout',    label = 'Scout Backpack',    slots = 12, weight = 15000, image = 'apex_backpack_scout.png',    price = 1500,  canLock = true,
    -- VBRP: was 'clothing' with placeholder drawable 81 (vendor says tune in game). A wrong
    -- drawable can show a random bag/parachute, so the safe vanilla prop is used instead.
    visual = { type = 'prop' } },

  { item = 'apex_backpack_ranger',   label = 'Ranger Backpack',   slots = 24, weight = 30000, image = 'apex_backpack_ranger.png',   price = 5000,  canLock = true,
    visual = { type = 'prop' } },  -- VBRP: was placeholder clothing drawable 82 (see Scout)

  { item = 'apex_backpack_raider',   label = 'Raider Backpack',   slots = 36, weight = 46000, image = 'apex_backpack_raider.png',   price = 12000, canLock = true,
    visual = { type = 'prop' } },

  { item = 'apex_backpack_nomad',    label = 'Nomad Backpack',    slots = 42, weight = 54000, image = 'apex_backpack_nomad.png',    price = 18000, canLock = true,
    visual = { type = 'prop' } },

  { item = 'apex_backpack_operator', label = 'Operator Backpack', slots = 60, weight = 80000, image = 'apex_backpack_operator.png', price = 40000, canLock = true,
    visual = { type = 'prop' },
    -- Example blacklist (kept commented):
    -- blacklist = { 'weapon_rpg', 'goldbar' },
  },
}

-- ====================================================
-- WALLET  (whitelist-only container)
-- Only the listed items can be stored inside. Adjust the
-- whitelist to match your server's cash / document items.
-- ====================================================
Config.Wallet = {
  item   = 'apex_wallet',
  label  = 'Wallet',
  slots  = 5,
  weight = 2000,
  image  = 'wallet.png',
  price  = 500,
  canLock = false,
  -- VBRP: item names that exist in qb-core shared/items.lua (the stock list
  -- used ox_inventory names). NOTE: on qb-inventory there are no ox hooks,
  -- so this whitelist is NOT enforced server-side (see report).
  whitelist = {
    'cash',
    'id_card',
    'driver_license',
    'weaponlicense',
    'lawyerpass',
    'bank_card',
    'phone',
  },
}

-- Items also offered in the shop (besides the backpacks + wallet).
-- Set price = nil to hide an entry from the shop. `label` is only shown by
-- the built-in shop menu (inventories like ox show their own item label).
Config.ShopExtras = {
  { item = 'apex_padlock',     price = 2500, label = 'Combination Padlock' },
  { item = 'apex_fingerprint', price = 7500, label = 'Biometric Lock' },
}

-- ====================================================
-- LOGGING
-- ====================================================
Config.Logging = {
  enabled = true,
  level = 'info',
  logToFile = true,
  logToConsole = true,
  logToDiscord = false,
  discordWebhook = '',
  logEvents = {
    backpack_open = true,
    backpack_close = true,
    pin_set = true,
    pin_change = true,
    pin_attempt = true,
    store_purchase = true,
    inventory_action = true,
    errors = true
  }
}

-- ====================================================
-- HELPERS (shared client + server)
-- ====================================================

-- Resolve an item name to its container config.
-- Returns: configEntry, kind ('backpack' | 'wallet') | nil
function Config.GetContainer(itemName)
  for _, bp in ipairs(Config.Backpacks) do
    if bp.item == itemName then return bp, 'backpack' end
  end
  if Config.Wallet and Config.Wallet.item == itemName then
    return Config.Wallet, 'wallet'
  end
  return nil, nil
end

-- Everything the shop sells, in display order: { { item, label, price } }.
-- Entries with price = nil are hidden.
function Config.GetShopItems()
  local list = {}
  for _, bp in ipairs(Config.Backpacks) do
    if bp.price then list[#list + 1] = { item = bp.item, label = bp.label, price = bp.price } end
  end
  if Config.Wallet and Config.Wallet.price then
    list[#list + 1] = { item = Config.Wallet.item, label = Config.Wallet.label, price = Config.Wallet.price }
  end
  for _, extra in ipairs(Config.ShopExtras or {}) do
    if extra.price then list[#list + 1] = { item = extra.item, label = extra.label or extra.item, price = extra.price } end
  end
  return list
end

-- True if the item name is any backpack tier.
function Config.IsBackpack(itemName)
  local _, kind = Config.GetContainer(itemName)
  return kind == 'backpack'
end

-- Decide whether an item is allowed inside a given container config.
-- Returns true (allowed) / false (rejected).
function Config.ItemAllowed(containerCfg, movedItem)
  if not containerCfg then return true end
  -- Never allow nesting another container if PreventNesting is on.
  if Config.PreventNesting and Config.GetContainer(movedItem) then
    return false
  end
  if containerCfg.whitelist then
    for _, allowed in ipairs(containerCfg.whitelist) do
      if allowed == movedItem then return true end
    end
    return false
  end
  if containerCfg.blacklist then
    for _, denied in ipairs(containerCfg.blacklist) do
      if denied == movedItem then return false end
    end
  end
  return true
end
