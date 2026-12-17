--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    Localization loader (SHARED — runs on client AND server)
    ────────────────────────────────────────────────────────────
    WHY a dedicated loader instead of stuffing the resolver into en.lua
    (the way apex_banking does with `Locales.t`):
      • This file is listed FIRST in the locales load order in the
        fxmanifest, so `Locales` and the global `L()` resolver exist
        before any individual <lang>.lua runs. Each language file then
        only has to *add* its own sub-table — it never owns the logic.
      • Both the client (notifications, key-press warnings) and the
        server (callback error strings) need the exact same resolver,
        so it lives in shared/ and is loaded by both runtimes.

    Public surface defined here:
      • Locales              — the global table every <lang>.lua fills.
      • L(key, ...)          — global string resolver with %s formatting.
      • GetLocaleTable(lang) — returns a whole language table (sent to
                               the NUI in the `bootstrap` payload so JS
                               can render every label without round-trips).
]]

-- Single shared registry. Guarded with `or {}` because the load order is
-- not something we want this file to *depend* on — if for any reason a
-- language file were parsed first, it would create the table and we just
-- reuse it. This is the same defensive idiom apex_banking uses.
Locales = Locales or {}

-- The language we always fall back to. EN is the master: it is guaranteed
-- to define every key, so resolving against it last means a missing
-- translation degrades to English rather than to a raw key.
local FALLBACK_LANG = 'en'

--- Resolve the active language code at call time.
-- WHY read it lazily (each call) rather than caching: Config is loaded as a
-- shared_script and an admin/server owner can hot-set Config.locale; the UI
-- language selector can also be wired to flip it. Reading it live keeps a
-- single source of truth and avoids a stale snapshot.
local function activeLang()
    return (Config and Config.locale) or FALLBACK_LANG
end

--- L(key, ...) — translate `key` for the active language and interpolate args.
-- Resolution order (first hit wins):
--     1. Locales[Config.locale][key]   — the configured language
--     2. Locales['en'][key]            — English fallback (master)
--     3. key                           — last resort, so the UI shows the
--                                        raw key instead of crashing/blanking,
--                                        which makes missing strings obvious.
--
-- Formatting: extra varargs are substituted into the string. We attempt a
-- real `string.format(str, ...)` first (so callers can use %s, %d, %.2f, %%,
-- positional precision, etc.) but wrap it in pcall — a translator who writes
-- a literal "100%" without escaping it, or a mismatched arg count, would
-- otherwise hard-error and take down the calling event. On any format error
-- we fall back to a forgiving sequential %s replacement, and if even that is
-- irrelevant (no args) we return the raw string. This makes the locale system
-- impossible to break from data alone.
function L(key, ...)
    local lang = activeLang()
    local langTbl = Locales[lang]
    local str = (langTbl and langTbl[key])
        or (Locales[FALLBACK_LANG] and Locales[FALLBACK_LANG][key])
        or key

    -- Nothing to interpolate → return the resolved string verbatim.
    if select('#', ...) == 0 then
        return str
    end

    -- Preferred path: full string.format support, guarded so bad data
    -- (unescaped % signs, wrong arg counts) cannot throw to the caller.
    local ok, formatted = pcall(string.format, str, ...)
    if ok then
        return formatted
    end

    -- Forgiving fallback: replace each %s placeholder with the next arg in
    -- order. Mirrors apex_banking's Locales.t behaviour so existing strings
    -- that only ever use %s keep working identically.
    local args, i = { ... }, 0
    local replaced = (str:gsub('%%s', function()
        i = i + 1
        return tostring(args[i])
    end))
    return replaced
end

--- GetLocaleTable(lang) — return the full string table for a language.
-- Used by client/main.lua to put the active language map into the `bootstrap`
-- NUI payload (`locale = GetLocaleTable(Config.locale)`), so the front-end can
-- look strings up locally with zero NUI callbacks. Falls back to the master
-- table when an unknown code is requested, and returns the language code
-- unchanged is never desirable here, so we always hand back a real table.
function GetLocaleTable(lang)
    lang = lang or activeLang()
    return Locales[lang] or Locales[FALLBACK_LANG] or {}
end

--- GetLocaleCodes() — list of every language code currently registered.
-- Convenience used by the UI SETTINGS language selector so the dropdown can
-- be built dynamically from whatever <lang>.lua files are shipped, instead of
-- being hard-coded. Excludes nothing — every Locales.<code> sub-table counts.
function GetLocaleCodes()
    local codes = {}
    for code, tbl in pairs(Locales) do
        -- `type(tbl) == 'table'` guards against any non-table fields that
        -- might be attached to the global Locales registry in the future.
        if type(tbl) == 'table' then
            codes[#codes + 1] = code
        end
    end
    table.sort(codes)
    return codes
end
