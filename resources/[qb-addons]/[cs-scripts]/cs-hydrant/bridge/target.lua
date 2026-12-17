-- ═══════════════════════════════════════════
--  TARGET BRIDGE (client-only)
-- ═══════════════════════════════════════════
-- ox_target is the only wired target system (the old qb-target branch was an unreachable copy of the
-- ox_target one and has been removed).
if IsDuplicityVersion() then return end

Target = {}

-- Resolved lazily (not once at script load) because ox_target may still be "starting" when this
-- resource's client scripts first execute, especially behind a long server.cfg resource list —
-- caching "none" forever at load time would silently disable every hydrant interaction.
local function resolveTarget()
    if Config.Target == "ox_target" or Config.Target == "auto" then
        if GetResourceState("ox_target") == "started" then return "ox_target" end
    end
    return "none"
end

setmetatable(Target, {
    __index = function(t, k)
        if k == "System" then return resolveTarget() end
        return nil
    end,
})

local registeredModels = nil -- the model list we registered, so removal always matches

-- options: array of { icon, label, distance, canInteract(entity), action(entity) }
function Target.AddTargetModel(models, options)
    if Target.System == "none" then
        print("^1[cs-hydrant] ox_target is not started - hydrant interactions will not appear.^0")
        return false
    end

    local oxOptions = {}
    for i, o in ipairs(options) do
        oxOptions[i] = {
            name = ("cs_hydrant_%d"):format(i),
            icon = o.icon,
            label = o.label,
            distance = o.distance or 2.5,
            canInteract = function(entity)
                if not o.canInteract then return true end
                return o.canInteract(entity) == true
            end,
            onSelect = function(data)
                o.action(data.entity)
            end,
        }
    end

    -- re-registering the same names would stack duplicate options
    if registeredModels then Target.RemoveTargetModel(registeredModels) end

    local ok, err = pcall(function() exports.ox_target:addModel(models, oxOptions) end)
    if not ok then
        print(("^1[cs-hydrant] ox_target:addModel failed - %s^0"):format(err))
        return false
    end
    registeredModels = models
    return true
end

function Target.RemoveTargetModel(models)
    if Target.System == "ox_target" then
        local names = {}
        for i = 1, 16 do names[i] = ("cs_hydrant_%d"):format(i) end
        pcall(function() exports.ox_target:removeModel(models or registeredModels, names) end)
    end
    registeredModels = nil
end
