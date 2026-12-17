-- ============================================================================
--  vbrp-scavenge: items to merge into qb-core/shared/items.lua
--  NOT listed in fxmanifest.lua - this file is only for the owner to copy from.
--  Paste the four entries below into the QBCore.Shared.Items table (same format as the others),
--  then restart qb-core (or the server) and restart vbrp-scavenge.
--
--  Until they are merged the resource still runs: loot entries that use a missing item are
--  skipped at startup and a warning is printed to the console.
--
--  ICONS (qb-inventory/html/images):
--    tin_can        -> reuses existing metalscrap.png (ideal: a dedicated tin_can.png, then change `image`)
--    cardboard      -> NEW ICON NEEDED: cardboard.png (uses existing placeholder.png until it exists)
--    leftover_food  -> reuses existing sandwich.png
--    spoiled_food   -> NEW ICON NEEDED: spoiled_food.png (uses existing placeholder.png until it exists)
--  Both existing images were verified to exist in qb-inventory/html/images.
-- ============================================================================

    tin_can                      = { name = 'tin_can', label = 'Tin Can', weight = 50, type = 'item', image = 'metalscrap.png', unique = false, useable = false, shouldClose = false, description = 'A crushed tin can. Worth something as scrap if you collect enough of them' },
    cardboard                    = { name = 'cardboard', label = 'Cardboard', weight = 80, type = 'item', image = 'placeholder.png', unique = false, useable = false, shouldClose = false, description = 'Flattened cardboard. Recyclable, if you can be bothered' },
    leftover_food                = { name = 'leftover_food', label = 'Leftover Food', weight = 200, type = 'item', image = 'sandwich.png', unique = false, useable = true, shouldClose = true, description = 'Somebody else\'s takeaway. Not great, but it fills a gap. You might regret it' },
    spoiled_food                 = { name = 'spoiled_food', label = 'Spoiled Food', weight = 150, type = 'item', image = 'placeholder.png', unique = false, useable = false, shouldClose = false, description = 'Mouldy and well past its best. Definitely do not eat this' },
