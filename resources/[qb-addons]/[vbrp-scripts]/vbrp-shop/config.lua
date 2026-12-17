Config = {}

-- Command and (optional) keybind. Keybind is OFF by default (set e.g. 'F5' to enable).
Config.Command = 'shop'
Config.Keybind = nil

-- Server side limits
Config.BuyRateLimit = { window = 10, max = 5 }      -- purchases per window (seconds)
Config.CatalogRateLimit = { window = 10, max = 8 }  -- catalogue refreshes per window
Config.MaxQtyDefault = 10                           -- default max quantity per purchase for 'item' products
Config.MaxQtyOther = 3                              -- default max for xp/rep/booster/package/special
Config.HistoryLimit = 60

-- Display names for tracks (UI only)
Config.TrackNames = {
    general = 'General', mining = 'Mining', refining = 'Refining', recycling = 'Recycling', lumber = 'Lumber',
    fishing = 'Fishing', construction = 'Construction', scrapyard = 'Scrapyard', salvage = 'Salvage',
    landscaping = 'Landscaping', trucking = 'Trucking', delivery = 'Delivery', farming = 'Farming',
    sanitation = 'Sanitation', courier = 'Courier', towing = 'Towing',
}
-- Durability given to unique (tool) items delivered by the shop (matches vbrp-minerefinery crafted tools)
Config.ToolDurability = {
    pickaxe = 100, jackhammer = 150, gem_cutting_kit = 100, felling_axe = 100, chainsaw = 150, fishing_rod = 100, hedge_trimmer = 100,
    mining_helmet = 100, mining_gloves = 100, mining_lantern = 100,
}
