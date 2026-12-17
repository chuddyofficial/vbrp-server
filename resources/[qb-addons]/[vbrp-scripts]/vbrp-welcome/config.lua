Config = {}

Config.ServerName = 'Vice Beach Roleplay'
Config.Tagline    = 'Serious roleplay on the Vice Beach strip'
Config.Discord    = 'discord.gg/vicebeachrp'

-- The countdown shown in the corner. When it reaches 0 the screen closes by itself (the player can also close it
-- at any time, or pause the timer to keep reading).
Config.Seconds = 60

-- Which pages each kind of player sees, in order. Page ids are defined below.
Config.PagesNew       = { 'welcome', 'character', 'start', 'controls', 'rules', 'updates', 'ready' }
Config.PagesReturning = { 'welcome', 'character', 'updates', 'ready' }

-- Returning players can turn the screen off for themselves with the checkbox (kept on their own PC).
-- A brand new character always sees it.
Config.AllowOptOut = true

-- A new character waits this many seconds after loading before the screen can open, so it never appears on top of
-- the clothing creator. It then keeps waiting while any menu has the mouse.
Config.NewCharacterDelay = 4

-- ---------------------------------------------------------------------------------------------------------------
-- Page content (plain text only). Edit freely.
-- ---------------------------------------------------------------------------------------------------------------

Config.StartSteps = {
    { title = 'Open your inventory', text = 'You start with your ID card, phone and a little cash. Check what you are carrying.' },
    { title = 'Find work',           text = 'Type /careers to browse civilian jobs, or use the Job Center on your tablet.' },
    { title = 'Look the part',       text = 'Visit a clothing store any time to change your outfit.' },
    { title = 'Meet the city',       text = 'Walk the strip, talk to people and take your time. Every character starts somewhere.' },
    { title = 'Join the Discord',    text = 'Staff, support and the full changelog live in our Discord.' },
}

Config.Controls = {
    { key = 'M',        text = 'Phone (in a vehicle: car radio and navigation)' },
    { key = 'F5',       text = 'Job menu: switch jobs, favourites, duty time' },
    { key = 'B',        text = 'Seatbelt' },
    { key = 'CAPS',     text = 'Cruise control' },
    { key = 'Y',        text = 'HUD settings, hold F9 to peek at the full HUD' },
    { key = '/shop',    text = 'VBRP marketplace (Beach Coins)' },
    { key = '/progress',text = 'Levels, achievements and titles' },
    { key = '/careers', text = 'Browse civilian careers' },
    { key = '/report',  text = 'Contact staff' },
}

Config.Rules = {
    { title = 'Stay in character',   text = 'Keep out-of-game knowledge out of the city. Use realistic names and stories.' },
    { title = 'Value your life',     text = 'Act like your character wants to live. Do not take risks a real person would not.' },
    { title = 'No random violence',  text = 'No killing or ramming without a roleplay reason, and no trolling.' },
    { title = 'Play fair',           text = 'No powergaming, no exploits, no cheats. Report bugs instead of using them.' },
    { title = 'Respect everyone',    text = 'Players and staff are people. Keep it fun for the whole city.' },
}

Config.Updates = {
    { version = 'v1.8.1', title = 'New character screen', lines = { 'New character selection and creation', 'Delete needs you to type DELETE', 'This welcome screen' } },
    { version = 'v1.8.0', title = 'Mechanics, jobs and a new tablet', lines = { 'Mechanic business with quotes, parts and tuning', 'New job menu (F5) and a brand new tablet', 'Link your Discord at link.chnexus.net' } },
    { version = 'v1.7.0', title = 'New phone and tighter security', lines = { 'New phones: press M', 'Fines and bills arrive on your phone', 'Many exploits closed' } },
}
