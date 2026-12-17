--[[
    Apex Scriptz — apex_notify
    Shared utilities
]]

function apex_debug(message)
    if not Config.Debug then return end
    print(('[apex_notify] %s'):format(message))
end

-- Returns the localised string for key, falling back to 'en' then the key itself.
function apex_locale(key)
    local locale = Locales and Locales[Config.Locale] or nil
    if locale and locale[key] then return locale[key] end
    if Locales and Locales['en'] and Locales['en'][key] then return Locales['en'][key] end
    return key
end
