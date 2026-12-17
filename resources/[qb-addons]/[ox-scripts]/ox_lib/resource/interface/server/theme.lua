--[[
    Apex theme — lado servidor.
    Persiste o tema global forçado (KVP do servidor) e expõe-o via GlobalState,
    por isso novos jogadores recebem-no automaticamente.

    Permissão: ace 'ox_lib.themeadmin'
    (ex.: add_ace group.admin ox_lib.themeadmin allow) ou admin de framework.
]]

do
    local stored = GetResourceKvpString('ox_lib:forcedTheme')

    if stored then
        local ok, decoded = pcall(json.decode, stored)
        if ok and type(decoded) == 'table' and next(decoded) then
            GlobalState['ox_lib:forcedTheme'] = decoded
        end
    end
end

local ADMIN_ACES = {
    'ox_lib.themeadmin',
    'command',
    'group.admin',
    'group.superadmin',
    'group.god',
    'qbcore.god',
    'qbcore.admin',
    'txadmin.everything',
}

local ESX_ADMIN_GROUPS = { admin = true, superadmin = true, god = true, owner = true }

---Verificação de admin framework-agnóstica (aces primeiro, depois runtime,
---tudo com pcall para nunca rebentar).
---@param source number
---@return boolean
local function isThemeAdmin(source)
    for i = 1, #ADMIN_ACES do
        if IsPlayerAceAllowed(source --[[@as string]], ADMIN_ACES[i]) then return true end
    end

    if GetResourceState('qbx_core') == 'started' then
        local ok, result = pcall(function()
            return exports.qbx_core:HasPermission(source, { 'admin', 'god' })
        end)
        if ok and result then return true end
    end

    if GetResourceState('qb-core') == 'started' then
        local ok, result = pcall(function()
            local QBCore = exports['qb-core']:GetCoreObject()
            return QBCore.Functions.HasPermission(source, 'god') or QBCore.Functions.HasPermission(source, 'admin')
        end)
        if ok and result then return true end
    end

    if GetResourceState('es_extended') == 'started' then
        local ok, result = pcall(function()
            local xPlayer = exports.es_extended:getSharedObject().GetPlayerFromId(source)
            return xPlayer and ESX_ADMIN_GROUPS[xPlayer.getGroup()] or false
        end)
        if ok and result then return true end
    end

    return false
end

lib.callback.register('ox_lib:apxIsThemeAdmin', function(source)
    return isThemeAdmin(source)
end)

local HEX = '^#%x%x%x%x%x%x$'

local NOTIFY_STYLES = { ticket = true, seam = true, compact = true, flood = true }
local PROGRESS_STYLES = { blades = true, classic = true, slim = true, pips = true }
local CIRCLE_STYLES = { ticks = true, solid = true, thin = true }
local TEXTUI_STYLES = { keycap = true, minimal = true, accent = true }

local function clamp(v, min, max, fallback)
    if type(v) ~= 'number' then return fallback end
    if v < min then return min end
    if v > max then return max end
    return v
end

---Sanitiza o tema vindo do cliente — nada chega a outro jogador sem passar
---por aqui (hex validado por padrão, números com clamp).
---@param theme table
---@return table?
local function sanitizeTheme(theme)
    if type(theme) ~= 'table' then return end

    local clean = {}

    clean.accent = type(theme.accent) == 'string' and theme.accent:match(HEX) and theme.accent or '#1F5EFF'
    clean.bg = type(theme.bg) == 'string' and theme.bg:match(HEX) and theme.bg or '#0A0A0B'
    clean.text = type(theme.text) == 'string' and theme.text:match(HEX) and theme.text or '#F4F4F5'
    clean.radius = math.floor(clamp(theme.radius, 0, 16, 8))
    clean.alpha = clamp(theme.alpha, 0.6, 1.0, 1.0)
    clean.glow = clamp(theme.glow, 0.0, 1.0, 1.0)
    clean.motion = theme.motion ~= false

    -- estilos por componente (whitelist — nada de strings livres no broadcast)
    clean.notifyStyle = NOTIFY_STYLES[theme.notifyStyle] and theme.notifyStyle or 'ticket'
    clean.progressStyle = PROGRESS_STYLES[theme.progressStyle] and theme.progressStyle or 'blades'
    clean.circleStyle = CIRCLE_STYLES[theme.circleStyle] and theme.circleStyle or 'ticks'
    clean.textUIStyle = TEXTUI_STYLES[theme.textUIStyle] and theme.textUIStyle or 'keycap'

    -- posição/som NÃO viajam no tema forçado (preferência pessoal)

    return clean
end

RegisterNetEvent('ox_lib:apxSetForcedTheme', function(theme)
    local source = source

    if not isThemeAdmin(source) then return end

    if theme == false or theme == nil then
        GlobalState['ox_lib:forcedTheme'] = false
        DeleteResourceKvp('ox_lib:forcedTheme')
        return
    end

    local clean = sanitizeTheme(theme)
    if not clean then return end

    GlobalState['ox_lib:forcedTheme'] = clean
    SetResourceKvp('ox_lib:forcedTheme', json.encode(clean))
end)
