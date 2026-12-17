-- Explicit per-vehicle prices. A price listed here is used exactly as written (no class multiplier, no bounds).
-- These cover classes where qb-core ships one flat placeholder price for every vehicle (aircraft, boats, trucks, ...)
-- and a few extreme outliers. Everything else is priced from the qb-core shared price, see Config.ClassMultiplier,
-- Config.RarityMultiplier and Config.ClassBounds in config.lua. Staff can change any price in game with /setvehicleprice.

Config.PriceOverrides = {
    -- outliers
    oppressor = 1250000, voltic2 = 1500000,

    -- planes
    microlight = 18000, dodo = 150000, duster = 85000, mammatus = 120000, velum = 240000, velum2 = 255000,
    seabreeze = 380000, cuban800 = 145000, stunt = 175000, vestra = 420000, luxor = 900000, luxor2 = 1400000,
    shamal = 1100000, miljet = 1500000, nimbus = 1600000, besra = 950000, titan = 1800000, mogul = 2400000,
    howard = 2100000, nokota = 2200000, rogue = 1900000, starling = 2800000, pyro = 2700000, hydra = 3200000,
    alphaz1 = 1500000, tula = 3000000, molotok = 3300000, bombushka = 4500000, volatol = 3500000,
    strikeforce = 4200000, avenger = 2600000, avenger2 = 2700000, raiju = 1800000, streamer216 = 950000,
    alkonost = 2600000, lazer = 3600000, cargoplane = 5000000, jet = 5500000, blimp = 1500000, blimp2 = 1500000,
    blimp3 = 1500000,

    -- helicopters
    conada2 = 450000, conada = 520000, seasparrow2 = 900000, annihilator2 = 2400000, seasparrow = 850000,
    akula = 3200000, hunter = 3300000, havok = 480000, volatus = 1100000, supervolito2 = 1300000,
    supervolito = 1200000, swift2 = 1500000, valkyrie = 2400000, savage = 2500000, swift = 1100000,
    annihilator = 1800000, cargobob2 = 1500000, skylift = 900000, maverick = 600000, frogger = 550000,
    frogger2 = 560000, cargobob = 1400000, cargobob3 = 1500000, seasparrow3 = 880000, buzzard = 1700000,
    buzzard2 = 600000,

    -- boats
    avisa = 90000, patrolboat = 220000, longfin = 180000, tug = 450000, toro = 120000, toro2 = 120000,
    submersible2 = 500000, speeder = 160000, speeder2 = 170000, tropic = 60000, tropic2 = 65000, suntrap = 40000,
    submersible = 450000, squalo = 80000, seashark = 12000, seashark3 = 14000, marquis = 350000, jetmax = 90000,
    dinghy = 20000, dinghy2 = 22000, dinghy3 = 25000, dinghy4 = 24000,

    -- industrial
    guardian = 90000, mixer2 = 70000, tiptruck2 = 80000, tiptruck = 65000, rubble = 75000, mixer = 60000,
    flatbed = 55000, dump = 150000, bulldozer = 110000, handler = 45000, cutter = 95000,

    -- commercial
    cerberus = 250000, pounder2 = 220000, mule4 = 90000, phantom3 = 190000, hauler2 = 175000, phantom2 = 200000,
    mule5 = 95000, stockade = 130000, pounder = 85000, phantom = 120000, packer = 110000, mule = 70000,
    hauler = 95000, biff = 90000, benson = 80000, phantom4 = 210000,

    -- utility
    slamtruck = 80000, caddy3 = 18000, caddy2 = 17000, utillitruck = 42000, utillitruck2 = 45000,
    utillitruck3 = 48000, tractor = 12000, tractor2 = 15000, tractor3 = 16000, towtruck = 55000, towtruck2 = 52000,
    scrap = 48000, sadler = 30000, ripley = 40000, mower = 8000, forklift = 14000, docktug = 18000, airtug = 16000,
    trailers5 = 25000, tvtrailer2 = 25000,

    -- open wheel
    openwheel1 = 850000, openwheel2 = 850000, formula = 900000, formula2 = 900000,

    -- emergency (only sold to Config.Categories emergency restrict.jobTypes)
    riot = 180000, riot2 = 190000, pbus = 140000, police = 55000, police2 = 60000, police3 = 65000, police4 = 50000,
    sheriff = 58000, sheriff2 = 62000, policeold1 = 45000, policeold2 = 45000, policet = 70000, policeb = 65000,
    polmav = 600000, ambulance = 80000, firetruk = 140000, lguard = 70000, seashark2 = 14000, pranger = 70000,
    fbi = 75000, fbi2 = 80000, predator = 220000, polgauntlet = 90000, police5 = 70000, polimpaler5 = 95000,
    polimpaler6 = 100000, poldominator10 = 140000, policet3 = 85000, polgreenwood = 90000, poldorado = 85000,

    -- service (hidden by default, priced in case a category is unhidden)
    brickade = 140000, brickade2 = 150000, pbus2 = 120000, wastelander = 85000, rallytruck = 120000, trash = 70000,
    trash2 = 72000, tourbus = 90000, taxi = 28000, rentalbus = 80000, coach = 110000, bus = 100000, airbus = 95000,
}

-- Rarity of a model, see Config.RarityMultiplier. Applies to calculated prices only. Models not listed are 'common'.
Config.Rarity = {
    -- supercars
    zentorno = 'rare', t20 = 'rare', osiris = 'rare', vagner = 'rare', autarch = 'rare', deveste = 'rare',
    tezeract = 'rare', reaper = 'rare', xa21 = 'rare', entity2 = 'exotic', taipan = 'exotic', tyrant = 'exotic',
    -- collectible classics
    ztype = 'uncommon', btype = 'uncommon', btype2 = 'rare', btype3 = 'uncommon', stingergt = 'uncommon',
    casco = 'uncommon', monroe = 'uncommon', jb700 = 'uncommon', coquette2 = 'uncommon',
}
