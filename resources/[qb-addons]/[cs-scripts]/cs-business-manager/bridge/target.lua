-- ═══════════════════════════════════════════
--  TARGET BRIDGE (client-only)
-- ═══════════════════════════════════════════
if IsDuplicityVersion() then return end

Target = {}

local function resolveTarget()
    if Config.Target ~= "auto" then return Config.Target end
    if GetResourceState("ox_target") == "started" then return "ox_target" end
    if GetResourceState("ox_target") == "started" then return "ox_target" end
    return "none"
end

Target.System = resolveTarget()

-- options: array of { icon, label, onSelect, distance, item(optional) }
function Target.AddBoxZone(name, coords, size, heading, options)
    if Target.System == "ox_target" then
        exports.ox_target:addBoxZone({
            coords = coords,
            size = size,
            rotation = heading,
            debug = false,
            options = (function()
                local opts = {}
                for _, o in ipairs(options) do
                    opts[#opts + 1] = {
                        name = name .. "_" .. (o.label or "opt"),
                        icon = o.icon,
                        label = o.label,
                        distance = o.distance or 2.0,
                        onSelect = o.onSelect,
                    }
                end
                return opts
            end)(),
        })
    elseif Target.System == "ox_target" then
        exports['ox_target']:AddBoxZone(name, coords, size.x, size.y, {
            name = name,
            heading = heading,
            debugPoly = false,
            minZ = coords.z - (size.z / 2),
            maxZ = coords.z + (size.z / 2),
        }, {
            options = (function()
                local opts = {}
                for _, o in ipairs(options) do
                    opts[#opts + 1] = {
                        icon = o.icon,
                        label = o.label,
                        action = o.onSelect,
                    }
                end
                return opts
            end)(),
            distance = options[1] and options[1].distance or 2.0,
        })
    end
end

function Target.RemoveZone(name)
    if Target.System == "ox_target" then
        exports.ox_target:removeZone(name)
    elseif Target.System == "ox_target" then
        exports['ox_target']:RemoveZone(name)
    end
end
