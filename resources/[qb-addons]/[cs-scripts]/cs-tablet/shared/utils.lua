Utils = {}

function Utils.CanAccessModule(moduleKey, jobName)
    local mod = Config.Modules[moduleKey]
    if not mod or not mod.enabled then return false end
    if not mod.jobs then return true end
    for _, job in ipairs(mod.jobs) do
        if job == jobName then return true end
    end
    return false
end

function Utils.GetAvailableModules(jobName)
    local list = {}
    for key, mod in pairs(Config.Modules) do
        if Utils.CanAccessModule(key, jobName) then
            list[#list + 1] = { key = key, label = mod.label, icon = mod.icon }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end
