Config = {}

Config.ChipItem = 'casinochips'   -- inventory item used as casino currency (already in qb-core shared/items.lua)
Config.OpenDistance = 3.0         -- the server rejects casino actions from further than this (metres) from the station

Config.Blip = {
    enabled = true,
    coords = vector3(925.3, 46.8, 80.1), -- Diamond Casino & Resort entrance
    sprite = 679,
    colour = 5,
    scale = 0.9,
    label = 'Diamond Casino',
}

------------------------------------------------------------
-- Stations
--
-- A station is a spot where a casino activity is offered. Staff place them in game by standing where the player should
-- stand and running  /addcasino <cashier|slots|blackjack|roulette> [label]  (admin). They are stored in the database and
-- appear for everyone immediately. /removecasino <id> and /listcasino manage them.
--
-- Stations can also be fixed here:
--   { id = 'cashier_main', type = 'cashier', label = 'Chip Cashier', coords = vector4(x, y, z, heading) }
------------------------------------------------------------

Config.Stations = {}

Config.StationTypes = {
    cashier   = { label = 'Chip Cashier', target = 'Open chip cashier', icon = 'fas fa-coins' },
    slots     = { label = 'Slot Machine', target = 'Play slots',        icon = 'fas fa-dice' },
    blackjack = { label = 'Blackjack',    target = 'Play blackjack',    icon = 'fas fa-diamond' },
    roulette  = { label = 'Roulette',     target = 'Play roulette',     icon = 'fas fa-circle-notch' },
}

------------------------------------------------------------
-- Cashier
------------------------------------------------------------

Config.Cashier = {
    buyPrice = 1,                -- dollars per chip when buying
    sellPrice = 1,               -- dollars paid per chip when cashing out (set below buyPrice for a cash-out fee)
    maxPerTransaction = 100000,  -- chips
    accounts = { cash = true, bank = true }, -- accounts chips can be bought with
}

------------------------------------------------------------
-- Slots
-- Three independent reels, each symbol drawn by weight. Three of a kind pays the symbol's multiplier, exactly two
-- cherries pay `twoCherries`. With these values the machine returns about 92.8% over time (7.2% house edge), with
-- roughly one spin in five paying. Change weights or pays and re-check the return before using them live.
------------------------------------------------------------

Config.Slots = {
    minBet = 10,
    maxBet = 1000,
    cooldownMs = 1500, -- minimum time between spins per player
    symbols = {
        { id = 'seven',  weight = 1 },
        { id = 'bar',    weight = 2 },
        { id = 'bell',   weight = 3 },
        { id = 'plum',   weight = 4 },
        { id = 'lemon',  weight = 5 },
        { id = 'cherry', weight = 5 },
    },
    pays = { seven = 225, bar = 68, bell = 28, plum = 14, lemon = 8, cherry = 5 }, -- three of a kind, x bet
    twoCherries = 3,                                                                -- exactly two cherries, x bet
}

------------------------------------------------------------
-- Blackjack
-- Dealer stands on all 17s, blackjack pays 3 to 2, double down on any first two cards. No splitting or insurance.
-- Cards are drawn from an unlimited shoe, so there is nothing to count.
------------------------------------------------------------

Config.Blackjack = {
    minBet = 50,
    maxBet = 5000,
    blackjackPays = 1.5,  -- profit multiplier for a natural blackjack
}

------------------------------------------------------------
-- Roulette (European, single zero)
------------------------------------------------------------

Config.Roulette = {
    minBet = 10,        -- per bet on the table
    maxBet = 2000,      -- per bet on the table
    maxTotal = 10000,   -- all bets of one spin together
}

------------------------------------------------------------
-- Round log: every round is written to the vbrp_casino_log table so staff can audit wins and losses
------------------------------------------------------------

Config.LogRounds = true
