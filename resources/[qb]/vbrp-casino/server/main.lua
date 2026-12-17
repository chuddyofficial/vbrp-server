local QBCore = exports['qb-core']:GetCoreObject()

math.randomseed(os.time() + GetGameTimer())
for _ = 1, 8 do math.random() end -- discard the first few values of a fresh seed

local stations = {}   -- [id] = station, from config.lua and from the database
local sessions = {}   -- [source] = { stationId, type } the station the player opened; every action is checked against it
local hands = {}      -- [source] = blackjack hand in progress
local lastSpin = {}   -- [source] = GetGameTimer() of the last slot spin

------------------------------------------------------------
-- Helpers
------------------------------------------------------------

local function notify(src, message, kind)
    TriggerClientEvent('QBCore:Notify', src, message, kind or 'primary')
end

local function chipCount(src)
    return exports['qb-inventory']:GetItemCount(src, Config.ChipItem) or 0
end

local function takeChips(src, amount)
    return exports['qb-inventory']:RemoveItem(src, Config.ChipItem, amount, nil, 'casino-bet') == true
end

--- Pays winnings in chips. If the inventory refuses them (no free slot), the value is paid in cash instead so a win
--- can never disappear.
local function payChips(src, Player, amount)
    if amount <= 0 then return end
    if exports['qb-inventory']:AddItem(src, Config.ChipItem, amount, nil, {}, 'casino-win') then return end
    Player.Functions.AddMoney('cash', amount * Config.Cashier.sellPrice, 'casino-win-cash')
    notify(src, 'Your inventory is full, so your winnings were paid in cash.', 'primary')
end

local function isInteger(value)
    return type(value) == 'number' and value == math.floor(value)
end

local function logRound(Player, game, bet, payout, detail)
    if not Config.LogRounds then return end
    MySQL.insert('INSERT INTO vbrp_casino_log (citizenid, game, bet, payout, detail) VALUES (?, ?, ?, ?, ?)',
        { Player.PlayerData.citizenid, game, bet, payout, detail and json.encode(detail) or nil })
end

------------------------------------------------------------
-- Stations
------------------------------------------------------------

local function setupDatabase()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_casino_stations` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `type` ENUM('cashier','slots','blackjack','roulette') NOT NULL,
            `label` VARCHAR(60) NOT NULL,
            `x` FLOAT NOT NULL,
            `y` FLOAT NOT NULL,
            `z` FLOAT NOT NULL,
            `heading` FLOAT NOT NULL DEFAULT 0,
            `created_by` VARCHAR(50) DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `vbrp_casino_log` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `citizenid` VARCHAR(50) NOT NULL,
            `game` VARCHAR(20) NOT NULL,
            `bet` INT NOT NULL,
            `payout` INT NOT NULL,
            `detail` TEXT DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `citizenid` (`citizenid`),
            KEY `created_at` (`created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]])
end

local function loadStations()
    stations = {}

    for _, def in ipairs(Config.Stations) do
        if Config.StationTypes[def.type] then
            stations['cfg_' .. def.id] = {
                id = 'cfg_' .. def.id, type = def.type, label = def.label or Config.StationTypes[def.type].label,
                coords = def.coords, source = 'config',
            }
        end
    end

    local rows = MySQL.query.await('SELECT * FROM vbrp_casino_stations') or {}
    for _, row in ipairs(rows) do
        if Config.StationTypes[row.type] then
            stations['db_' .. row.id] = {
                id = 'db_' .. row.id, type = row.type, label = row.label,
                coords = vector4(row.x, row.y, row.z, row.heading), source = 'database', dbId = row.id,
            }
        end
    end
end

local function publicStations()
    local list = {}
    for _, station in pairs(stations) do
        local c = station.coords
        list[#list + 1] = { id = station.id, type = station.type, label = station.label, coords = { x = c.x, y = c.y, z = c.z, w = c.w } }
    end
    return list
end

local function syncClients()
    TriggerClientEvent('vbrp-casino:client:sync', -1, publicStations())
end

CreateThread(function()
    setupDatabase()
    loadStations()
    local count = 0
    for _ in pairs(stations) do count = count + 1 end
    print(('[vbrp-casino] %d station(s) loaded'):format(count))
    syncClients()
end)

QBCore.Functions.CreateCallback('vbrp-casino:server:getStations', function(_, cb)
    cb(publicStations())
end)

--- The station behind the player's open session, if they are still standing at it.
local function currentStation(src, wantedType)
    local session = sessions[src]
    if not session then return nil end
    if wantedType and session.type ~= wantedType then return nil end

    local station = stations[session.stationId]
    if not station then return nil end

    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    local c = station.coords
    if #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) > Config.OpenDistance + 1.5 then return nil end
    return station
end

local function money(Player)
    return { cash = Player.PlayerData.money.cash, bank = Player.PlayerData.money.bank }
end

RegisterNetEvent('vbrp-casino:server:open', function(stationId)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or type(stationId) ~= 'string' then return end

    local station = stations[stationId]
    if not station then return end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    local c = station.coords
    if #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) > Config.OpenDistance then return end

    sessions[src] = { stationId = stationId, type = station.type }

    TriggerClientEvent('vbrp-casino:client:open', src, {
        type = station.type,
        label = station.label,
        chips = chipCount(src),
        money = money(Player),
        limits = {
            slots = { min = Config.Slots.minBet, max = Config.Slots.maxBet, pays = Config.Slots.pays, twoCherries = Config.Slots.twoCherries },
            blackjack = { min = Config.Blackjack.minBet, max = Config.Blackjack.maxBet },
            roulette = { min = Config.Roulette.minBet, max = Config.Roulette.maxBet, total = Config.Roulette.maxTotal },
            cashier = {
                buyPrice = Config.Cashier.buyPrice, sellPrice = Config.Cashier.sellPrice,
                max = Config.Cashier.maxPerTransaction, accounts = Config.Cashier.accounts,
            },
        },
    })
end)

------------------------------------------------------------
-- Cashier
------------------------------------------------------------

QBCore.Functions.CreateCallback('vbrp-casino:server:buyChips', function(source, cb, amount, account)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not currentStation(src, 'cashier') then return cb({ success = false, message = 'You are not at the cashier.' }) end
    if not isInteger(amount) or amount < 1 or amount > Config.Cashier.maxPerTransaction then
        return cb({ success = false, message = 'Enter a valid amount of chips.' })
    end
    if not Config.Cashier.accounts[account] then return cb({ success = false, message = 'Choose how to pay.' }) end

    local cost = amount * Config.Cashier.buyPrice
    if (Player.PlayerData.money[account] or 0) < cost then
        return cb({ success = false, message = 'Not enough money in that account.' })
    end

    if not Player.Functions.RemoveMoney(account, cost, 'casino-chips') then
        return cb({ success = false, message = 'Payment failed.' })
    end

    if not exports['qb-inventory']:AddItem(src, Config.ChipItem, amount, nil, {}, 'casino-buy') then
        Player.Functions.AddMoney(account, cost, 'casino-chips-refund')
        return cb({ success = false, message = 'You cannot carry the chips. You were not charged.' })
    end

    logRound(Player, 'cashier', cost, 0, { action = 'buy', chips = amount, account = account })
    cb({ success = true, message = ('Bought %d chips for $%d.'):format(amount, cost), chips = chipCount(src), money = money(Player) })
end)

QBCore.Functions.CreateCallback('vbrp-casino:server:sellChips', function(source, cb, amount)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not currentStation(src, 'cashier') then return cb({ success = false, message = 'You are not at the cashier.' }) end
    if not isInteger(amount) or amount < 1 or amount > Config.Cashier.maxPerTransaction then
        return cb({ success = false, message = 'Enter a valid amount of chips.' })
    end

    if chipCount(src) < amount then return cb({ success = false, message = 'You do not have that many chips.' }) end
    if not takeChips(src, amount) then return cb({ success = false, message = 'Could not take the chips.' }) end

    local cash = math.floor(amount * Config.Cashier.sellPrice)
    Player.Functions.AddMoney('cash', cash, 'casino-cashout')
    logRound(Player, 'cashier', 0, cash, { action = 'sell', chips = amount })
    cb({ success = true, message = ('Cashed out %d chips for $%d.'):format(amount, cash), chips = chipCount(src), money = money(Player) })
end)

------------------------------------------------------------
-- Slots
------------------------------------------------------------

local slotTotalWeight = 0
for _, symbol in ipairs(Config.Slots.symbols) do slotTotalWeight = slotTotalWeight + symbol.weight end

local function pickSymbol()
    local roll = math.random(slotTotalWeight)
    local running = 0
    for _, symbol in ipairs(Config.Slots.symbols) do
        running = running + symbol.weight
        if roll <= running then return symbol.id end
    end
    return Config.Slots.symbols[1].id
end

QBCore.Functions.CreateCallback('vbrp-casino:server:spin', function(source, cb, bet)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not currentStation(src, 'slots') then return cb({ success = false, message = 'You are not at a slot machine.' }) end
    if not isInteger(bet) or bet < Config.Slots.minBet or bet > Config.Slots.maxBet then
        return cb({ success = false, message = ('Bets are %d to %d chips.'):format(Config.Slots.minBet, Config.Slots.maxBet) })
    end

    local now = GetGameTimer()
    if lastSpin[src] and (now - lastSpin[src]) < Config.Slots.cooldownMs then
        return cb({ success = false, message = 'Slow down.' })
    end
    if chipCount(src) < bet then return cb({ success = false, message = 'You do not have enough chips.' }) end
    if not takeChips(src, bet) then return cb({ success = false, message = 'Could not take the bet.' }) end
    lastSpin[src] = now

    local reels = { pickSymbol(), pickSymbol(), pickSymbol() }
    local multiplier = 0
    if reels[1] == reels[2] and reels[2] == reels[3] then
        multiplier = Config.Slots.pays[reels[1]] or 0
    else
        local cherries = 0
        for _, symbol in ipairs(reels) do
            if symbol == 'cherry' then cherries = cherries + 1 end
        end
        if cherries == 2 then multiplier = Config.Slots.twoCherries end
    end

    local payout = bet * multiplier
    payChips(src, Player, payout)
    logRound(Player, 'slots', bet, payout, { reels = reels })

    cb({ success = true, reels = reels, multiplier = multiplier, win = payout, chips = chipCount(src) })
end)

------------------------------------------------------------
-- Blackjack
------------------------------------------------------------

local function newCard()
    return { rank = math.random(1, 13), suit = math.random(1, 4) }
end

local function handValue(cards)
    local total, aces = 0, 0
    for _, card in ipairs(cards) do
        if card.rank == 1 then
            total = total + 11
            aces = aces + 1
        elseif card.rank >= 10 then
            total = total + 10
        else
            total = total + card.rank
        end
    end
    while total > 21 and aces > 0 do
        total = total - 10
        aces = aces - 1
    end
    return total
end

local function isNatural(cards)
    return #cards == 2 and handValue(cards) == 21
end

local function handState(hand, reveal)
    return {
        bet = hand.bet,
        player = hand.player,
        playerValue = handValue(hand.player),
        dealer = reveal and hand.dealer or { hand.dealer[1] },
        dealerValue = reveal and handValue(hand.dealer) or nil,
        hidden = not reveal,
        canDouble = not hand.finished and #hand.player == 2 and not hand.doubled,
        finished = hand.finished,
        outcome = hand.outcome,
        payout = hand.payout,
    }
end

--- Plays out the dealer (stands on all 17s), pays the player and closes the hand.
local function finishHand(src, Player, hand)
    local playerValue = handValue(hand.player)

    local outcome
    if playerValue > 21 then
        outcome = 'bust'
    elseif isNatural(hand.player) and isNatural(hand.dealer) then
        outcome = 'push'
    elseif isNatural(hand.player) then
        outcome = 'blackjack'
    elseif isNatural(hand.dealer) then
        outcome = 'lose'
    else
        while handValue(hand.dealer) < 17 do hand.dealer[#hand.dealer + 1] = newCard() end
        local dealerValue = handValue(hand.dealer)
        if dealerValue > 21 or playerValue > dealerValue then outcome = 'win'
        elseif playerValue == dealerValue then outcome = 'push'
        else outcome = 'lose' end
    end

    local payout = 0
    if outcome == 'win' then payout = hand.bet * 2
    elseif outcome == 'blackjack' then payout = hand.bet + math.floor(hand.bet * Config.Blackjack.blackjackPays)
    elseif outcome == 'push' then payout = hand.bet end

    hand.finished, hand.outcome, hand.payout = true, outcome, payout
    payChips(src, Player, payout)
    logRound(Player, 'blackjack', hand.bet, payout, { outcome = outcome, player = handValue(hand.player), dealer = handValue(hand.dealer) })
    hands[src] = nil
end

local function blackjackReply(src, hand)
    return { success = true, state = handState(hand, hand.finished), chips = chipCount(src) }
end

QBCore.Functions.CreateCallback('vbrp-casino:server:blackjackDeal', function(source, cb, bet)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not currentStation(src, 'blackjack') then return cb({ success = false, message = 'You are not at a blackjack table.' }) end
    if hands[src] then return cb({ success = false, message = 'Finish your current hand first.' }) end
    if not isInteger(bet) or bet < Config.Blackjack.minBet or bet > Config.Blackjack.maxBet then
        return cb({ success = false, message = ('Bets are %d to %d chips.'):format(Config.Blackjack.minBet, Config.Blackjack.maxBet) })
    end
    if chipCount(src) < bet then return cb({ success = false, message = 'You do not have enough chips.' }) end
    if not takeChips(src, bet) then return cb({ success = false, message = 'Could not take the bet.' }) end

    local hand = { bet = bet, player = { newCard(), newCard() }, dealer = { newCard(), newCard() }, finished = false, doubled = false }
    hands[src] = hand

    -- a natural on either side settles the hand straight away
    if isNatural(hand.player) or isNatural(hand.dealer) then finishHand(src, Player, hand) end

    local reply = blackjackReply(src, hand)
    reply.state = handState(hand, hand.finished)
    cb(reply)
end)

QBCore.Functions.CreateCallback('vbrp-casino:server:blackjackAction', function(source, cb, action)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local hand = hands[src]
    if not Player or not hand or not currentStation(src, 'blackjack') then
        return cb({ success = false, message = 'There is no hand in progress.' })
    end

    if action == 'hit' then
        hand.player[#hand.player + 1] = newCard()
        local value = handValue(hand.player)
        if value >= 21 then finishHand(src, Player, hand) end
    elseif action == 'stand' then
        finishHand(src, Player, hand)
    elseif action == 'double' then
        if #hand.player ~= 2 or hand.doubled then return cb({ success = false, message = 'You can only double on your first two cards.' }) end
        if chipCount(src) < hand.bet then return cb({ success = false, message = 'You do not have enough chips to double.' }) end
        if not takeChips(src, hand.bet) then return cb({ success = false, message = 'Could not take the bet.' }) end
        hand.bet = hand.bet * 2
        hand.doubled = true
        hand.player[#hand.player + 1] = newCard()
        finishHand(src, Player, hand)
    else
        return cb({ success = false, message = 'Unknown action.' })
    end

    local reply = blackjackReply(src, hand)
    reply.state = handState(hand, hand.finished)
    cb(reply)
end)

------------------------------------------------------------
-- Roulette (European, single zero)
------------------------------------------------------------

local RED = {
    [1] = true, [3] = true, [5] = true, [7] = true, [9] = true, [12] = true, [14] = true, [16] = true, [18] = true,
    [19] = true, [21] = true, [23] = true, [25] = true, [27] = true, [30] = true, [32] = true, [34] = true, [36] = true,
}

--- Chips returned for one bet, including the stake. 0 means the bet lost.
local function rouletteReturn(bet, number)
    local t, v, a = bet.type, bet.value, bet.amount
    if t == 'straight' then return number == v and a * 36 or 0
    elseif t == 'red' then return RED[number] and a * 2 or 0
    elseif t == 'black' then return (number ~= 0 and not RED[number]) and a * 2 or 0
    elseif t == 'odd' then return (number ~= 0 and number % 2 == 1) and a * 2 or 0
    elseif t == 'even' then return (number ~= 0 and number % 2 == 0) and a * 2 or 0
    elseif t == 'low' then return (number >= 1 and number <= 18) and a * 2 or 0
    elseif t == 'high' then return number >= 19 and a * 2 or 0
    elseif t == 'dozen' then return (number >= 1 and math.ceil(number / 12) == v) and a * 3 or 0
    elseif t == 'column' then return (number >= 1 and ((number - 1) % 3) + 1 == v) and a * 3 or 0 end
    return 0
end

local OUTSIDE_BETS = { red = true, black = true, odd = true, even = true, low = true, high = true }

--- Validates what the client sent. Returns the cleaned bets and their total, or nil and a message.
local function cleanRouletteBets(bets)
    if type(bets) ~= 'table' or #bets < 1 or #bets > 40 then return nil, 'Place at least one bet.' end

    local clean, total = {}, 0
    for _, bet in ipairs(bets) do
        if type(bet) ~= 'table' or not isInteger(bet.amount) then return nil, 'Invalid bet.' end
        if bet.amount < Config.Roulette.minBet or bet.amount > Config.Roulette.maxBet then
            return nil, ('Each bet is %d to %d chips.'):format(Config.Roulette.minBet, Config.Roulette.maxBet)
        end

        local valid = false
        if bet.type == 'straight' then valid = isInteger(bet.value) and bet.value >= 0 and bet.value <= 36
        elseif bet.type == 'dozen' or bet.type == 'column' then valid = isInteger(bet.value) and bet.value >= 1 and bet.value <= 3
        else valid = OUTSIDE_BETS[bet.type] == true end
        if not valid then return nil, 'Invalid bet.' end

        clean[#clean + 1] = { type = bet.type, value = bet.value, amount = bet.amount }
        total = total + bet.amount
    end

    if total > Config.Roulette.maxTotal then
        return nil, ('The table limit is %d chips per spin.'):format(Config.Roulette.maxTotal)
    end
    return clean, total
end

QBCore.Functions.CreateCallback('vbrp-casino:server:rouletteSpin', function(source, cb, bets)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or not currentStation(src, 'roulette') then return cb({ success = false, message = 'You are not at the roulette table.' }) end

    local clean, total = cleanRouletteBets(bets)
    if not clean then return cb({ success = false, message = total }) end

    if chipCount(src) < total then return cb({ success = false, message = 'You do not have enough chips.' }) end
    if not takeChips(src, total) then return cb({ success = false, message = 'Could not take the bets.' }) end

    local number = math.random(0, 36)
    local payout = 0
    for _, bet in ipairs(clean) do
        bet.returned = rouletteReturn(bet, number)
        payout = payout + bet.returned
    end

    payChips(src, Player, payout)
    logRound(Player, 'roulette', total, payout, { number = number, bets = #clean })

    cb({
        success = true,
        number = number,
        color = number == 0 and 'green' or (RED[number] and 'red' or 'black'),
        bet = total,
        payout = payout,
        chips = chipCount(src),
    })
end)

------------------------------------------------------------
-- Closing, leaving
------------------------------------------------------------

--- Closing the table in the middle of a hand plays it out as a stand, so walking away never dodges a loss.
local function settleAndClose(src)
    local hand = hands[src]
    if hand and not hand.finished then
        local Player = QBCore.Functions.GetPlayer(src)
        if Player then finishHand(src, Player, hand) end
        hands[src] = nil
    end
    sessions[src] = nil
end

RegisterNetEvent('vbrp-casino:server:close', function()
    settleAndClose(source)
end)

AddEventHandler('playerDropped', function()
    local src = source
    -- the stake of an unfinished hand is forfeited, the player is gone
    hands[src] = nil
    sessions[src] = nil
    lastSpin[src] = nil
end)

------------------------------------------------------------
-- Staff commands
------------------------------------------------------------

QBCore.Commands.Add('addcasino', 'Place a casino station where you stand (Admin Only)', {
    { name = 'type', help = 'cashier, slots, blackjack or roulette' },
    { name = 'label', help = 'Display name (optional)' },
}, true, function(source, args)
    local stationType = args[1]
    if not Config.StationTypes[stationType] then return notify(source, 'Type must be cashier, slots, blackjack or roulette.', 'error') end

    local labelParts = {}
    for i = 2, #args do labelParts[#labelParts + 1] = args[i] end
    local label = #labelParts > 0 and table.concat(labelParts, ' '):sub(1, 60) or Config.StationTypes[stationType].label

    local ped = GetPlayerPed(source)
    local pos, heading = GetEntityCoords(ped), GetEntityHeading(ped)
    local Player = QBCore.Functions.GetPlayer(source)

    local id = MySQL.insert.await('INSERT INTO vbrp_casino_stations (type, label, x, y, z, heading, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { stationType, label, pos.x, pos.y, pos.z, heading, Player and Player.PlayerData.citizenid or 'console' })

    loadStations()
    syncClients()
    notify(source, ('%s placed here (id %s).'):format(label, tostring(id)), 'success')
end, 'admin')

QBCore.Commands.Add('removecasino', 'Remove a casino station (Admin Only)', {
    { name = 'id', help = 'Station id from /listcasino' },
}, true, function(source, args)
    local station = stations['db_' .. tostring(args[1])]
    if not station then return notify(source, 'No station with that id (config stations are edited in config.lua).', 'error') end

    MySQL.query.await('DELETE FROM vbrp_casino_stations WHERE id = ?', { station.dbId })
    loadStations()
    syncClients()
    notify(source, ('Station %s removed.'):format(args[1]), 'success')
end, 'admin')

QBCore.Commands.Add('listcasino', 'List casino stations (Admin Only)', {}, false, function(source)
    local lines = {}
    for _, station in pairs(stations) do
        lines[#lines + 1] = ('%s %s'):format(station.id:gsub('^db_', ''), station.type)
    end
    table.sort(lines)
    notify(source, #lines > 0 and table.concat(lines, ', ') or 'No stations placed.', 'primary')
end, 'admin')
