--[[ ═══════════════════════════════════════════════════════════════════════

    APEX HEIST CREATOR  ·  DISPATCH CONFIGURATION

    Everything about police alerts lives in this one file, and all of it is
    data you can edit. The code that sends the alert (server/dispatch.lua)
    knows nothing about any dispatch resource: it only reads the table
    below. Adding, changing or removing a dispatch never means touching a
    single line of script.

    ▸ 1. Mode          which dispatch is used
    ▸ 2. Style         what every alert is told to draw
    ▸ 3. Builtin       the alert that always works, with no dispatch at all
    ▸ 4. Hook          your own function, before everything else
    ▸ 5. Bridges       one entry per dispatch system (edit these freely)
    ▸ 6. Your own      how to add a dispatch that is not listed

    In game: /heistdispatch          what is installed, what is active
             /heistdispatch test     fires a real alert at your feet
             /heistdispatch fields   every value a payload receives

═══════════════════════════════════════════════════════════════════════ ]]

Config = Config or {}

Config.dispatch = {

-- ═══ 1. WHICH DISPATCH DO YOU USE? ═════════════════════════════════════
-- Pick one. This is the only line most servers ever change.
--
--   'auto'          find it for me: the first dispatch in `probe` below
--                   that is actually running on this server wins.
--
--   'standalone'    I have no dispatch, use the one built into this
--                   script: a notification and a blip on every on-duty
--                   officer. Nothing else to install. (Section 3.)
--
--   name it         I know which one I have, always use that one:
--                     'ps-dispatch'        Project Sloth
--                     'cd_dispatch'        Codesign
--                     'qs-dispatch'        Quasar
--                     'core_dispatch'
--                     'rcore_dispatch'
--                     'tk_dispatch'        TK Scripts
--                     'origen_police'
--                     'plt_departments'    Pluto Department Creator
--                     or any name you add yourself in section 6
--
-- Naming one you do not have is safe: the script says so in the console
-- and falls back to the standalone alert, so alerts are never lost.
mode = 'ps-dispatch',

-- Order the 'auto' mode tries them in. A bridge you add in section 6 is
-- also tried, after this list, even if you never add it here.
probe = {
    'ps-dispatch',
    'cd_dispatch',
    'qs-dispatch',
    'core_dispatch',
    'rcore_dispatch',
    'tk_dispatch',
    'origen_police',
    'plt_departments',
    'linden_outlawalert',
},

-- Send the standalone alert as well as the dispatch one. Leave it true: an
-- officer who does not have the dispatch UI open still gets the blip. Set
-- it false if your dispatch already shows everything and you find it
-- doubled. It always fires when no dispatch handled the alert, whatever
-- this says, so an alert is never lost.
alsoBuiltin = true,

-- ═══ 2. ALERT STYLE ════════════════════════════════════════════════════
-- What every bridge is told to draw. One edit here changes all of them.
alertStyle = {
    sprite   = 161,     -- blip sprite
    color    = 1,       -- blip colour
    scale    = 1.2,
    radius   = 0,       -- metres of search area, 0 = the exact point
    priority = 2,       -- 1 low, 2 normal, 3 high
    flash    = true,
    sound    = true,
},

-- ═══ 3. THE STANDALONE DISPATCH ════════════════════════════════════════
-- The alert this script sends on its own, with no dispatch resource
-- installed anywhere: a notification and a police blip on every on-duty
-- officer (the jobs in Config.police.jobs), for the heist's blipTime
-- seconds. This is what `mode = 'standalone'` uses, and what covers every
-- alert when a dispatch is missing or broken.
builtin = {
    enabled = true,
    blip = { sprite = 161, color = 1, scale = 1.2, flash = true, radius = 60.0 },
},

-- ═══ 4. YOUR OWN HOOK ══════════════════════════════════════════════════
-- Runs before every bridge and receives the same values listed in section
-- 6. Return true to handle the alert yourself and skip everything else.
--
--   customAlert = function(d)
--       TriggerEvent('my_cad:call', d.code, d.message, d.pos)
--       return true
--   end,
customAlert = nil,

-- ═══ 5. BRIDGES ════════════════════════════════════════════════════════
-- One entry per dispatch system. A bridge is used when a resource with its
-- name is started (or the `resource` it names), and it is given the alert
-- as `d` (section 6 lists every field).
--
-- Each entry may use, in this order of preference:
--     serverExport = 'Name'    exports[resource]:Name(payload)
--     serverEvent  = 'name'    TriggerEvent(name, payload) on the server
--     clientEvent  = 'name'    TriggerClientEvent(name, officer, payload)
--                              for each officer on duty, or once to -1
--                              when `broadcast = true`
--     send         = function(d) ... return true end       full control
--
-- When an entry names more than one, they are tried in that order: an
-- export that does not exist on a given build raises and the next shape is
-- tried, which is how one entry covers several versions of the same
-- dispatch. `payload` shapes what is passed.
--
-- These are the systems we ship ready to go. Everything about them is
-- editable: change a field name, add one your build wants, or delete an
-- entry you will never use.
bridges = {

    -- ── ps-dispatch (Project Sloth) ────────────────────────────────────
    ['ps-dispatch'] = {
        -- VBRP: this ps-dispatch's CustomAlert export is CLIENT-only, so the
        -- server raises its own server event with the same table CustomAlert
        -- builds (see ps-dispatch/client/alerts.lua). Jobs are the 'leo' type.
        serverEvent  = 'ps-dispatch:server:notify',
        payload = function(d)
            return {
                message      = d.heistName or d.message,
                codeName     = 'apexheist',
                code         = d.code,
                icon         = 'fas fa-vault',
                priority     = d.priority,
                coords       = vector3(d.pos.x, d.pos.y, d.pos.z),
                street       = d.location,
                info         = d.message,
                alert = {
                    radius = d.radius, sprite = d.sprite, color = d.color, scale = d.scale,
                    length = 3, sound = 'Lose_1st', sound2 = 'GTAO_FM_Events_Soundset',
                    offset = false, flash = d.flash,
                },
                jobs         = { 'leo' },
            }
        end,
    },

    -- ── cd_dispatch (Codesign) ─────────────────────────────────────────
    -- Handled on the SERVER and fanned out to the jobs in job_table, so
    -- the server event is the documented path.
    cd_dispatch = {
        serverExport = 'AddNotification',
        serverEvent  = 'cd_dispatch:AddNotification',
        payload = function(d)
            return {
                job_table = d.jobs,
                coords    = vector3(d.pos.x, d.pos.y, d.pos.z),
                title     = d.title,
                message   = d.message,
                flash     = d.flash and 1 or 0,
                unique_id = d.instanceId,
                sound     = d.sound and 1 or 0,
                blip = {
                    sprite = d.sprite, scale = d.scale, colour = d.color,
                    flashes = d.flash, text = d.heistName,
                    time = math.max(1, math.floor(d.blipTime / 60)), radius = d.radius,
                },
            }
        end,
    },

    -- ── qs-dispatch (Quasar) ───────────────────────────────────────────
    ['qs-dispatch'] = {
        serverExport = 'DispatchAlert',
        serverEvent  = 'qs-dispatch:server:DispatchAlert',
        payload = function(d)
            return {
                job          = d.jobs,
                callLocation = vector3(d.pos.x, d.pos.y, d.pos.z),
                callCode     = { code = d.code, snippet = d.heistName },
                message      = d.message,
                flashes      = d.flash,
                image        = nil,
                blip = {
                    sprite = d.sprite, scale = d.scale, colour = d.color,
                    flashes = d.flash, text = d.heistName, time = d.blipTime * 1000,
                },
            }
        end,
    },

    -- ── core_dispatch ──────────────────────────────────────────────────
    -- Takes positional arguments rather than one table, so it uses `send`.
    core_dispatch = {
        send = function(d)
            TriggerEvent('core_dispatch:addCall', d.code, d.heistName,
                { { icon = 'fa-info-circle', info = d.message } },
                { d.pos.x, d.pos.y, d.pos.z }, d.jobs, d.blipTime * 1000,
                d.sprite, d.color)
            return true
        end,
    },

    -- ── rcore_dispatch ─────────────────────────────────────────────────
    rcore_dispatch = {
        serverExport = 'sendAlert',
        serverEvent  = 'rcore_dispatch:sendAlert',
        payload = function(d)
            return {
                code             = d.code,
                default_priority = d.priority >= 3 and 'high' or 'medium',
                coords           = vector3(d.pos.x, d.pos.y, d.pos.z),
                job              = d.jobs,
                text             = d.message,
                type             = 'alerts',
                blip_time        = d.blipTime,
                blip = { sprite = d.sprite, colour = d.color, scale = d.scale,
                         text = d.heistName, flashes = d.flash, radius = d.radius },
            }
        end,
    },

    -- ── tk_dispatch (TK Scripts) ───────────────────────────────────────
    tk_dispatch = {
        serverExport = 'addCall',
        serverEvent  = 'tk_dispatch:addCall',
        payload = function(d)
            return {
                title   = d.heistName,
                code    = d.code,
                message = d.message,
                coords  = vector3(d.pos.x, d.pos.y, d.pos.z),
                jobs    = d.jobs,
                blip    = { sprite = d.sprite, color = d.color, scale = d.scale },
            }
        end,
    },

    -- ── origen_police ──────────────────────────────────────────────────
    origen_police = {
        serverExport = 'SendAlert',
        serverEvent  = 'origen_police:SendAlert',
        payload = function(d)
            return {
                coords   = vector3(d.pos.x, d.pos.y, d.pos.z),
                title    = d.title,
                type     = 'GENERAL',
                message  = d.message,
                job      = d.jobs[1] or 'police',
                metadata = {},
            }
        end,
    },

    -- ── Pluto Department Creator ───────────────────────────────────────
    -- Wants a readable place name as well as the coordinates: `d.location`
    -- is the nearest known spot, or the coordinates when there is none.
    plt_departments = {
        serverExport = 'CreateDispatchCall',
        serverEvent  = 'plt_departments:server:createDispatchCall',
        payload = function(d)
            return {
                code     = d.code,
                title    = d.title,
                location = d.location,
                coords   = vector3(d.pos.x, d.pos.y, d.pos.z),
                info     = d.message,
            }
        end,
    },

    -- ── linden_outlawalert ─────────────────────────────────────────────
    -- No stable public alert API. Listed so /heistdispatch can say why it
    -- is skipped; the builtin alert covers it.
    linden_outlawalert = {
        unsupported = 'it has no stable alert API',
    },

-- ═══ 6. YOUR OWN DISPATCH ══════════════════════════════════════════════
-- Copy one of the blocks above and change it, or start from this. The name
-- is the resource name unless you set `resource`. An entry named after one
-- of the above REPLACES it, which is how you adapt a fork whose payload is
-- different.
--
-- `payload = function(d)` receives:
--
--   d.code        ten code, e.g. "10-90"
--   d.message     one line describing the crime
--   d.title       code and heist name, e.g. "10-90 Fleeca Bank"
--   d.location    nearest known place, or the coordinates
--   d.pos         { x, y, z }   (use vector3(d.pos.x, d.pos.y, d.pos.z))
--   d.heistName   name of the heist
--   d.heistId     blueprint id
--   d.instanceId  id of this run, the same across all of its alerts
--   d.category    bank / store / jewellery / ...
--   d.blipTime    seconds the blip should last
--   d.source      server id of the player who set it off, 0 if unknown
--   d.jobs        job names that should receive it (Config.police.jobs)
--   d.sprite  d.color  d.scale  d.radius  d.priority  d.flash  d.sound
--                 straight from section 2
--
--     ['my_dispatch'] = {
--         serverExport = 'SendAlert',
--         payload = function(d)
--             return {
--                 coords  = vector3(d.pos.x, d.pos.y, d.pos.z),
--                 job     = d.jobs,
--                 code    = d.code,
--                 title   = d.title,
--                 message = d.message,
--                 blip    = { sprite = d.sprite, colour = d.color,
--                             scale = d.scale, time = d.blipTime },
--             }
--         end,
--     },
--
-- If it is not a single payload, take over completely:
--
--     ['my_dispatch'] = {
--         send = function(d)
--             exports['my_dispatch']:Alert(d.code, d.message, d.pos.x, d.pos.y, d.pos.z)
--             return true          -- true = handled, skip the fallback
--         end,
--     },

},

}
