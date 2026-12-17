-- What the assistant knows about Vice Beach Roleplay. It answers ONLY from this text, so keep it accurate:
-- an out-of-date line here becomes a wrong answer in chat. Edit freely; restart vbrp-ai to apply.
-- Every fact below was read from this server's own configs and scripts. Anything the code could not answer
-- is listed at the end under NOT YET FILLED IN so the bot says "ask staff" instead of guessing.
-- Nothing here is a secret: the whole text is sent to the API with each question.
-- Keep the two closing square brackets out of the text itself (they would end the Lua string).

Knowledge = {}

Knowledge.ServerName = 'Vice Beach Roleplay'

Knowledge.Text = [[
GENERAL
- Vice Beach Roleplay (VBRP) is a serious economy roleplay server. Roleplay realistically and follow the rules.
- Discord: discord.gg/vicebeachrp. Report bugs there. Staff matters (bans, ban appeals, refunds, player reports) go through a Discord ticket, not chat.
- 48 player slots. PvP is on. GTA wanted levels and NPC police, ambulance and fire responses are turned off: only player emergency services respond to crimes and injuries.
- Loading screen leadership: Directors Kam and Huddy, Deputy Directors Corban and Duke. Staff ranks, top to bottom: Director, Deputy Director, Executive Director, Executive Management Team, Community Management Team, Trial Management Team, Senior Administrator, Administrator, Junior Administrator, Senior Moderator, Moderator, Trial Moderator.
- The loading screen says whitelisted departments exist: Law Enforcement, Fire & Rescue, Communications, Civilian Operations. See Discord for how to apply (except LSPD, see JOINING THE LSPD).
- /ask followed by a question asks this help bot.
- /report opens the player report menu (staff review it).
- Chat auto-moderation warns privately and alerts staff for: spam (6 messages in 10 seconds), typing in all capitals, links or advertising, harassment or hate speech, real threats, sexual content, sharing personal info. It never bans by itself.
- Chat tips appear every 30 minutes. Chat key is T. Type / to see commands.
- Account linking: log in at https://link.chnexus.net with Discord (that links your Discord, and you can link Steam there). To link your character, get a 6 digit code with /link in the Discord server or with Get link code on https://link.chnexus.net/account (valid 10 minutes, works once), then type /link CODE in game on that character. You get a Discord DM when it works.

NEW CHARACTER AND MONEY
- New characters start with $500 cash and $5,000 in the bank, job Civilian (Freelancer, $10 paycheck), no gang. Phone number and bank account number are generated for you. Driver license is on by default.
- After picking a character you choose where to spawn: Lifeinvader, Beach, Police Department, Megamall or Pinkcage Motel. A character who died before logging out spawns at its last location.
- Cash is an inventory item. Bank money is separate (use banks, ATMs, /bank).
- Paychecks arrive every 10 minutes into your bank, only while you are ON DUTY. No job pays while off duty. Jobs default to on duty when you log in.
- /cash shows your cash, /bank shows your bank balance or opens banking. /job shows your job and grade, /gang shows your gang, /id shows your server ID.
- Respawning at a hospital after death costs $2,000 from your bank and WIPES your inventory (see DEATH AND EMS).

KEYBINDS AND CONTROLS (defaults, rebind in ESC > Settings > Key Bindings > FiveM)
- TAB inventory. Z show hotbar. Keys 1 to 5 use the item in that inventory slot. J drops the bag you are holding.
- M phone (needs a phone item, cannot open with a weapon drawn).
- F1 hold for the radial menu (clothing, house keys, vehicle doors and extras, job actions, give contact details, trunk). It does not open while you are handcuffed.
- Left Alt hold for the target eye, then click an option on a person, vehicle or object.
- I opens the HUD settings menu (/menu). /resethud resets the HUD. Speed is shown in MPH.
- HOME scoreboard (players online and police count).
- F5 job menu (/jobs).
- K tablet (needs a tablet item).
- F11 cycle voice range: Whisper 3 m, Normal 7 m, Shouting 15 m. Left Alt hold is radio push to talk. /vol 1-100 sets radio and phone volume.
- Vehicle: L lock or unlock the nearest vehicle you have keys for (within 8 m), U remote lock or unlock (up to 30 m), G put the key in the ignition or take it out, Right Shift start the engine, H search for keys (hotwire) when you are driving a car you have no keys for, B seatbelt, Y cruise control (drivers, brake cancels), /shuff move to another seat. Fuel: take the pump nozzle and press G near the vehicle.
- X hands up (/hu). X also cancels a progress bar.
- Left Ctrl crouch. B point (/point). Left Alt while running at someone tackles them (/tackle).
- Backspace stores binoculars and closes the mechanic tablet.
- E is the general interact key (garages, doors, duty points, ATMs).
- Known overlaps: B is seatbelt, point and the police panic button; Left Alt is target eye, radio talk and tackle; F11 is voice range and the police MDT; F5 is the job menu and the police radar remote; G is ignition and refuel. If something fires twice, rebind one of them in Key Bindings.
- Voice uses pma-voice. Cars have a CarPlay music player: /carplay (needs vehicle keys).

CHAT AND ROLEPLAY COMMANDS
- /me describe what you do. /do describe the scene or environment. /try attempt an action with a random result. /say speak in character. /ooc out of character message.
- /roll rolls dice: first number is how many dice (max 5), second is the highest number on each die.
- /me /do /try /roll /say show in chat and as 3D text above your head for players within about 20 m.
- /clear clears your chat. /announce is admin only.
- Job chat: /lspd (all police), /ems (all EMS), /mechanic (all mechanics). Only members of that job can use their channel. If EMS gets a no permission message, report it to staff (known setup problem).
- Emergency calls: /911 message, /911a anonymous 911, /311 message, /311a anonymous 311. Needs a phone item, 60 second cooldown. /911e message reports to EMS.
- Clothing toggles: /top /shirt /pants /shoes /gloves /hat /glasses /mask /vest /bag /bagoff /hair /ear /neck /watch /bracelet /visor. /reset puts everything back. /refreshskin reloads your appearance if it looks wrong.
- Other useful commands: /givekeys ID, /getintrunk, /putintrunk, /ring (house doorbell), /decorate, /hydrant, /startballas, /stopballas, /closeNUI (closes the character screen UI if it is stuck).

JOBS, PAY AND GRADES
- Pay below is the amount per paycheck (every 10 minutes, on duty). Boss rank is marked boss.
- Civilian (unemployed): Freelancer $10.
- LSPD Los Santos Police Department: 0 Police Cadet 40, 1 Police Recruit 45, 2 Police Officer I 55, 3 Officer II 65, 4 Officer III 75, 5 Field Training Officer 85, 6 Detective I 90, 7 Detective II 100, 8 Detective III 110, 9 Sergeant I 115, 10 Sergeant II 125, 11 Lieutenant I 135, 12 Lieutenant II 145, 13 Captain I 155, 14 Captain II 165, 15 Commander 175, 16 Deputy Chief 185, 17 Assistant Chief 195, 18 Chief of Police 210 boss.
- LSFD Fire Department: 0 Fire Cadet 40, 1 Fire Explorer 42, 2 Probationary Firefighter 48, 3 Firefighter 60, 4 Engineer 72, 5 Rescue Specialist 82, 6 Hazardous Materials Specialist 82, 7 Fire Investigator 88, 8 Fire Inspector 92, 9 Paramedic Captain 96, 10 Lieutenant 110, 11 Captain 125, 12 Battalion Chief 140, 13 Assistant Fire Chief 160, 14 Deputy Fire Chief 180, 15 Fire Chief 210 boss.
- EMS Emergency Medical Services: 0 EMS Cadet 40, 1 EMS Intern 42, 2 EMT Trainee 45, 3 EMT-Basic 55, 4 Advanced EMT 65, 5 Paramedic 75, 6 Senior Paramedic 85, 7 Field Training Officer 90, 8 EMS Sergeant 100, 9 EMS Lieutenant 115, 10 EMS Captain 130, 11 EMS Battalion Chief 145, 12 EMS Division Chief 160, 13 Assistant Chief of EMS 175, 14 Deputy Chief of EMS 190, 15 Chief of EMS 210 boss.
- FBI: 0 FBI Intern 50, 1 Academy Trainee 55, 2 Task Force Officer 65, 3 Intelligence Analyst 70, 4 Evidence Response Team Member 70, 5 Probationary Special Agent 80, 6 Special Agent 95, 7 Senior Special Agent 110, 8 Supervisory Special Agent 125, 9 Assistant Special Agent in Charge 140, 10 Special Agent in Charge 155, 11 Unit Chief 165, 12 Section Chief 175, 13 Deputy Assistant Director 185, 14 Assistant Director 195, 15 Executive Assistant Director 205, 16 Associate Deputy Director 215, 17 Deputy Director 225, 18 Director 250 boss.
- Mechanic shops (LS Customs x3 as mechanic, mechanic2, mechanic3; Beeker's Garage; Benny's Original Motor Works): 0 Recruit 50, 1 Novice 75, 2 Experienced 100, 3 Advanced 125, 4 Manager 150 boss.
- Real Estate: 0 Recruit 50, 1 House Sales 75, 2 Business Sales 100, 3 Broker 125, 4 Manager 150 boss.
- Taxi: 0 Recruit 50, 1 Driver 75, 2 Event Driver 100, 3 Sales 125, 4 Manager 150 boss.
- Vehicle Dealer (cardealer): 0 Recruit 50, 1 Showroom Sales 75, 2 Business Sales 100, 3 Finance 125, 4 Manager 150 boss.
- One grade jobs: Tow driver 50, Bus driver 50, Trucker 50, Garbage collector 50, Vineyard picker 50, Hotdog seller 50, Journalist (Reporter) 50, Lawyer (Law Firm associate) 50, Judge 100.
- Gangs: The Lost MC, Ballas, Vagos, Cartel, Families, Triads. Gang ranks: Recruit, Enforcer, Shot Caller, Boss.

GETTING A JOB AND SWITCHING JOBS
- /jobs (or F5) opens the job menu. You can keep up to 3 saved jobs, switch between them, remove one, and toggle duty on or off for your current job. Jobs you are hired into are saved to the list automatically.
- /apply JOBNAME sends an application (age, experience, availability) to that business or gang. Works for lspd, ems, lsfd, fbi, mechanic and cardealer. Bosses with the applications permission review it as interview, accepted or denied. Accepted applicants are hired at grade 0.
- /management opens the boss and business menu for your job (hire, fire, promote, payroll, clock in and out, invoices, shift schedule, announcements, stash). Boss grade or granted rank permissions are needed.
- /sharedaccounts manages shared bank accounts you share with other players.
- The Job Center app on the tablet (K) lists Towing, Taxi, PostOp Worker and Sanitation Worker and sets a GPS to the job. Illegal job options in it need a VPN item.
- How to be hired as taxi, tow, bus, trucker, garbage, real estate and similar jobs is not set up in the code: staff or a boss has to give you the job. Ask staff.

JOINING THE LSPD
- Speak to the application clerk at the City Hall building near Mission Row and choose "Apply for LSPD".
- You must be at least 18. The "why do you want to join" and scenario answers each need at least 40 characters.
- You are told when command staff approve or deny your application, including their notes. If denied you can re-apply after 3 days. If approved you start as a Police Recruit.
- You cannot apply if you are already LSPD or already have an application waiting. Applications are reviewed in the MDT (Applications tab) by command staff (Lieutenant I or higher get a heads-up).

POLICE (LSPD) DUTIES AND TOOLS
- Go on and off duty with "Use Duty Computer" (target) at the LSPD HQ duty terminal, or at the duty points in the stations. The station list: Police Station (Mission Row), Paleto station, Prison.
- Personal locker (any LSPD or FBI rank, 50 slots), armory (Police Shop, free issue of stun gun, nightstick, flashlight, pistol, rifles, shotgun, ammo, handcuffs, evidence bags, stormram, armor, radio), evidence stashes, forensics lab, shooting range and fingerprint scanner are in the HQ.
- Department vehicles are issued free by rank at the police vehicle shop and garage. Higher rank unlocks more vehicles (Cadets start with Crown Vic, Chargers, Tahoes and Interceptor Utility; supervisors get trucks, newer SUVs and a utility Gator; SWAT vehicles need Lieutenant or Captain). A police helicopter (POLMAV) is at the helipad.
- Dispatch: ps-dispatch alerts go to on-duty police, EMS and fire. O opens the dispatch menu (/dispatch), E responds to a call, N requests backup (30 second cooldown). B is the panic button (/panic) for on-duty LEO, 30 second cooldown. Automatic alerts fire for speeding, shooting, auto theft, melee, explosions and a downed player.
- MDT: F11 or /mdt. LEO must be on duty. Civilians can open /mdt for a read only profile and legislation view. /complaint opens a complaint form about an officer. Police departments share reports, evidence, BOLOs and warrants.
- MDT impound: reasons and default fees are Evidence/Investigation $0 (hold), Reckless Driving $750 (1 day), Illegal Parking $250, Unregistered Vehicle $500, Stolen Vehicle Recovery $0, DUI $1,500 (3 days), Illegal Modifications $1,000 (1 day), Abandoned Vehicle $300. Lots: LSPD Impound and Paleto Impound. Fee is paid from the owner's bank, a storage fee of $500 per day (up to 7 days) is added, and a released car returns to the owner's garage. The owner gets an e-mail. /mdtimpound removes a vehicle on the spot (unowned vehicles pay the officer $100-$200 cash, max 20 per shift).
- MDT fines max $100,000 with a 30 second spam cooldown. Default bail: felony $15,000, misdemeanor $5,000, infraction $1,500. Warrants last 7 days by default.
- Police commands: /cuff, /sc (soft cuff), /escort, /jail and /unjail (time is in months), /fine ID AMOUNT, /citation, /patdown, /checkpermit (weapon permit), /seizecash, /takedrivinglicense, /grantlicense ID driver|weapon and /revokelicense (Officer I or higher), /flagplate, /unflagplate, /plateinfo, /depot PRICE (impound with fee, max $10,000), /impound, /spikestrip (max 5), /pobject (cones, barriers, signs, tents, lights), /callsign, /anklet and /ankletlocation, /takedna, /clearcasings, /clearblood, /cam (security cameras), /paylawyer, /briefing, /partner (Officer I or higher), /swatcallout (Lieutenant or higher), /promote /demote /rankrequests, /rangeammo.
- Emergency lights (ULC): Q toggles lights, Numpad plus and minus change stage, Numpad 0 cycles stages, Numpad 1-9 toggle extras, hold E for horn pattern, hold S for brake pattern, /ulc opens its panel, /mutelights. Radar: F5 remote, Numpad 8 front antenna lock, Numpad 5 rear lock, Numpad 9 and 6 plate reader locks.
- Radio: use the radio item (hardware store $250, free in the police armory). Join a channel number 1 to 500. Channels 1 to 10 are restricted to on-duty emergency jobs. Config uses the job names police and ambulance, so if on-duty LSPD or EMS is refused, report it to staff. You lose radio if you die, are downed, or drop the radio.
- Radio push to talk is Left Alt by default.

PRISON
- Jail time is in months. Your property is seized and returned when you are released. Check out at the Jail Front Desk (Check Time). The canteen sells food. Prison Work (electrician wiring) reduces your sentence. Jail beds are used if you die in prison. A prison break triggers a Prison Outbreak police alert.

DEATH AND EMS
- When shot down you are in last stand and bleed out over roughly 5 to 6 minutes. After the first minute you can press G to request EMS. Someone with a first aid kit can revive you, and EMS can revive or treat you.
- When the timer ends, hold E to respawn at the nearest hospital (Pillbox Hospital or Paleto Hospital). It costs $2,000 from your bank and ALL your items are wiped.
- Hospital check in (E at the desk): if fewer than 2 EMS are on duty you are treated by the hospital in about 20 seconds and billed $2,000 by e-mail. With 2 or more EMS on duty, check in calls a doctor instead (1 minute cooldown).
- EMS: on duty at the hospital duty point, ambulance and helicopter from their points, personal stash, armory (free bandage, painkillers, first aid, radio, flashlight, extinguisher). EMS can check health status, revive, treat wounds (uses a bandage), use a stretcher (radial menu) and send an emergency button.
- Injuries cause bleeding and pain. Bandages and painkillers help (painkillers last about 60 seconds each). Anyone carrying a first aid kit can use it to revive a downed player.
- LSFD fire department shares dispatch with EMS and police. See HYDRANTS.

MECHANICS
- Mechanic businesses use the mechanic tablet (mechanic_tablet item or /mechtablet) and bays placed in the shop: Repair Lift, Parts Bench, Tuning Bay, Diagnostic Bay (use the target on the bay while standing in it). Backspace closes the tablet. Paid work is only accepted while you stand at the matching bay.
- Tablet tabs include Diagnostics (6 systems: engine, brakes, transmission, suspension, body, radiator), parts, tuning, visual, extras, quotes and invoice history.
- Parts kits sell for engine $850, brakes $400, transmission $700, suspension $500, body $350, radiator $300 and can be crafted from metal scrap, steel, plastic and rubber (materials $12-$25).
- Tuning per level: engine $1,200, brakes $600, transmission $900, suspension $700, turbo $1,500. Packages: Stock Restoration $300, Sport $2,800, Drift $4,400, Race $5,200. Engine swaps $6,500 to $15,500. Dyno run $250.
- Visual: spoiler $450, wheels $600, livery $900, tint $150, neon $500, xenon $350. The Extras tab switches vehicle extras on or off ($150 each).
- A Diagnostic USB item plugs into a car you sit in and opens Diagnostics. Systems below 40 percent are critical. A car at 15 percent overall or less is flagged beyond repair.
- Mechanics and tow drivers can load cars on a flatbed with /tow. Repair kits, cleaning kits and tire repair kits are items.

TAXI AND TOW AND DELIVERY
- Taxi: Downtown Cab depot. On duty with E, take the Standard Cab, use the meter (radial menu: show or hide meter, start or stop meter) or an NPC mission. Meter rate is $125 per mile. Intact car earns a 10 percent bonus and tips. NPC ride stops after 5 crashes or when the cab health is below 750.
- Tow: Towing HQ (Hayes Depot). Take the flatbed with a $250 refundable deposit. /tow loads or unloads a car, /npc toggles NPC jobs. Each delivery pays $150-$170 (bonus above 5 drops) minus 15 percent tax, paid to your bank.
- Shop delivery (GO Postal): rent the Boxville step van with a $125 deposit (refunded), deliver boxes to stores, $500 per delivery paid to the bank, and a 10 percent chance of a Crypto Stick per drop.

DEALERSHIP AND FINANCE
- Buy vehicles at the Vehicle Dealership (map blip). Every vehicle has its own price and shows stats and a 3D preview. Colors: black, graphite, silver, white, red, orange, yellow, green, blue. Emergency vehicles are only sold to emergency job types. Aircraft and boats are shown as specs only and delivered straight to the matching hangar or boathouse garage.
- Pay in full with cash or bank, or finance it. Finance rules: vehicle price must be at least $25,000, down payment 10, 20, 30, 40 or 50 percent, term 7 payments (5 percent flat interest), 14 payments (9 percent) or 28 payments (15 percent). A payment is taken from your bank every 24 hours. If a payment fails it retries after 6 hours. 3 missed payments in a row repossesses the vehicle. Payments are only taken while you are online. Max 3 active loans per player.
- Test drive: 60 seconds, 2 minute cooldown. After buying, the car is delivered outside the showroom with keys and is registered to Central Garage.
- Calculated price ranges by class: sedans $2,500 to $500,000; compacts up to $150,000; coupes $8,000 to $450,000; SUVs $8,000 to $600,000; sports $9,000 to $800,000; super $70,000 to $2.5 million; muscle $4,500 to $650,000; offroad $6,000 to $450,000; vans $3,500 to $250,000; trucks $15,000 to $300,000; motorcycles $1,500 to $400,000; bicycles $100 to $5,000. Some planes, helicopters and boats have fixed prices set by staff.
- No limit on how many vehicles you own.

GARAGES, DEPOT AND KEYS
- Park at a garage: press E inside a garage zone while driving (vehicle must be empty of other players) to store it, or press E on foot to open the garage menu and take a car out. Vehicle mods are saved when you park. A car can only be taken from the garage it is stored in. The garage menu has a Track Vehicle option.
- If a car is lost from the world (destroyed or despawned) it goes to the depot with a $250 fee. Pay at a Depot Lot (cash first, then bank) to get it out. Depot lots include Depot Lot, Depot Lot Nord, and police depots.
- Police impounded cars show as Impounded By Police and cannot be taken from a garage until released. Ask LSPD.
- There are public garages around the map, an airport hangar, Higgins Helitours, Sandy Shores and Fort Zancudo hangars, and LSYMC, Paleto and Millars boathouses. Police have a job garage.
- Keys: you get keys when you buy a car. Keys persist after restarts. /givekeys ID hands your keys to a nearby player (or to everyone in the car if you give no ID). LSPD share keys to the police and police2 models and mechanics to the tow truck.
- Without keys: lockpick or advanced lockpick on a locked car within 2.5 m (skill bar, a failed pick can alert police, picks can break: 50 percent normal, 20 percent advanced). Driving a car with no keys: press H to hotwire (20 to 40 seconds, alarm sounds, 50 percent success, police may be alerted).
- Carjacking: aim a weapon at an NPC driver within 5 m and hold for about 7.5 seconds. Success depends on the weapon (handgun 50 percent, SMG 75, shotgun and rifle 90, LMG, sniper and heavy 99, melee never). 10 second wait between carjackings.
- NPC cars are locked. Taking keys from a dead driver is possible.

DRIVING AND FUEL
- Seatbelt: B. Crashes at speed without a belt can throw you out of the car and injure or kill you. A Race Harness item (20 uses) takes 5 seconds to fit or remove and protects better. Belts do not apply to motorcycles, bicycles or boats.
- Fuel (cdn-fuel): $3 per liter plus 15 percent tax, set by station owners within $2 to $8. Take the nozzle at the pump with the target eye, then press G next to your car with the engine OFF (fuelling with the engine on has a 5 percent chance to explode the car, and you cannot fuel from inside). Electric cars charge at chargers for $4 per kW. Emergency jobs get 25 percent off in emergency vehicles while on duty. A Jerry Can costs $200 plus tax and holds up to 50 L (starts with 25 L). Players can own one gas station each. A car with no fuel will not start. HUD warns when fuel is low.
- Cruise control only works above 0 speed with at least 10 percent fuel.
- Car washes cost $20: South LS Carson Avenue, South LS Innocence Boulevard, Paleto Bay Boulevard, Sandy Shores, Little Seoul. A cleaning kit item also cleans a car.
- Push a broken car (engine health 100 or lower) with the target eye on the hood or trunk, Push Vehicle.

HOUSING AND APARTMENTS
- Apartments (5 buildings): South Rockford Drive, Morningwood Blvd, Integrity Way, Tinsel Towers, Fantastic Plaza. Walk up and press E for options: Enter Apartment, Ring Doorbell, Move Here (change your home), Open Stash, Change Outfit, Logout Character (switch character), Leave Apartment.
- Houses are listed by Real Estate agents (/createhouse PRICE TIER, /addgarage). Buying a house costs the listing price plus 21 percent fees (broker 5, bank 10, taxes 6) paid from your bank. Owners get a stash, wardrobe and logout point, can give or remove house keys from the radial menu, and use /ring and /decorate. Police can break in with a stormram.
- House garages link to your house keys.

SHOPS
- 24/7 Supermarkets and LTD Gasoline: sandwich, grilled cheese, cola, water, candy $2; beer $7; whiskey $10; vodka $12; bandage $100; lighter $2; rolling paper $2.
- Rob's Liquor: beer $7, whiskey $10, vodka $12.
- Hardware stores: lockpick $200, wrench and hammer $250, repair kit $250 (mechanic or police only), advanced repair kit $500 (mechanic only), screwdriver set $350, phone $850, radio $250, binoculars $50, fireworks $50, fitbit $400, cleaning kit $150.
- Weed shop (Smoke On The Water): joint $10, pool cue $100, plant fertilizer $20, empty bags and rolling paper $2.
- Sea Word: diving gear $2,500, jerry can $200. Leisure Shop: parachute $2,500, binoculars $50, diving gear $2,500, diving tube $500.
- Ammunation: G19 grip pistol $3,800 (stock 5), 9mm ammo box $250, knives $250 to $400. No weapon license check is coded in the shop.
- Vending machines: cola and water $4.
- Police Shop and Ambulance Shop are job only and free. Mechanic shops are job only.

PHONE
- Needs a phone item (hardware store $850). M opens it. Apps: Phone and Contacts, Message, Mail, Camera and Photos, Loops (social feed), Ads (classifieds), Services (call Government, Police, Ambulance, Real Estate, Taxi, Burger Shot, KFC), Wallet and Bank, Garages (your vehicles), Houses, News, Profile and InetMax.
- InetMax is your internet data. Calls, messages, posts and bank transfers use data. Top up 1 GB for $100. If it says your internet data is not enough, top up there.
- Radial menu has Give Contact Details to share your number with a nearby player.
- Show your ID card or driver license by using the item: nearby players see your details.

BANKING
- Vice Beach Bank. Banker at 8 branches: Legion Square, Rockford Hills, Great Ocean Highway, Paleto Bay, Pillbox Hill, Burton, Sandy Shores, Vinewood. ATMs everywhere. Walk up and press E.
- Deposit and withdraw cash, transfer to another player by their ID (min $1, max $1,000,000, no fee), see your last 50 transactions, set or change a 4 digit PIN. Savings accounts are disabled.
- Paychecks, tow and delivery pay, fines and hospital bills use your bank balance. Your bank can go slightly negative (limit $5,000), cash cannot.

CASINO
- At the casino cashier you buy casino chips with cash or bank ($1 per chip, up to 100,000 per transaction) and cash them back out at $1 per chip. Games: slots (bet $10 to $1,000), blackjack ($50 to $5,000, blackjack pays 3 to 2, dealer stands on 17, double down allowed, no split or insurance), European roulette (each bet $10 to $2,000, max $10,000 per spin). Chips are the stake.
- The Diamond Casino has a map blip. Staff place the cashier and game stations in game; if you cannot find a station, ask staff.

CLOTHING
- Clothing stores have a "My Outfits" tab: save the outfit you are wearing, rename it, equip it, or delete it. You can keep up to 30 outfits. There are 15 clothing stores and 7 barbers on the map.

LOCKERS AND STASHES
- LSPD and FBI (law enforcement jobs) have a personal locker at the LSPD HQ locker room (50 slots, any rank). EMS has a personal locker at the hospital (40 slots) with a Change outfit option. Use the target (eye) option on the locker. Each locker is limited by job and minimum rank, and staff can add more lockers in game.
- Apartments and houses have a stash. Personal inventory is 48 slots and 120 kg. Stashes and drops hold more. Items dropped on the ground disappear after 15 minutes.

INVENTORY, WEAPONS AND ITEMS
- Vehicle trunks and glove boxes store items (size depends on the vehicle). Press TAB at the trunk or while sitting in the car. /getintrunk and /putintrunk are the trunk hiding commands.
- Ammo boxes (9mm box = 30 rounds) load into the matching weapon. Weapons have durability and break; a broken weapon must be repaired. The weapon repair shop prices: pistol $1,000, SMG $3,000, machine gun $4,000, rifle $5,000, shotgun $6,000, sniper $7,000.
- Search Player (target) works on a player who is dead or has their hands up. /rob does the same on the nearest person within 2.5 m (5 second search, the target must have their hands up).
- Pistol whipping is disabled. Drive-bys are allowed.
- Armor items give vest protection; police use /resetarmor. A parachute can be repacked with /resetparachute.
- Food and drink raise hunger and thirst by about 35 to 54 (coffee 40 to 50). Alcohol: beer 30 to 40, whiskey 20 to 30, vodka 20 to 40. Hunger and thirst start at 100 and drain over time.
- Stress rises when you shoot or drive fast (more without a seatbelt). At 50 percent and above your screen blurs and at 60 percent it shakes. Joints and iFAKs reduce stress.
- Binoculars: use the item, Backspace stores them. Fireworks: use the item and stand back, they go off after about 5 seconds.

GANGS AND CRIME (high level)
- Gang turf: Vespucci Canals, Davis, Grove Street, La Mesa, El Burro Heights, Vinewood. At least 2 gang members must stay in the zone for 120 seconds to capture. Each owned turf pays the gang account $750 every 15 minutes.
- Gangs run a drug package loop: pick up a package at a pickup point and sell it to a buyer for $800 to $1,400 per package. Each sale has a 35 percent chance of a police dispatch alert.
- /startballas starts a solo instanced Ballas shootout at Grove Street: waves of NPCs, $100 cash per wave cleared. /stopballas ends it.
- Car boosting: a Boosting Tablet (boostkit) and Keyforger are used on an NPC vehicle (not your own, not emergency, military or bicycles). It is a 3 stage memory hack, pays $600 to $1,800 cash, has a 10 minute cooldown and a 60 percent chance of alerting police. How to obtain the tablet is not in code (staff can give it).
- Black market: an underground dealer sells pistols, ammo, drugs and special tech, and appears only briefly after a VPN and laptop hack. Find out in character.
- Drug creator: staff place grow zones (4 slots, about 20 minutes real time to ripen) and labs where players process drugs. Harvests and processing can alert police. Overdoses can happen.
- Illegal job options in the tablet Job Center need a VPN item.

HYDRANTS
- Type /hydrant to toggle hydrant targeting. Opening a hydrant needs a drill or wrench. Fire department can lock, repair and flush hydrants. Hydrant water that is contaminated needs purification tablets to drink safely.

SEARCHING BINS AND DUMPSTERS
- Hold Left Alt (target eye) and choose Search on a bin, dumpster, recycling bin or bin bag, on foot. A progress bar runs for roughly 4 to 12 seconds depending on the container (big dumpsters take longest), and you can cancel it.
- Finds depend on the container type: junk, scrap, plastic, glass, bottles, tin cans, cardboard, leftover food and the occasional useful item. Rare finds (small amounts of cash, jewellery, copper, steel) exist but are uncommon and limited server-wide.
- A container you searched stays empty for a while (about 45 minutes by default), and each character can only complete about 30 searches per hour. Searching can fail: you may cut your hand or disturb rats.
- Leftover food can be eaten but may make you ill. Spoiled food should not be eaten.

CAREERS (SANITATION AND COURIER)
- /careers shows your progress, level, title and pay bonus in every career.
- Sanitation (job garbage): go to the sanitation depot desk, take a route and collect a garbage truck. A route has 6 to 10 stops (curbside bins, commercial dumpsters, bulky items, recycling), the truck fills up and must be unloaded at the processing yard, then you hand the route in at the depot. Bonuses for finishing the route, speed, low truck damage and streaks. Abandoning or wrecking the truck costs a fee. /endshift ends your shift early and forfeits unpaid work. /skipstop skips a stop you cannot reach.
- Courier and Freight (job trucker): take one of the delivery assignments at the courier depot, load the van, make the drops and hand the van in. Parcels can be standard, fragile (damage costs pay), express (timed, level 2) or cold chain (level 3). Higher levels unlock freight and long-haul runs.
- Both careers have levels (Trainee up to Supervisor, Rookie Driver up to Fleet Lead). Higher levels raise your pay and your job grade.

GANGS
- Gang members can open the gang menu with /gangmenu: dashboard (funds, members, reputation, level), members and ranks, per-rank permissions, gang funds (deposit and withdraw within limits), gang stash, gang vehicles, territories and activity log. What you can do depends on your gang rank and the permissions your leadership gave it.
- Authorized gang members can open the drug operation menu with /drugmenu (stock, processing, sales, supply and history). Access is set per rank.

DOORS
- Press E at a door to lock or unlock it if your job and rank are authorized. Some doors can be lockpicked, others are too strong. Police can use a stormram.

STAFF AND SUPPORT
- Open a Discord ticket for bans, appeals, refunds, bugs and player reports. In game use /report. Staff cannot be reached through the help bot.

NOT YET FILLED IN (owners to complete)
- Server rules (RDM, VDM, fail RP, combat logging, powergaming, metagaming, new life rule, safe zones, illegal activity and heist rules).
- Ban and appeal policy and punishment ladder.
- Whitelist process and how to apply for EMS, LSFD, FBI, Communications and Civilian Operations.
- Exact Discord channel names, ticket categories and the full staff roster.
- Donator or store perks and what the Vice Beach store sells.
- How to get taxi, tow, bus, trucker, garbage, vineyard, hotdog, real estate, lawyer, judge and reporter jobs.
- How to get a boosting kit, VPN, laptop, weapon license and any driving test.
- Character slot count and rules for multiple characters.
- Clothing and barber prices, apartment cost, house prices and listings.
- Player owned business and gang creation rules.
- Age, microphone and Discord voice requirements, language rules.
- Server restart schedule and event schedule.
- Police SOPs, department rules and promotion rules beyond the commands above.
]]
