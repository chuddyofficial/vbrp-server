-- ═══════════════════════════════════════════
--  PROGRESS BAR BRIDGE (client-only)
-- ═══════════════════════════════════════════
if IsDuplicityVersion() then return end

Progress = {}

local function resolveProgress()
    if Config.ProgressBar == "ox" or (Config.ProgressBar == "auto" and GetResourceState("ox_lib") == "started" and lib) then
        return "ox"
    end
    return "qb"
end

Progress.System = resolveProgress()

-- opts: { duration, label, canCancel, disableMovement, disableCombat, onFinish, onCancel }
function Progress.Run(opts)
    if Progress.System == "ox" then
        local success = lib.progressBar({
            duration = opts.duration,
            label = opts.label,
            canCancel = opts.canCancel ~= false,
            disable = {
                move = opts.disableMovement,
                combat = opts.disableCombat,
                car = opts.disableMovement,
            },
        })
        if success then
            if opts.onFinish then opts.onFinish() end
        else
            if opts.onCancel then opts.onCancel() end
        end
    else
        local QBCore = exports['qb-core']:GetCoreObject()
        QBCore.Functions.Progressbar("cs_hydrant_progress", opts.label, opts.duration, false, opts.canCancel ~= false, {
            disableMovement = opts.disableMovement,
            disableCarMovement = opts.disableMovement,
            disableMouse = false,
            disableCombat = opts.disableCombat,
        }, {}, {}, {}, function()
            if opts.onFinish then opts.onFinish() end
        end, function()
            if opts.onCancel then opts.onCancel() end
        end)
    end
end
