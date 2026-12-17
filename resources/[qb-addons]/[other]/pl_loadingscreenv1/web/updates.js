/*
 * Vice Beach Roleplay - City Updates feed
 * ---------------------------------------------------------------
 * HOW TO ADD AN UPDATE
 *   1. Copy the first block below and paste it at the TOP of the list
 *      (newest first). The loading screen shows the 3 newest entries.
 *   2. Fill in version, date (YYYY-MM-DD), title.
 *   3. Under added / changed / fixed / removed put short, plain-language
 *      lines for players. Use [] (empty list) if a section has nothing.
 *   4. Keep commas between entries and between lines, save, restart the
 *      resource (or just reconnect, the page reloads every join).
 *
 * Text is shown as plain text only (no HTML), so write it normally.
 */
window.VBRP_UPDATES = [
    {
        version: 'v1.8.3',
        date: '2026-10-07',
        title: 'New police fleet, doors and bodycams',
        added: [
            'Police garage and vehicle shop now issue a new fleet of unmarked cars, lowest rank first, with a car preview before you take it out',
            'New door locks: a normal lock you open with E, and keypad locks that need a code',
            'The police duty terminal is now a station computer with apps: Duty, MDT, Units on Duty, Bulletin, Shift Log and Reports',
            'New police light controller panel in patrol cars: a slim horizontal siren box with stage, siren tone, light patterns and a live lightbar. Type /elsedit to drag it where you want and resize it',
            'Officer panic button now has an AI voice: every on-duty officer hears who hit it and the street, and pressing U sets a waypoint and attaches you to the call',
            'New top rank: Public Safety Director (rank 20) in LSPD, EMS, Fire and FBI. They can switch between all emergency services instantly',
            'Police get a Body Camera item: use it to put it on, take it off and turn it on or off. Only cameras that are worn and on show in the MDT',
            'Hunting rifle now has a real sniper scope view: hold right mouse, scroll to zoom, hold SHIFT to steady your breath',
            'New crosshair editor: pick your own crosshair style, colour, size, gap and outline, saved for you',
            'Lockpicking was rebuilt as a pin-tumbler minigame, and cars and houses use it. Store registers and safes can now be robbed (police must be on duty)',
            'Grocery stores, butchers, bakeries and farmers markets now sell cooking ingredients, and every cooking item has its own picture',
            'New jobs and activities: player-run restaurants, a taxi job with a fare meter, hunting with a license, firefighters fighting real fires, street racing',
            'Speed cameras now fine speeding drivers, and police have a proper traffic stop panel with warnings, citations and impounds',
            'Daily login rewards and playtime milestones: type /rewards. New players can type /help for a full guide',
            'Staff can schedule community events with announcements and giveaways: type /events',
            'New look for the HUD, inventory, bank and ATM, notifications and progress bars',            'Vice Beach News is on air: reporters can film with a real news camera and microphone, go live with a news bar, and you can watch live and read top stories in the Vice Beach News app on your phone',
            'New cooking system: use stoves, grills, ovens and more to cook real meals that restore hunger',
            'Full death: if your character dies and you give up at the respawn screen, you are taken off duty, sent back to the character menu and that character cannot be played for 10 minutes (a director can lift it)',
            'A small spinning marker with a name card shows for 30 seconds where a player left the game',
            'Police garage now shows named zones: where to take a vehicle out and where to return it',
            'Police bodycams now look and sound like the real thing: chest mounted view, a connecting screen and beeps when you link up'
        ],
        changed: [
            'The old marked patrol list was replaced by the unmarked fleet'
        ],
        fixed: [],
        removed: []
    },
    {
        version: 'v1.8.2',
        date: '2026-10-06',
        title: 'Start in an apartment, free bikes',
        added: [
            'New characters now pick an apartment to start in',
            'A free bike guy stands next to the door of every apartment: rent a BMX, Cruiser or Scorcher and hand it back when you are done',
            'New characters start with a bottle of water and a sandwich',
            'New progress bar and a smaller, cleaner radial menu with number keys 1-9',
            'Police call signs are now a NATO word plus your unit number, like LIMA-15 (set it in the MDT or with /callsign lima 15)'
        ],
        changed: [
            'Radial menu shows the name of the highlighted option in the middle',
            'The vehicle dealership now sells only our custom cars, no more stock GTA vehicles',
            'New garage screen: search, filters, favourites, condition bars and one-click take out',
            'New bank and ATM screen: card, 7-day balance chart, search your history, quick cash and a PIN keypad',
            'Car boosting tablet and the hacking minigame have a new Vice Beach look',
            'New death and hospital screens: bleed-out ring and heartbeat, injury list, where you will respawn, EMS count, hold E to respawn, rotating tips',
            'Killcam: when another player puts you down, the camera shows them over their shoulder for a few seconds (SPACE skips)',
            'The garage is now a showroom: pick a car and see it in 3D with your own paint, rotate it, zoom, turn on the lights and open the doors',
            'Ammo now loads itself: keep ammo for your weapon in your inventory and it reloads the gun automatically when it runs empty'
        ],
        fixed: [
            'Radial menu pieces could stay on screen after closing'
        ],
        removed: []
    },
    {
        version: 'v1.8.1',
        date: '2026-10-05',
        title: 'New character screen',
        added: [
            'Brand new character selection: see your job, money, age and last played at a glance',
            'New character creation with a live preview, backstory and a random name button',
            'Characters are checked on the server: realistic names and ages only',
            'Deleting a character now asks you to type DELETE first',
            'New welcome screen when you spawn in, with a countdown and pages (type /welcome to see it again)'
        ],
        changed: [
            'Character screens match the Vice Beach style and are see-through',
            'The clothing creator has the same new look'
        ],
        fixed: [
            'Mechanic orders could not be saved'
        ],
        removed: []
    },
    {
        version: 'v1.8.0',
        date: '2026-10-05',
        title: 'Mechanics, jobs and a new tablet',
        added: [
            'New mechanic business: quotes, parts, tuning, a customisation studio and levels',
            'Gang admin tools for staff, and gangs can now be created in game',
            'New job menu with more slots, favourites and time on duty (F5)',
            'Brand new tablet with a Job Center, your career levels and GPS shortcuts',
            'Link your character to your Discord at link.chnexus.net, then /link with your code'
        ],
        changed: [
            'Worn parts now change how a car drives',
            'The phone is English only',
            'New Ownership panel on this screen'
        ],
        fixed: [
            'Seatbelt no longer buckles and unbuckles on one key press'
        ],
        removed: []
    },
    {
        version: 'v1.7.0',
        date: '2026-10-05',
        title: 'New phone and tighter security',
        added: [
            'New smartphones: PearOS and Nova UI, with calls, messages, camera, apps and a phone shop',
            'Buy earbuds and eSIM cards, and keep your number across phones',
            'Staff permissions rebuilt so access always matches Discord roles'
        ],
        changed: [
            'Press M to open your phone',
            'Fines, hospital bills and alerts now arrive on your new phone'
        ],
        fixed: [
            'Many exploits closed: inventory, house stashes, police robberies and more'
        ],
        removed: [
            'The old phone app'
        ]
    },
    {
        version: 'v1.5.4',
        date: '2026-10-05',
        title: 'New chat, heists and car radio',
        added: [
            'New chat: nearby text by default, /looc, /global, plus Police and EMS channels',
            'Heist Creator: 28 ready-made heists with guards, hacking and police alerts',
            'Car radio and navigation: press M in any vehicle',
            'New server page banners and description'
        ],
        changed: [
            'Heists pay less and cool down for longer',
            'Seatbelt now comes only from the HUD'
        ],
        fixed: [
            'Interactions that need an item now show up correctly',
            'Duplicate and stale server folders cleaned up'
        ],
        removed: [
            'Old chat system'
        ]
    },
    {
        version: 'v1.5.3',
        date: '2026-10-05',
        title: 'New civilian jobs',
        added: [
            'Recycling, lumber, fishing, construction, scrapyard, salvage and landscaping',
            'Delivery driver and trucking contracts',
            'Every job earns experience and levels in /progress'
        ],
        changed: [],
        fixed: [],
        removed: []
    },
    {
        version: 'v1.5.2',
        date: '2026-10-04',
        title: 'Smoother interactions',
        added: [],
        changed: [
            'Interaction targeting now runs on the new Apex eye indicator, with the same options as before',
            'Spawn selector refreshed: cleaner list, map preview and no dark box'
        ],
        fixed: [],
        removed: []
    },
    {
        version: 'v1.5.1',
        date: '2026-10-04',
        title: 'New HUD, marketplace and progression',
        added: [
            'New HUD: choose what stays on screen and what only shows up when needed (press Y)',
            'Hold F9 to peek at the full HUD at any time',
            'VBRP marketplace (/shop): packages, tools, boosters and more with Beach Coins',
            'Progression (/progress): levels, achievements, titles and rewards for every job',
            'Referral codes: invite friends and earn rewards (/referral)',
            'New notifications and pause menu in the Vice Beach style'
        ],
        changed: [
            'Round minimap kept, with a cleaner layout',
            'Seatbelt and cruise control now come from the new HUD (B and CapsLock)'
        ],
        fixed: [],
        removed: []
    },
    {
        version: 'v1.5.0',
        date: '2026-10-04',
        title: 'Mining and refining',
        added: [
            'Mining: quarry, open pit, mineshaft and the summit meteor site, with pickaxe and jackhammer',
            'Miner job with a foreman, haul truck and shift stats (/mining)',
            'Refining: smelting, gem cutting and jewellery crafting stations',
            'Ore, bar and gem buyers with daily price changes, plus a contract board',
            'Mining and refining levels, XP and reputation'
        ],
        changed: [
            'Tools wear out and break, so keep a spare'
        ],
        fixed: [
            'Fuel pump amount box no longer throws errors'
        ],
        removed: []
    },
    {
        version: 'v1.4.4',
        date: '2026-10-04',
        title: 'Groundwork for the civilian economy',
        added: [
            '74 new items with their own icons: tools, ores, bars, gems, fish, timber, building materials and more',
            'Beach Coins, XP and reputation tracking (the foundation for upcoming jobs and the VBRP shop)',
            'New shared VBRP interface style and notifications'
        ],
        changed: [
            'Diamond Ring has a new icon'
        ],
        fixed: [],
        removed: []
    },
    {
        version: 'v1.4.3',
        date: '2026-10-04',
        title: 'Paychecks and a cleaner spawn screen',
        added: [
            'City payroll fund: all paychecks are now paid from the LSPD fund, which the Chief of Police keeps stocked'
        ],
        changed: [
            'Spawn selector redesigned: simpler layout, clearer map, smoother controls',
            'If the payroll fund runs dry, paychecks pause until it is restocked'
        ],
        fixed: [
            'Dark box behind the spawn map'
        ],
        removed: []
    },
    {
        version: 'v1.4.2',
        date: '2026-10-04',
        title: 'Gangs, drugs, careers and a safer city',
        added: [
            'Gang menu (/gangmenu)',
            'Drug menu (/drugmenu)',
            'Careers (/careers) for Sanitation and Courier & Freight',
            'Searching bins and dumpsters',
            'Vineyard and winery job',
            'Redesigned business management console (/management)',
            'Redesigned clothing store',
            'New spawn selector',
            'New loading screen'
        ],
        changed: [
            'Tow and taxi jobs now run on server-checked calls and pay fairly',
            'Paychecks pause after 30 minutes of standing still',
            'Gang and drug payouts have limits'
        ],
        fixed: [
            'Dozens of exploits and bugs across inventory, houses, phone, banking, police, EMS and the MDT',
            'Character deletion'
        ],
        removed: []
    },
    {
        version: 'v1.4.1',
        date: '2026-10-03',
        title: 'Fixes',
        added: [],
        changed: [
            'Tow payouts depend on tows done',
            'Taxi fares are capped',
            'Drug labs need you at the lab'
        ],
        fixed: [
            'Taxi cash payout',
            'Fuel payments with bad values'
        ],
        removed: []
    },
    {
        version: 'v1.4.0',
        date: '2026-10-03',
        title: 'Gang menu, drug menu, careers',
        added: [
            'Gang menu (/gangmenu)',
            'Drug menu (/drugmenu)',
            'Careers (/careers)',
            'Bin and dumpster searching',
            'New LSPD garage and vehicle shop',
            'Dealership delivery point with map marker'
        ],
        changed: [
            'Trucker and garbage pay grades',
            'Phone invoices paid at the invoice amount',
            'Police billing limits'
        ],
        fixed: [
            'Phone invoice database error',
            'Several money exploits'
        ],
        removed: []
    },
    {
        version: 'v1.3.0',
        date: '2026-07-21',
        title: 'Vice Beach Roleplay is open',
        added: [
            'The city is officially open, join and start your story'
        ],
        changed: [],
        fixed: [],
        removed: []
    }
];
