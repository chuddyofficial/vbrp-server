-- VBRP addon vehicles: every car in resources\[qb-vehicles]\[Autos]. Loaded after shared/vehicles.lua.
-- Entries are marked addon = true so vbrp-dealership (Config.AddonOnly) can sell only these and none of the base GTA V cars.
-- To add a new addon car: add a line here (model = the spawn name from its vehicles.meta), price in dollars.
-- Prices are used as written by the dealership (inside its class bounds); /setvehicleprice still overrides in game.

local AddonVehicles = {
    { model = '124spider', name = '124 Spider', brand = 'Abarth', price = 42000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Abarth_124
    { model = '155q4', name = '155 Q4', brand = 'Alfa Romeo', price = 32000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- AlfaRomeo_155_Q4
    { model = 'aqv', name = 'Giulia Quadrifoglio', brand = 'Alfa Romeo', price = 78000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- AlfaRomeo_Giulia
    { model = 'db11', name = 'DB11', brand = 'Aston Martin', price = 205000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- AstonMartin_DB11
    { model = 'ast', name = 'Vanquish', brand = 'Aston Martin', price = 295000, category = 'super', type = 'automobile', shop = 'pdm' }, -- AstonMartin_Vanquish
    { model = 'vantage', name = 'Vantage', brand = 'Aston Martin', price = 155000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- AstonMartin_Vantage
    { model = 'a6', name = 'A6 (2020)', brand = 'Audi', price = 68000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Audi_A6_2020
    { model = 'a8lfsi', name = 'A8L FSI', brand = 'Audi', price = 82000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Audi_A8_LFSI
    { model = 'q820', name = 'Q8 (2020)', brand = 'Audi', price = 88000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Audi_Q8_2020
    { model = 'r820', name = 'R8 (2020)', brand = 'Audi', price = 185000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Audi_R8_2020
    { model = 'rs318', name = 'RS3 (2018)', brand = 'Audi', price = 58000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Audi_Rs3_2018
    { model = 'audirs4', name = 'RS4 (2001)', brand = 'Audi', price = 28000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Audi_RS4_2001
    { model = 'rs5', name = 'RS5', brand = 'Audi', price = 78000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Audi_RS5
    { model = 'rs62', name = 'RS6 (2020)', brand = 'Audi', price = 125000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Audi_RS6_2020
    { model = '2013rs7', name = 'RS7 (2013)', brand = 'Audi', price = 98000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Audi_Rs7_2013
    { model = 's3sedan', name = 'S3 Sedan (2017)', brand = 'Audi', price = 44000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Audi_s3_2017
    { model = 's8d2', name = 'S8 (1998)', brand = 'Audi', price = 22000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Audi_S8_1998
    { model = 'ttrs', name = 'TT RS (2010)', brand = 'Audi', price = 52000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Audi_TTRS_2010
    { model = 'bentaygast', name = 'Bentayga ST', brand = 'Bentley', price = 198000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Bentley_Bentayga
    { model = 'ben17', name = 'Continental GT (2017)', brand = 'Bentley', price = 215000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Bentley_Continental_GT_2017
    { model = 'bmwe38', name = '750i (E38)', brand = 'BMW', price = 18000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- BMW_750i_e38
    { model = '750li', name = '750Li (G01)', brand = 'BMW', price = 112000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- BMW_750Li_G01
    { model = '17m760i', name = 'M760Li (2017)', brand = 'BMW', price = 155000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- BMW_760LiM_2017
    { model = 'e21', name = '323i (E21)', brand = 'BMW', price = 24000, category = 'sportsclassics', type = 'automobile', shop = 'pdm' }, -- BMW_E21
    { model = 'bmw1er', name = '1M Coupe (E82)', brand = 'BMW', price = 52000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- BMW_E82_M1
    { model = 'i8', name = 'i8', brand = 'BMW', price = 148000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_i8
    { model = 'm135i', name = 'M135i', brand = 'BMW', price = 46000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- BMW_M135i
    { model = 'm2f22', name = 'M2 (F22)', brand = 'BMW', price = 64000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- BMW_m2_F22
    { model = 'm3e30', name = 'M3 (E30)', brand = 'BMW', price = 42000, category = 'sportsclassics', type = 'automobile', shop = 'pdm' }, -- BMW_M3_e30
    { model = 'e46', name = 'M3 (E46)', brand = 'BMW', price = 38000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_m3_E46
    { model = 'e92', name = 'M3 (E92)', brand = 'BMW', price = 56000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M3_E92
    { model = 'm3f80', name = 'M3 (F80)', brand = 'BMW', price = 72000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_m3_F80
    { model = 'bmwm4', name = 'M4 (2020)', brand = 'BMW', price = 88000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_2020
    { model = 'f82', name = 'M4 (F82)', brand = 'BMW', price = 74000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'f82st', name = 'M4 (F82) Street', brand = 'BMW', price = 78000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'f82duke', name = 'M4 (F82) Duke', brand = 'BMW', price = 82000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'f824slw', name = '4 Series LW', brand = 'BMW', price = 80000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'f82lw', name = 'M4 (F82) LW', brand = 'BMW', price = 84000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'f82hs', name = 'M4 (F82) Lucrativ', brand = 'BMW', price = 86000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_M4_F82
    { model = 'm5e60', name = 'M5 (E60)', brand = 'BMW', price = 44000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_m5_E60
    { model = 'm5', name = 'M5 (F10)', brand = 'BMW', price = 78000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- BMW_m5_F10
    { model = 'bmwm5f90', name = 'M5 Competition (F90)', brand = 'BMW', price = 128000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_m5_F90_Competition
    { model = 'm6f13', name = 'M6 (F13)', brand = 'BMW', price = 112000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- BMW_m6_F13
    { model = 'bmwm8', name = 'M8 Competition', brand = 'BMW', price = 168000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_m8_Competition
    { model = 'x6mf16', name = 'X6 M (F16)', brand = 'BMW', price = 118000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- BMW_X6m_F16
    { model = 'z4bmw', name = 'Z4 (2019)', brand = 'BMW', price = 68000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- BMW_z4_2019
    { model = 'chiron', name = 'Chiron', brand = 'Bugatti', price = 2400000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Bugatti_Chiron
    { model = 'bug09', name = 'Veyron (2009)', brand = 'Bugatti', price = 1650000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Bugatti_Veyron_2009
    { model = 'ctsv16', name = 'CTS-V (2016)', brand = 'Cadillac', price = 88000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Cadillac_CTSV_2016
    { model = 'gmt900escalade', name = 'Escalade (GMT900)', brand = 'Cadillac', price = 72000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Cadillac_GMT900_Escalade
    { model = 'camaro_ss', name = 'Camaro SS (1969)', brand = 'Chevrolet', price = 52000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- CamaroSS_1969
    { model = 'zl12017', name = 'Camaro ZL1 (2017)', brand = 'Chevrolet', price = 78000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Chevrolet_Camaro_Zl1_2017
    { model = 'checol17', name = 'Colorado (2017)', brand = 'Chevrolet', price = 34000, category = 'offroad', type = 'automobile', shop = 'pdm' }, -- Chevrolet_Colorado_2017
    { model = 'vega', name = 'Vega GT (1971)', brand = 'Chevrolet', price = 22000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Chevrolet_Vega_GT_1971
    { model = 'c7', name = 'Corvette C7', brand = 'Chevrolet', price = 88000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Corvette_C7
    { model = 'stingray', name = 'Corvette C8 Stingray', brand = 'Chevrolet', price = 98000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Corvette_C8
    { model = 'corvettezr1', name = 'Corvette ZR1', brand = 'Chevrolet', price = 142000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Corvette_ZR1
    { model = '16challenger', name = 'Challenger (2016)', brand = 'Dodge', price = 58000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Dodge_Challenger_2016
    { model = '69charger', name = 'Charger (1969)', brand = 'Dodge', price = 68000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Dodge_Charger_1969
    { model = '16charger', name = 'Charger Hellcat (2016)', brand = 'Dodge', price = 72000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Dodge_Charger_2016
    { model = 'demon', name = 'Challenger Demon', brand = 'Dodge', price = 98000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Dodge_Demon
    { model = 'ram2500', name = 'Ram 2500', brand = 'Dodge', price = 58000, category = 'offroad', type = 'automobile', shop = 'pdm' }, -- Dodge_RAM_2500
    { model = 'viper', name = 'Viper TA', brand = 'Dodge', price = 98000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Dodge_Viper_GTS
    { model = 'acr', name = 'Viper ACR', brand = 'Dodge', price = 125000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Dodge_Viper_GTS
    { model = '458it', name = '458 Italia', brand = 'Ferrari', price = 265000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_458
    { model = '488gtb', name = '488 GTB', brand = 'Ferrari', price = 315000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_488GTB
    { model = 'f812', name = '812 Superfast', brand = 'Ferrari', price = 395000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_812
    { model = 'fc15', name = 'California T (2015)', brand = 'Ferrari', price = 215000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Ferrari_California_2015_Cabrio
    { model = 'f12ber', name = 'F12 Berlinetta', brand = 'Ferrari', price = 335000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_F12_Berlinetta
    { model = 'f430s', name = 'F430 Scuderia', brand = 'Ferrari', price = 205000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_F430s
    { model = 'aperta', name = 'LaFerrari Aperta', brand = 'Ferrari', price = 2200000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_Laferrari_Aperta
    { model = 'pista', name = '488 Pista', brand = 'Ferrari', price = 365000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_Pista_Cabrio
    { model = 'pistas', name = '488 Pista Spider', brand = 'Ferrari', price = 395000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ferrari_Pista_Cabrio
    { model = 'fairlane66', name = 'Fairlane 500 (1966)', brand = 'Ford', price = 32000, category = 'sportsclassics', type = 'automobile', shop = 'pdm' }, -- Ford_Fair_500
    { model = 'focusrs', name = 'Focus RS (2017)', brand = 'Ford', price = 44000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Ford_Focus_RS_2017
    { model = 'fgt', name = 'GT (2005)', brand = 'Ford', price = 265000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ford_GT_2005
    { model = 'gt17', name = 'GT (2017)', brand = 'Ford', price = 495000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Ford_GT_2017
    { model = 'mustang65', name = 'Mustang (1965)', brand = 'Ford', price = 48000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Ford_Mustang_1965
    { model = 'mustang19', name = 'Mustang GT (2019)', brand = 'Ford', price = 54000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Ford_Mustang_2019
    { model = 'gxraptor', name = 'F-150 Raptor (2017)', brand = 'Ford', price = 78000, category = 'offroad', type = 'automobile', shop = 'pdm' }, -- Ford_Raptor_2017
    { model = 'fk8', name = 'Civic Type R (2017)', brand = 'Honda', price = 42000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Honda_Civic_TypeR_2017
    { model = 'dc5', name = 'Integra Type R (DC5)', brand = 'Honda', price = 32000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Honda_Integra_DC5
    { model = 'nc1', name = 'NSX (2017)', brand = 'Honda', price = 168000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Honda_NSX_2017
    { model = 'ap2', name = 'S2000', brand = 'Honda', price = 34000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Honda_S2000
    { model = 'veln', name = 'Veloster N', brand = 'Hyundai', price = 34000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Hyundai_Veloster_N
    { model = '96impala', name = 'Impala SS (1996)', brand = 'Chevrolet', price = 24000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Impala_1996_SS
    { model = 'fpace', name = 'F-Pace', brand = 'Jaguar', price = 76000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Jaguar_Fpace
    { model = 'xkgt', name = 'XKR-S GT', brand = 'Jaguar', price = 138000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Jaguar_XK-GT
    { model = 'srt8', name = 'Grand Cherokee SRT8', brand = 'Jeep', price = 68000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Jeep_Grand_Cherokee_Srt8
    { model = 'srt8b', name = 'Grand Cherokee SRT8 Black', brand = 'Jeep', price = 70000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Jeep_Grand_Cherokee_Srt8
    { model = 'jp12', name = 'Wrangler (2012)', brand = 'Jeep', price = 38000, category = 'offroad', type = 'automobile', shop = 'pdm' }, -- Jeep_Wrangler_2012
    { model = 'agera2011', name = 'Agera (2011)', brand = 'Koenigsegg', price = 1650000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Koenigsegg_Agera_2011
    { model = 'ccx', name = 'CCX', brand = 'Koenigsegg', price = 1150000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Koenigsegg_CCX
    { model = 'regera16', name = 'Regera', brand = 'Koenigsegg', price = 2000000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Koenigsegg_Regera_2016
    { model = 'rmodlp750', name = 'Aventador SV', brand = 'Lamborghini', price = 525000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_AventadorSV_2017
    { model = 'lp700', name = 'Aventador LP700', brand = 'Lamborghini', price = 445000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Aventador_2012
    { model = 'rmodlp770', name = 'Centenario', brand = 'Lamborghini', price = 1450000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Centenario
    { model = 'countach', name = 'Countach', brand = 'Lamborghini', price = 440000, category = 'sportsclassics', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Countach
    { model = 'lp570', name = 'Gallardo LP570-4 Superleggera', brand = 'Lamborghini', price = 245000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Gallardo_Supperlegera_2013
    { model = 'lp610', name = 'Huracan LP610', brand = 'Lamborghini', price = 285000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Huracan_Lp610
    { model = '18performante', name = 'Huracan Performante', brand = 'Lamborghini', price = 345000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Huracan_Performante18
    { model = 'lp670', name = 'Murcielago LP670 SV', brand = 'Lamborghini', price = 365000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Murcierlago_SV
    { model = 'lwlp670', name = 'Murcielago LP670 LW', brand = 'Lamborghini', price = 380000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Murcierlago_SV
    { model = 'urus', name = 'Urus', brand = 'Lamborghini', price = 228000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Lamborghini_Urus
    { model = 'rr12', name = 'Range Rover (2010)', brand = 'Land Rover', price = 58000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- LandRover_RangeRover_2010
    { model = 'lexlfa10', name = 'LFA', brand = 'Lexus', price = 420000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Lexus_LFA
    { model = 'rcf', name = 'RC F', brand = 'Lexus', price = 68000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Lexus_RCF
    { model = 'actros', name = 'Actros', brand = 'Mercedes-Benz', price = 165000, category = 'commercial', type = 'automobile', shop = 'pdm' }, -- Lkw1
    { model = 'man', name = 'TGX', brand = 'MAN', price = 155000, category = 'commercial', type = 'automobile', shop = 'pdm' }, -- Lkw3
    { model = 'l111s', name = 'Elise S', brand = 'Lotus', price = 58000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Lotus_Elise_l111s
    { model = 'exige12', name = 'Exige (2012)', brand = 'Lotus', price = 78000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Lotus_Exige_2012
    { model = 'mgrantur2010', name = 'GranTurismo S (2010)', brand = 'Maserati', price = 108000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Maserati_Grantourismos_2010
    { model = 'mc12', name = 'MC12', brand = 'Maserati', price = 1050000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Maserati_MC12
    { model = 'na6', name = 'MX-5 Miata (NA)', brand = 'Mazda', price = 24000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mazda_Miata_MX5
    { model = 'fd', name = 'RX-7 (FD)', brand = 'Mazda', price = 46000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mazda_RX7_fd
    { model = 'rx811', name = 'RX-8 (2011)', brand = 'Mazda', price = 34000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mazda_Rx8_2011
    { model = '570gt', name = '570GT', brand = 'McLaren', price = 235000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_570GT
    { model = '600lt', name = '600LT', brand = 'McLaren', price = 285000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_600LT
    { model = '720s', name = '720S', brand = 'McLaren', price = 335000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_720s
    { model = 'mcgt20', name = 'GT (2020)', brand = 'McLaren', price = 215000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_GT_2020
    { model = 'p1', name = 'P1', brand = 'McLaren', price = 1250000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_P1
    { model = 'senna', name = 'Senna', brand = 'McLaren', price = 1000000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mclaren_Senna
    { model = 'e400', name = 'E400', brand = 'Mercedes-Benz', price = 68000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes-Benz_E400
    { model = 'c63s', name = 'C63 S (2019)', brand = 'Mercedes-AMG', price = 88000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_C63s_2019
    { model = 'c63sc', name = 'C63 S Coupe', brand = 'Mercedes-AMG', price = 92000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_C63s_2019
    { model = 'cls2015', name = 'CLS 53 (2015)', brand = 'Mercedes-AMG', price = 78000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_CLS53_2015
    { model = 'benze55', name = 'E55', brand = 'Mercedes-AMG', price = 34000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_E55
    { model = 'e63s', name = 'E63 S', brand = 'Mercedes-AMG', price = 118000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_E63s
    { model = 'w463as', name = 'G-Class W463 AS', brand = 'Mercedes-AMG', price = 168000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'w463a', name = 'G-Class W463 A', brand = 'Mercedes-AMG', price = 158000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'g5502019', name = 'G550 (2019)', brand = 'Mercedes-Benz', price = 138000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'g632019', name = 'G63 (2019)', brand = 'Mercedes-AMG', price = 178000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'g632019x', name = 'G63 (2019) X', brand = 'Mercedes-AMG', price = 184000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'g634x4', name = 'G63 4x4 Squared', brand = 'Mercedes-AMG', price = 238000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_G63_2019
    { model = 'rmodgt63', name = 'GT 63 S', brand = 'Mercedes-AMG', price = 168000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_GT63s
    { model = 'amggtr', name = 'GT R', brand = 'Mercedes-AMG', price = 205000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_GTR
    { model = 'sls', name = 'SLS AMG', brand = 'Mercedes-Benz', price = 245000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Mercedes_AMG_SLS
    { model = '600sl', name = '600 SL', brand = 'Mercedes-Benz', price = 38000, category = 'sportsclassics', type = 'automobile', shop = 'pdm' }, -- Mercedes_Benz_600SL
    { model = 'mbc63', name = 'C63 AMG (2012)', brand = 'Mercedes-Benz', price = 62000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mercedes_C63_AMG_2012
    { model = 'e300', name = 'E300', brand = 'Mercedes-Benz', price = 42000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_E300
    { model = 's63w222', name = 'S63 (W222)', brand = 'Mercedes-AMG', price = 158000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_S63w222
    { model = 'v250', name = 'V250', brand = 'Mercedes-Benz', price = 62000, category = 'vans', type = 'automobile', shop = 'pdm' }, -- Mercedes_V250
    { model = 'w202', name = 'C-Class (W202)', brand = 'Mercedes-Benz', price = 12000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Mercedes_W202
    { model = 'mcjcw20', name = 'John Cooper Works (2020)', brand = 'Mini', price = 38000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Mini_Cooper_John_Works_2020
    { model = 'mr53', name = 'Cooper S (R53)', brand = 'Mini', price = 14000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Mini_cooper_R53
    { model = 'eclipse', name = 'Eclipse', brand = 'Mitsubishi', price = 24000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mitsubishi_Eclipse
    { model = 'evo9mr', name = 'Lancer Evo IX MR', brand = 'Mitsubishi', price = 42000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mitsubishi_Evo9
    { model = 'lanex400', name = 'Lancer Evo X', brand = 'Mitsubishi', price = 52000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Mitsubishi_EvoX
    { model = 'boss429', name = 'Mustang Boss 429', brand = 'Ford', price = 72000, category = 'muscle', type = 'automobile', shop = 'pdm' }, -- Mustang_Boss_429
    { model = 'nis180', name = '180SX', brand = 'Nissan', price = 28000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_180sx
    { model = '350z', name = '350Z', brand = 'Nissan', price = 36000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_350z
    { model = 'qashqai16', name = 'Qashqai (2016)', brand = 'Nissan', price = 32000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Nissan_Qashqai_2016
    { model = 'gtrnismo17', name = 'GT-R Nismo (2017)', brand = 'Nissan', price = 228000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Nissan_R35_Nismo
    { model = 'nis15', name = 'Silvia S15', brand = 'Nissan', price = 38000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_Silvia_S15
    { model = 'majsr', name = 'Skyline R32', brand = 'Nissan', price = 36000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_Skyline_R32
    { model = 'skyline', name = 'Skyline GT-R R34', brand = 'Nissan', price = 88000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_Skyline_R34
    { model = 'r35', name = 'GT-R R35', brand = 'Nissan', price = 118000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Nissan_Skyline_R35
    { model = 'huayra', name = 'Huayra', brand = 'Pagani', price = 1450000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Pagani_huayra
    { model = '205', name = '205 GTI', brand = 'Peugeot', price = 14000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Peugeot_205
    { model = '718b', name = '718 Boxster', brand = 'Porsche', price = 72000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Porsche_718Boxster_Cabrio
    { model = '911gt3rs', name = '911 GT3 RS', brand = 'Porsche', price = 185000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Porsche_911GT3_RS
    { model = '911turbos', name = '911 Turbo S (2016)', brand = 'Porsche', price = 198000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Porsche_911_TurboS
    { model = 'cgt', name = 'Carrera GT', brand = 'Porsche', price = 1050000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Porsche_Carrera_GT
    { model = 'por718gt4', name = 'Cayman GT4', brand = 'Porsche', price = 98000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Porsche_Cayman_718s
    { model = 'pgt2', name = '911 GT2 (2012)', brand = 'Porsche', price = 215000, category = 'super', type = 'automobile', shop = 'pdm' }, -- Porsche_GT2_2012
    { model = 'pm19', name = 'Macan (2019)', brand = 'Porsche', price = 78000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Porsche_Macan_2019
    { model = 'panamera17turbo', name = 'Panamera Turbo (2017)', brand = 'Porsche', price = 158000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Porsche_Panamera_Turbo_2017
    { model = 'rrst', name = 'Range Rover Sport SVR', brand = 'Land Rover', price = 118000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- RangeRover_SuperSport
    { model = 'cliors', name = 'Clio RS (2013)', brand = 'Renault', price = 24000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Renault_Clio_RS_2013
    { model = 'twizy', name = 'Twizy', brand = 'Renault', price = 9000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Renault_Twizy
    { model = 'wraith', name = 'Wraith', brand = 'Rolls-Royce', price = 345000, category = 'coupes', type = 'automobile', shop = 'pdm' }, -- RollsRoyce_Wraith
    { model = 'scania', name = '4x2 Tractor', brand = 'Scania', price = 145000, category = 'commercial', type = 'automobile', shop = 'pdm' }, -- Scania_4x2
    { model = 'brz13', name = 'BRZ (2013)', brand = 'Subaru', price = 30000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Subaru_BRZ_2013
    { model = 'gdwrxsti', name = 'WRX STI (2005)', brand = 'Subaru', price = 32000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Subaru_WRX_STI_2005
    { model = 'suzukigv', name = 'Grand Vitara', brand = 'Suzuki', price = 18000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Suzuki_Grand_vitara
    { model = 'teslax', name = 'Model X', brand = 'Tesla', price = 108000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- Tesla_ModelX
    { model = 'models', name = 'Model S', brand = 'Tesla', price = 98000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Tesla_Model_S
    { model = 'toy86', name = 'GT86', brand = 'Toyota', price = 30000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Toyota_GT86
    { model = 'jzx100', name = 'Chaser JZX100', brand = 'Toyota', price = 32000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Toyota_JZX100
    { model = 'tsgr20', name = 'GR Supra (Mk5)', brand = 'Toyota', price = 58000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Toyota_Mk5_Supra
    { model = 'prius', name = 'Prius', brand = 'Toyota', price = 14000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- Toyota_Prius
    { model = 'a80', name = 'Supra (Mk4)', brand = 'Toyota', price = 92000, category = 'sports', type = 'automobile', shop = 'pdm' }, -- Toyota_Supra_Mk4
    { model = 'volvo850r', name = '850 R', brand = 'Volvo', price = 16000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Volvo_850R
    { model = 's60pole', name = 'S60 Polestar', brand = 'Volvo', price = 42000, category = 'sedans', type = 'automobile', shop = 'pdm' }, -- Volvo_S60
    { model = 'golf4', name = 'Golf Mk4', brand = 'Volkswagen', price = 12000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- VW_Golf_Mk4
    { model = 'golf7r', name = 'Golf R (Mk7)', brand = 'Volkswagen', price = 42000, category = 'compacts', type = 'automobile', shop = 'pdm' }, -- VW_Golf_Mk7_R
    { model = 'r50', name = 'Touareg R50', brand = 'Volkswagen', price = 52000, category = 'suvs', type = 'automobile', shop = 'pdm' }, -- VW_Touareg_R50
}

for i = 1, #AddonVehicles do
    local v = AddonVehicles[i]
    local hash = joaat(v.model)
    QBCore.Shared.Vehicles[v.model] = {
        spawncode = v.model,
        name = v.name,
        brand = v.brand,
        model = v.model,
        price = v.price,
        category = v.category,
        hash = hash,
        type = v.type,
        shop = v.shop,
        addon = true,
    }
    QBCore.Shared.VehicleHashes[hash] = QBCore.Shared.Vehicles[v.model]
end
