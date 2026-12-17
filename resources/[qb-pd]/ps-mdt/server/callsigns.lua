-- PD call signs are PHONETIC-NUMBER, e.g. ALPHA-01, LIMA-15, ZULU-99.
-- The officer picks the NATO word from a dropdown and types their unit number next to it.
-- MDTNormalizeCallsign returns the canonical value ('LIMA-15') or nil, so a call sign is only ever stored complete.
MDT_NATO = { 'Alpha', 'Bravo', 'Charlie', 'Delta', 'Echo', 'Foxtrot', 'Golf', 'Hotel', 'India', 'Juliett', 'Kilo', 'Lima', 'Mike',
    'November', 'Oscar', 'Papa', 'Quebec', 'Romeo', 'Sierra', 'Tango', 'Uniform', 'Victor', 'Whiskey', 'X-ray', 'Yankee', 'Zulu' }

local lookup = {}
for _, word in ipairs(MDT_NATO) do lookup[word:lower()] = word:upper() end

local MAX_DIGITS = 3 -- 1 to 3 digits; leading zeroes are kept as typed ("01" stays "01")

-- Builds 'LIMA-15' from the two parts, or nil when either part is missing or invalid.
function MDTBuildCallsign(word, number)
    if type(word) ~= 'string' then return nil end
    word = lookup[(word:gsub('^%s+', ''):gsub('%s+$', '')):lower()]
    if not word then return nil end
    number = tostring(number == nil and '' or number):gsub('^%s+', ''):gsub('%s+$', '')
    if not number:match('^%d+$') or #number > MAX_DIGITS then return nil end
    return word .. '-' .. number
end

-- Accepts 'Lima 15', 'lima-15', 'LIMA-15' and returns 'LIMA-15', or nil for anything else
-- (a bare word, a bare number, 'LIMA-', 'PD 00', 'LIMA-undefined', ...).
function MDTNormalizeCallsign(value)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local word, number = value:match('^([%a%-]+)[%s%-]+(%d+)$')
    if not word then return nil end
    return MDTBuildCallsign(word, number)
end
