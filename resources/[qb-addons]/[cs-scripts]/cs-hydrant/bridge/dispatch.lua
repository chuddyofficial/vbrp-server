-- ═══════════════════════════════════════════
--  DISPATCH BRIDGE (server-only)
-- ═══════════════════════════════════════════
if not IsDuplicityVersion() then return end

Dispatch = {}

local function resolveDispatch()
    if Config.Dispatch ~= "auto" then return Config.Dispatch end
    if GetResourceState("ps-dispatch") == "started" then return "ps-dispatch" end
    if GetResourceState("cd_dispatch") == "started" then return "cd_dispatch" end
    if GetResourceState("qb-dispatch") == "started" then return "qb-dispatch" end
    return "none"
end

Dispatch.System = resolveDispatch()

-- alert: { title, message, coords, jobs (array of job names), code (optional) }
-- Never throws: a missing / restarting dispatch resource must not break the hydrant flow that raised the alert.
function Dispatch.Alert(alert)
    if not alert or not alert.coords then return end

    -- re-resolve lazily: dispatch may have started after this resource did
    local system = Dispatch.System
    if system == "none" and Config.Dispatch == "auto" then
        system = resolveDispatch()
        Dispatch.System = system
    end
    if system == "none" then return end

    local ok, err = pcall(function()
        if system == "ps-dispatch" then
            -- CustomAlert is a CLIENT-only export of ps-dispatch (calling it from the server always errored);
            -- the server-side entry point is this event, same payload shape vbrp-firefighter uses.
            TriggerEvent('ps-dispatch:server:notify', {
                message = alert.message,
                codeName = 'hydrant',
                code = alert.code or '10-90',
                icon = 'fas fa-faucet-drip',
                priority = 2,
                coords = alert.coords,
                street = alert.title,
                alert = {
                    radius = 0, sprite = 436, color = 3, scale = 1.2,
                    length = 5, sound = 'Lose_1st', sound2 = 'GTAO_FM_Events_Soundset',
                    offset = false, flash = true,
                },
                jobs = alert.jobs,
            })
        elseif system == "cd_dispatch" then
            -- cd_dispatch:AddNotification is a server event; the old code also called a client-only export first.
            TriggerEvent('cd_dispatch:AddNotification', {
                job_table = alert.jobs,
                coords = alert.coords,
                title = alert.title,
                message = alert.message,
                flash = 0,
                unique_id = tostring(math.random(100000, 999999)),
                sound = 1,
                blip = {
                    sprite = 436,
                    scale = 1.2,
                    colour = 3,
                    flashes = false,
                    text = alert.title,
                    time = 5,
                    radius = 0,
                },
            })
        elseif system == "qb-dispatch" then
            TriggerEvent('qb-dispatch:AddNotification', {
                job_table = alert.jobs,
                coords = alert.coords,
                title = alert.title,
                message = alert.message,
                flash = 0,
                icon = "fas fa-tint",
                sound = true,
            })
        end
    end)

    if not ok then
        print(("^1[cs-hydrant] dispatch alert via %s failed: %s^0"):format(system, tostring(err)))
    end
end
