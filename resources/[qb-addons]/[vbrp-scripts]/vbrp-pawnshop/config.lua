Config = {}

-- ----------------------------------------------------------------------------
--  Ped / Target
-- ----------------------------------------------------------------------------
Config.Ped = {
    model    = 's_m_m_highsec_01',
    coords   = vector4(412.58, 314.45, 103.02, 205.0),
    scenario = 'WORLD_HUMAN_CLIPBOARD',
}

Config.Target = {
    distance = 2.5,
    label    = 'Open Pawn Shop',
    icon     = 'fas fa-gem',
}

-- ----------------------------------------------------------------------------
--  Shop
-- ----------------------------------------------------------------------------
Config.Shop = {
    title           = 'Vice Beach Pawn',
    subtitle        = 'Sell valuables for instant cash',
    maxSellQuantity = 1000,
    payoutAccount   = 'cash',   -- 'cash' or 'bank'
}

-- ----------------------------------------------------------------------------
--  Sellable items
--  Keys must match exact item names from qb-core / vbrp-scavenge.
--  Only items the player actually carries appear in the NUI.
-- ----------------------------------------------------------------------------
Config.Items = {
    -- ── Your original valuables ──────────────────────────────────────────
    goldbar       = { label = 'Gold Bar',       price = 850,  category = 'Precious Metals' },
    diamond       = { label = 'Diamond',        price = 1250, category = 'Gems' },
    jewelry       = { label = 'Jewelry',        price = 400,  category = 'Jewelry' },
    antique_coin  = { label = 'Antique Coin',   price = 175,  category = 'Collectibles' },
    rare_watch    = { label = 'Rare Watch',     price = 950,  category = 'Watches' },

    -- ── Scavenge rares ───────────────────────────────────────────────────
    goldchain     = { label = 'Gold Chain',     price = 275,  category = 'Jewelry' },
    diamond_ring  = { label = 'Diamond Ring',   price = 550,  category = 'Jewelry' },
    rolex         = { label = 'Rolex',          price = 650,  category = 'Watches' },
    tenkgoldchain = { label = '10k Gold Chain', price = 480,  category = 'Jewelry' },
    painkillers   = { label = 'Painkillers',    price = 35,   category = 'Misc' },

    -- ── Materials / scrap ────────────────────────────────────────────────
    metalscrap    = { label = 'Metal Scrap',    price = 6,    category = 'Materials' },
    aluminum      = { label = 'Aluminum',       price = 10,   category = 'Materials' },
    iron          = { label = 'Iron',           price = 12,   category = 'Materials' },
    copper        = { label = 'Copper',         price = 14,   category = 'Materials' },
    steel         = { label = 'Steel',          price = 16,   category = 'Materials' },
    plastic       = { label = 'Plastic',        price = 3,    category = 'Materials' },
    glass         = { label = 'Glass',          price = 4,    category = 'Materials' },
    rubber        = { label = 'Rubber',         price = 4,    category = 'Materials' },
    cardboard     = { label = 'Cardboard',      price = 2,    category = 'Materials' },
    tin_can       = { label = 'Tin Can',        price = 3,    category = 'Materials' },
    empty_bottle  = { label = 'Empty Bottle',   price = 2,    category = 'Materials' },

    -- ── Junk / consumables (low value) ───────────────────────────────────
    leftover_food = { label = 'Leftover Food',  price = 2,    category = 'Junk' },
    spoiled_food  = { label = 'Spoiled Food',   price = 1,    category = 'Junk' },
    lighter       = { label = 'Lighter',        price = 8,    category = 'Misc' },
    bandage       = { label = 'Bandage',        price = 12,   category = 'Misc' },
    rolling_paper = { label = 'Rolling Paper',  price = 3,    category = 'Misc' },

    -- ── Food / drinks (players can dump extras) ──────────────────────────
    sandwich      = { label = 'Sandwich',       price = 5,    category = 'Food' },
    tosti         = { label = 'Tosti',          price = 5,    category = 'Food' },
    beer          = { label = 'Beer',           price = 4,    category = 'Food' },
    water_bottle  = { label = 'Water Bottle',   price = 3,    category = 'Food' },
    kurkakola     = { label = 'Kurkakola',      price = 3,    category = 'Food' },
    coffee        = { label = 'Coffee',         price = 4,    category = 'Food' },
    twerks_candy  = { label = 'Twerks Candy',   price = 2,    category = 'Food' },
    snikkel_candy = { label = 'Snikkel Candy',  price = 2,    category = 'Food' },
}

-- ----------------------------------------------------------------------------
--  Logging (Discord webhook)
-- ----------------------------------------------------------------------------
Config.Logging = {
    enabled  = true,
    webhook  = '',           -- paste Discord webhook URL here
    username = 'VBRP Pawn Shop',
}
