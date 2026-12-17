Config = {}

-- ============================================================================
--  VBRP GUIDE - every piece of text the player sees lives in this file.
--  Staff: edit freely. Keep the table shapes, change the strings.
-- ============================================================================

Config.ServerName = 'Vice Beach Roleplay'
Config.Tagline    = 'Player guide'

-- Commands. /help opens the guide; /guide is an alias. Set a name to '' to turn it off.
Config.Command      = 'help'
Config.AliasCommand = 'guide'
-- F1 is the radial menu and F5 is /jobs. Players can rebind in Settings > Key Bindings > FiveM. '' = no default key.
Config.Key          = 'F9'

-- First-join popup (once per character, remembered in character metadata 'seenguide').
Config.Popup = {
    enabled = true,
    delay   = 30,   -- seconds after the character loads (gives the welcome screen time to finish)
    title   = 'Welcome to Vice Beach Roleplay',
    text    = 'New here? The guide takes two minutes: how the economy works, what to do first, jobs, controls, commands and the rules. You can reopen it any time with /help.',
}

-- Job name that counts as "no job" for the checklist.
Config.NoJob = 'unemployed'

-- Tabs shown in the side bar (id must match the sections below).
Config.Tabs = {
    { id = 'welcome',  label = 'Welcome' },
    { id = 'start',    label = 'Getting started' },
    { id = 'jobs',     label = 'Jobs' },
    { id = 'controls', label = 'Controls' },
    { id = 'commands', label = 'Commands' },
    { id = 'rules',    label = 'Rules' },
    { id = 'support',  label = 'Discord & support' },
}

-- ------------------------------------------------------------------ WELCOME
Config.Welcome = {
    title = 'Welcome to Vice Beach Roleplay',
    lead  = 'A serious-economy roleplay city. Money is earned, never handed out, and every dollar you spend was earned by someone.',
    paragraphs = {
        'You start with very little and build a life from it: take an honest job, save, buy a car, rent a place, or join a department and serve the city. The same rules apply to everybody.',
        'The economy is tight on purpose. Wages are modest, prices are real, and crime has risk to match its reward. Play your character, stay in character, and let the story drive the money, not the other way round.',
    },
    pillars = {
        { title = 'Earn it',     text = 'Work a job, run a business or take a risk. Nothing pays out for free.' },
        { title = 'Spend it',    text = 'Food, fuel, rent, repairs and fines all cost real money. Budget like it matters.' },
        { title = 'Role-play it', text = 'Act the way your character would. Fear of losing your life, your car and your cash is the point.' },
        { title = 'Grow',        text = 'Better grades, more job slots (/jobs), businesses and gangs open up as you play.' },
    },
    cta = 'Start with the checklist',
}

-- ------------------------------------------------------------ GETTING STARTED
-- auto = ticks itself from your character:  phone | job | vehicle
-- no auto = manual tick box (saved on your own PC).
Config.Checklist = {
    { id = 'phone',   auto = 'phone',   label = 'Get a phone',               text = 'You need a phone to call, text, and use apps. Buy one from a shop if your inventory has none (open inventory with TAB).' },
    { id = 'bank',                       label = 'Open a bank account',       text = 'Visit any bank or ATM, set up your account and move spare cash into it so it is safe if you are robbed.' },
    { id = 'job',     auto = 'job',     label = 'Get a job',                 text = 'Take a civilian job from the Job Centre. Press F5 or type /jobs to see your jobs, switch between them and go on or off duty.' },
    { id = 'food',                       label = 'Buy food and drink',        text = 'Hunger and thirst are real. Visit a shop or a restaurant and keep a snack and a drink in your pocket.' },
    { id = 'vehicle', auto = 'vehicle', label = 'Find a car',                text = 'Buy one from the vehicle dealer, rent a bike, or catch a taxi until you can afford wheels. Cars you own appear in your garage.' },
    { id = 'rules',                      label = 'Read the rules',            text = 'Open the Rules tab. Breaking them costs more than any job pays.' },
    { id = 'discord',                    label = 'Join the Discord',          text = 'Applications for whitelisted jobs, support and announcements all live there. See the Discord & support tab.' },
}

-- ------------------------------------------------------------------- JOBS
-- group: heading. access: 'Open' (take it at the Job Centre), 'Whitelisted' (apply / hired by the boss), 'Business' (player run).
-- name = the job name in qb-core shared/jobs.lua (only shown as a small tag for staff).
Config.JobGroups = {
    { id = 'civ', label = 'Civilian work', text = 'Open to everyone from the Job Centre. Good, honest, modest pay.', jobs = {
        { name = 'trucker',      label = 'Trucker',       type = 'civilian', access = 'Open', text = 'Pick up cargo and haul it across the state for steady money.' },
        { name = 'miner',        label = 'Miner',         type = 'civilian', access = 'Open', text = 'Dig ore, refine it and sell it on. Higher grades blast and run the pit.' },
        { name = 'recycler',     label = 'Recycler',      type = 'civilian', access = 'Open', text = 'Sort and process the city\'s recyclables at the plant.' },
        { name = 'lumberjack',   label = 'Lumberjack',    type = 'civilian', access = 'Open', text = 'Fell trees and run the mill for timber.' },
        { name = 'fisher',       label = 'Fisher',        type = 'civilian', access = 'Open', text = 'Cast a line, level up your fishing and sell the catch.' },
        { name = 'construction', label = 'Construction',  type = 'civilian', access = 'Open', text = 'Labour on building sites, work up to foreman.' },
        { name = 'garbage',      label = 'Garbage',       type = 'civilian', access = 'Open', text = 'Run a refuse route and keep the streets clean.' },
        { name = 'vineyard',     label = 'Vineyard',      type = 'civilian', access = 'Open', text = 'Pick grapes and make wine from picker to master vintner.' },
        { name = 'bus',          label = 'Bus driver',    type = 'civilian', access = 'Open', text = 'Drive the public bus routes on a timetable.' },
        { name = 'tow',          label = 'Towing',        type = 'civilian', access = 'Open', text = 'Recover broken-down and illegally parked vehicles.' },
        { name = 'hotdog',       label = 'Hotdog seller', type = 'civilian', access = 'Open', text = 'Run a street food stand. Small money, no boss.' },
        { name = 'burgershot',   label = 'Burger Shot',   type = 'civilian', access = 'Business', text = 'Cook, serve and manage the burger restaurant.' },
    } },
    { id = 'biz', label = 'Businesses and trades', text = 'Player-run companies. Apply in game or on Discord.', jobs = {
        { name = 'mechanic',     label = 'LS Customs',    type = 'mechanic', access = 'Business', text = 'Repair, tune and customise vehicles for the public.' },
        { name = 'beeker',       label = 'Beeker\'s Garage', type = 'mechanic', access = 'Business', text = 'Independent garage. Repairs and upgrades.' },
        { name = 'bennys',       label = 'Benny\'s Motor Works', type = 'mechanic', access = 'Business', text = 'Custom builds and bodywork.' },
        { name = 'cardealer',    label = 'Vehicle Dealer', type = 'business', access = 'Business', text = 'Sell cars from the showroom and handle finance.' },
        { name = 'realestate',   label = 'Real Estate',   type = 'business', access = 'Business', text = 'List and sell houses and businesses.' },
        { name = 'taxi',         label = 'Taxi',          type = 'civilian', access = 'Business', text = 'Move people around the city for fares.' },
        { name = 'reporter',     label = 'Reporter',      type = 'media',    access = 'Business', text = 'Report the news, go live and run the media team.' },
        { name = 'lawyer',       label = 'Law Firm',      type = 'legal',    access = 'Whitelisted', text = 'Represent clients in court.' },
        { name = 'judge',        label = 'Judge',         type = 'legal',    access = 'Whitelisted', text = 'Preside over cases and hand down rulings.' },
    } },
    { id = 'pub', label = 'Public service', text = 'Whitelisted. Apply on the Discord; you will be trained before you go on duty.', jobs = {
        { name = 'lspd', label = 'Los Santos Police Department', type = 'leo',  access = 'Whitelisted', text = 'Patrol, investigate and keep the peace. MDT, radar and dispatch included.' },
        { name = 'fbi',  label = 'Federal Bureau of Investigation', type = 'leo', access = 'Whitelisted', text = 'Federal investigations and major cases.' },
        { name = 'lsfd', label = 'Los Angeles Fire Department', type = 'fire', access = 'Whitelisted', text = 'Fight fires, rescue people and respond to hazards.' },
        { name = 'ems',  label = 'Emergency Medical Services', type = 'ems',  access = 'Whitelisted', text = 'Treat the injured and transport patients to hospital.' },
    } },
}

-- --------------------------------------------------------------- CONTROLS
-- Defaults only: players can rebind in Settings > Key Bindings > FiveM.
Config.ControlsNote = 'These are the default keys. You can change most of them in the GTA pause menu: Settings > Key Bindings > FiveM.'
Config.Controls = {
    { group = 'Everyday', items = {
        { key = 'F1',    action = 'Radial menu',        text = 'Quick actions: emotes, vehicle, jobs and more.' },
        { key = 'TAB',   action = 'Inventory',          text = 'Open your inventory.' },
        { key = 'Z',     action = 'Hotbar',             text = 'Show your quick slots.' },
        { key = '1 - 5', action = 'Use quick slot',     text = 'Use the item in that hotbar slot.' },
        { key = 'F5',    action = 'Jobs',               text = 'Your jobs, switching and duty (also /jobs).' },
        { key = 'HOME',  action = 'Scoreboard',         text = 'See who is online.' },
        { key = 'K',     action = 'Tablet',             text = 'Open the tablet (also /tablet).' },
        { key = 'E',     action = 'Interact',           text = 'Doors, shops, targets and prompts.' },
        { key = 'X',     action = 'Cancel',             text = 'Cancel a progress bar.' },
        { key = 'LCTRL', action = 'Crouch',             text = 'Toggle crouch.' },
        { key = 'J',     action = 'Drop bag',           text = 'Drop a bag you are holding.' },
        { key = 'F9',    action = 'This guide',         text = 'Open the help menu (also /help).' },
    } },
    { group = 'Vehicles', items = {
        { key = 'L',      action = 'Lock / unlock',     text = 'Toggle the locks on the nearest vehicle you own.' },
        { key = 'U',      action = 'Remote lock',       text = 'Lock or unlock using the key fob.' },
        { key = 'G',      action = 'Engine',            text = 'Toggle the engine.' },
        { key = 'RSHIFT', action = 'Start engine',      text = 'Start the engine of your vehicle.' },
        { key = 'B',      action = 'Seatbelt',          text = 'Toggle your seatbelt while in a vehicle.' },
        { key = 'Y',      action = 'Cruise control',    text = 'Hold your current speed.' },
    } },
    { group = 'Voice and radio', items = {
        { key = 'F11',   action = 'Voice range',        text = 'Cycle between whisper, normal and shout.' },
        { key = 'LALT',  action = 'Radio talk',         text = 'Hold to talk on your radio channel.' },
        { key = 'LALT',  action = 'Tackle / mouse focus', text = 'Also used by tackle and menu focus. Rebind if you want them apart.' },
    } },
    { group = 'Emergency services', items = {
        { key = 'B',     action = 'Panic button',       text = 'Police: alert dispatch and on-duty officers that you need help.' },
        { key = 'Q',     action = 'Emergency lights',   text = 'Toggle the light bar on an emergency vehicle.' },
        { key = 'E',     action = 'Horn / siren extras', text = 'Hold in an emergency vehicle for the horn pattern.' },
        { key = 'F10',   action = 'News menu',          text = 'Media team: go live and open the news tools.' },
    } },
    { group = 'Related commands', items = {
        { key = '/crosshair', action = 'Crosshair editor', text = 'Style, colour and size of your crosshair.' },
        { key = '/elsedit',   action = 'Siren / lights editor', text = 'Emergency vehicle lighting and sound setup.' },
    } },
}

-- --------------------------------------------------------------- COMMANDS
-- Player commands only. Staff commands do not belong here.
Config.Commands = {
    { cmd = '/help',        text = 'Open this guide (also /guide).' },
    { cmd = '/jobs',        text = 'Open your job list: switch jobs and go on or off duty.' },
    { cmd = '/switchjob',   args = '<job>', text = 'Switch straight to a job you already have.' },
    { cmd = '/duty',        text = 'Toggle on or off duty.' },
    { cmd = '/job',         text = 'Show your current job and grade.' },
    { cmd = '/id',          text = 'Show your server ID.' },
    { cmd = '/cash',        text = 'Show the cash in your pocket.' },
    { cmd = '/bank',        text = 'Show your bank balance.' },
    { cmd = '/me',          args = '<action>', text = 'Describe what your character is doing, shown above your head.' },
    { cmd = '/do',          args = '<description>', text = 'Describe the scene or the result of an action.' },
    { cmd = '/ooc',         args = '<message>', text = 'Out-of-character chat. Keep it short.' },
    { cmd = '/crosshair',   text = 'Open the crosshair editor. "/crosshair off" hides it.' },
    { cmd = '/fishing',     text = 'See your fishing level and stats.' },
    { cmd = '/tablet',      text = 'Open the tablet.' },
    { cmd = '/resetparachute', text = 'Repack a used parachute.' },
    { cmd = '/endlive',     text = 'Reporters: end your live broadcast.' },
    { cmd = '/elsedit',     text = 'Open the emergency lights and siren editor (emergency vehicles).' },
}

-- ------------------------------------------------------------------ RULES
Config.RulesIntro = 'Short version: be respectful, stay in character, value your life. Staff decisions are final; ask on Discord if something is unclear.'
Config.Rules = {
    { title = 'Respect everyone',      text = 'No harassment, hate speech, racism or targeting people out of character. Roleplay is a shared story.' },
    { title = 'Stay in character',     text = 'Do not discuss game mechanics, staff or other platforms in IC chat (no metagaming). Use /ooc sparingly.' },
    { title = 'Value your life',       text = 'Act as if you could really be hurt or killed. No fail-RP: do not run guns blazing into police, do not ignore injuries.' },
    { title = 'No RDM or VDM',         text = 'Do not kill or run over people without a roleplay reason and a build-up. Every shooting needs a story.' },
    { title = 'New Life Rule',         text = 'After you are fully killed you forget the events that led to it and may not return to take revenge.' },
    { title = 'No exploits or cheats', text = 'Bugs must be reported, never abused. Cheats, mod menus and duping items mean a permanent ban.' },
    { title = 'Fair crime',            text = 'Crimes need the right number of people, enough police and a real reason. Do not rob new players for fun.' },
    { title = 'Respect the economy',   text = 'No cash trading outside the game, no scamming outside of roleplay and no abusing job loops.' },
    { title = 'Staff and reports',     text = 'Listen to staff. Report problems on Discord with clips or details, not in the middle of a scene.' },
}

-- ---------------------------------------------------------------- SUPPORT
-- Placeholder links: replace the url values. Clicking "Copy" copies the link so the player can paste it in a browser.
Config.Support = {
    intro = 'Need a hand, want to apply for a whitelisted job or report a problem? Come and say hello.',
    cards = {
        { label = 'Discord',      text = 'Announcements, applications, tickets and the community.', url = 'https://discord.gg/your-invite-here' },
        { label = 'Website',      text = 'News, rules and server information.',                    url = 'https://example.com' },
        { label = 'Support ticket', text = 'Open a ticket in the Discord #support channel for help from staff.', url = 'https://discord.gg/your-invite-here' },
        { label = 'Ban appeals',  text = 'Think a ban was a mistake? Appeal in the Discord.',       url = 'https://discord.gg/your-invite-here' },
    },
}
