--[[
    Apex Scriptz — apex_pausemenu (Advanced Pause Menu)
    Client Apex Lib — NUI bridge + client→server callback bus
    ────────────────────────────────────────────────────────────
    This is the single seam between Lua and the NUI for the CLIENT.
    It mirrors apex_banking/build/client/apex_lib.lua exactly (same
    promise-based callback bus, same pack/unpackPacked idiom) but:

      • uses the `apex_pausemenu:` net-event prefix (per the contract), and
      • is SELF-CONTAINED for notifications. apex_banking funnels notify
        through a separate shared/integrations.lua; this resource has no
        such file, so Apex.Notify here does its own provider detection
        (apex_notify / ox_lib / okok / mythic / ESX / QB) and falls back
        to the built-in NUI toast. Keeping it here means EVERY notify in
        the resource (server-pushed or client-side) routes through one
        place — swap providers once and it changes everywhere.

    Public surface (the rest of the client codes against THIS):
        Apex.SendUI(action, data)     → SendNUIMessage({ action, payload })
        Apex.Notify(message, type, d) → routed toast
        Apex.Callback(name, ...)      → blocking client→server request
        Apex.RegisterCallback(n, fn)  → server→client handler (parity)
]]

Apex = Apex or {}

-- ─── NUI message helper ────────────────────────────────────
-- One canonical envelope shape `{ action, payload }`. The NUI's
-- message listener (html/js/app.js) switches on `action` and reads
-- `payload`, so every Lua→JS message MUST go through here to stay on
-- contract — never call SendNUIMessage with an ad-hoc shape elsewhere.
local function sendUI(action, data)
    SendNUIMessage({ action = action, payload = data or {} })
end
Apex.SendUI = sendUI

-- ════════════════════════════════════════════════════════════
-- NOTIFICATIONS
-- ════════════════════════════════════════════════════════════
-- Provider auto-detection, evaluated lazily (per notify) so that a
-- notify resource started AFTER us is still picked up. Returns the
-- string id of the first available provider, or 'builtin' for the
-- NUI toast fallback that ships with this resource.
local function detectNotifyProvider()
    if GetResourceState('apex_notify')   == 'started' then return 'apex_notify' end
    if GetResourceState('ox_lib')        == 'started' then return 'ox_lib'      end
    if GetResourceState('okokNotify')    == 'started' then return 'okok'        end
    if GetResourceState('mythic_notify') == 'started' then return 'mythic'      end
    if GetResourceState('es_extended')   == 'started' then return 'esx'         end
    if GetResourceState('qb-core')       == 'started' then return 'qb'          end
    if GetResourceState('qbx_core')      == 'started' then return 'qb'          end
    return 'builtin'
end

-- Core client-side dispatcher. `type` ∈ info|success|warning|error.
-- Title/duration default from Config.notify so the look is consistent
-- with the rest of the suite. The built-in branch posts a `notify`
-- message the NUI renders as a toast — this is the fallback used when
-- no external notify resource is running.
local function clientNotify(message, kind, title, duration)
    -- Notifications shown by the pause menu can be turned off entirely.
    if not (Config and Config.features and Config.features.notifications) then return end
    kind     = kind     or 'info'
    title    = title    or (Config and Config.notify and Config.notify.title)    or 'Pause Menu'
    duration = duration or (Config and Config.notify and Config.notify.duration) or 4000

    local provider = detectNotifyProvider()
    if provider == 'apex_notify' and GetResourceState('apex_notify') == 'started' then
        exports['apex_notify']:Notify(message, kind, title, duration)
    elseif provider == 'ox_lib' and GetResourceState('ox_lib') == 'started' then
        exports.ox_lib:notify({ title = title, description = message, type = kind, duration = duration })
    elseif provider == 'okok' and GetResourceState('okokNotify') == 'started' then
        exports['okokNotify']:Alert(title, message, duration, kind)
    elseif provider == 'mythic' and GetResourceState('mythic_notify') == 'started' then
        exports['mythic_notify']:SendAlert(kind, message, duration)
    elseif provider == 'esx' and GetResourceState('es_extended') == 'started' then
        -- ESX's getSharedObject can briefly be unavailable during boot;
        -- guard so a notify never throws and takes down the caller.
        local ok, ESX = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok and ESX and ESX.ShowNotification then
            ESX.ShowNotification(message)
        else
            sendUI('notify', { title = title, message = message, type = kind, duration = duration })
        end
    elseif provider == 'qb' and (GetResourceState('qb-core') == 'started' or GetResourceState('qbx_core') == 'started') then
        TriggerEvent('QBCore:Notify', message, kind, duration)
    else
        -- Built-in NUI toast (always available — the pause menu's own fallback)
        sendUI('notify', {
            title    = title,
            message  = message,
            type     = kind,
            duration = duration,
            position = (Config and Config.notify and Config.notify.position) or 'top-right',
        })
    end
end

-- Public notify. Other client files (ui.lua, exports.lua) call this.
function Apex.Notify(message, kind, duration)
    clientNotify(message, kind,
        (Config and Config.notify and Config.notify.title) or 'Pause Menu', duration)
end

-- Server → client notify bridge. server/apex_lib.lua pushes a toast by
-- TriggerClientEvent('apex_pausemenu:notify', src, { title, message, type, duration }).
-- It sends ONE table (a single payload travels the net boundary cleanly and
-- keeps the field names self-documenting), so we unpack the table here —
-- NOT positional args (the previous (title, message, ...) signature put the
-- whole table into `title` and left the rest nil, rendering an empty toast).
RegisterNetEvent('apex_pausemenu:notify', function(data)
    data = data or {}
    clientNotify(data.message, data.type, data.title, data.duration)
end)

-- ════════════════════════════════════════════════════════════
-- CLIENT → SERVER CALLBACK BUS (blocking, promise-backed)
-- ════════════════════════════════════════════════════════════
-- Each request gets a monotonically increasing id so concurrent
-- callbacks (e.g. a refresh firing while a save is in flight) cannot
-- collide. We `Citizen.Await` the promise so callers read the result
-- as a normal return value — the whole bus is invisible to them.
local callbacks = {}
local cbCounter = 0

-- WHY pack/unpackPacked instead of plain varargs: a callback can
-- legitimately return `nil` in the middle of its result list
-- (e.g. reply(player, server, isAdmin, nil, pages, ...)). A bare
-- `{...}` would lose the trailing values after the first nil because
-- `#t` stops at the hole. Storing the explicit arity `n` and using
-- table.unpack(t, 1, n) preserves embedded nils faithfully.
local function pack(...)
    return { n = select('#', ...), ... }
end

local function unpackPacked(t)
    return table.unpack(t, 1, t.n or #t)
end

--- Apex.Callback(name, ...) — blocking client→server request.
-- Triggers the named server callback (registered server-side with
-- Apex.RegisterCallback) and yields the current coroutine until the
-- server replies on apex_pausemenu:cbResp. Returns whatever the server's
-- reply(...) passed, with embedded nils intact.
function Apex.Callback(name, ...)
    cbCounter = cbCounter + 1
    local id = cbCounter
    local p = promise.new()
    callbacks[id] = function(...)
        callbacks[id] = nil
        p:resolve(pack(...))
    end
    TriggerServerEvent('apex_pausemenu:cb', name, id, ...)
    return unpackPacked(Citizen.Await(p))
end

-- Server reply handler: resolve the matching pending promise. Unknown
-- ids (a late reply after the promise was already dropped) are ignored.
RegisterNetEvent('apex_pausemenu:cbResp', function(id, ...)
    local fn = callbacks[id]
    if fn then fn(...) end
end)

-- ════════════════════════════════════════════════════════════
-- SERVER → CLIENT CALLBACK BUS (parity with apex_banking)
-- ════════════════════════════════════════════════════════════
-- Kept for symmetry so the server can request data FROM a client if a
-- future feature needs it (e.g. asking the client for its current ped
-- coords). Not used by the pause menu today, but cheap to keep and it
-- matches the apex pattern exactly.
local clientHandlers = {}
function Apex.RegisterCallback(name, fn)
    clientHandlers[name] = fn
end

RegisterNetEvent('apex_pausemenu:scb', function(name, id, ...)
    local fn = clientHandlers[name]
    if fn then
        TriggerServerEvent('apex_pausemenu:scbResp', id, fn(...))
    end
end)

-- ─── UI close helper ───────────────────────────────────────
-- A minimal, always-available close path. main.lua registers the rich
-- closeMenu() (stops the map anim, fades blur, etc.); this lightweight
-- handler is the safety net the NUI's ESC key relies on: it releases
-- focus immediately, then defers to the global closeMenu() if present
-- so the full teardown (anim/blur) still runs. Returns {} per contract.
RegisterNUICallback('ui_close', function(_, cb)
    cb({})
    SetNuiFocus(false, false)
    -- Defer to the full teardown defined in main.lua when it exists,
    -- so closing via ESC/keydown is identical to the X button.
    if _G.closeMenu then
        _G.closeMenu()
    end
end)

-- Public notify export (also re-exported in exports.lua for parity).
exports('Notify', function(message, kind, duration)
    Apex.Notify(message, kind, duration)
end)
