Config = {}

Config.Duration = 30            -- seconds the marker stays where the player left
Config.DrawDistance = 60.0      -- only drawn for players closer than this (metres)
Config.MaxMarkers = 12          -- oldest marker is dropped when more than this exist
Config.ShowTo = 'all'           -- 'all' = everyone nearby, 'staff' = only players with the ACE `Config.StaffAce`
Config.StaffAce = 'command.kick'
Config.ShowName = true          -- character name on the card (false = only the server ID)
Config.CacheSeconds = 10        -- how often the last known position is remembered, used when the ped is already gone

-- Kept in roleplay: the card says the person left with a headache (no server ID, no OOC reason on screen)
Config.Title = 'HEADACHE'
Config.Subtitle = 'Left with a splitting headache'
Config.Reasons = {              -- first match on the drop reason wins (case-insensitive plain text)
    { match = 'timed out',  label = 'Lost connection' },
    { match = 'timeout',    label = 'Lost connection' },
    { match = 'kicked',     label = 'Removed by staff' },
    { match = 'banned',     label = 'Removed by staff' },
    { match = 'exiting',    label = 'Quit the game' },
    { match = 'disconnect', label = 'Quit the game' },
}
Config.DefaultReason = 'Disconnected'

Config.Color = { r = 255, g = 79, b = 158 }   -- VBRP pink
