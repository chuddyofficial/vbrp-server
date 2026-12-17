--[[
    /oxlibtest [secção|list|stop] — teste EXAUSTIVO de todas as UIs do ox_lib (Apex Edition).

    O /oxlibdemo mostra UM exemplo por UI. Este comando percorre cada componente
    com todas as opções da API e todas as variantes de estilo do tema
    (4 notificações, 4 progress bar, 3 progress circle, 3 TextUI), mostra um HUD
    com o passo atual, valida os retornos (confirm/cancel, valores dos inputs,
    resultado do skill check, fechos programáticos...) e imprime um relatório
    no F8 no fim.

    Uso:
      /oxlibtest            corre tudo (12 secções; o ritmo depende de quem testa)
      /oxlibtest notify     corre só uma secção (ver /oxlibtest list)
      /oxlibtest list       lista as secções
      /oxlibtest stop       aborta e fecha o que estiver aberto (também funciona no F8)
      /oxtest               atalho: faz o mesmo que /oxlibtest (com os mesmos argumentos)

    Os estilos são trocados por push direto ao NUI (action 'apxTheme') e NUNCA
    gravam KVP: no fim o tema do jogador (pessoal ou forçado) é reposto.
    Copy em EN (é o que aparece no ecrã), comentários em PT.
]]

local settings = require 'resource.settings'

-- Estado declarado ACIMA de todas as funções (um local declarado depois do
-- uso vira global nil e só rebenta quando o ramo corre).
local state = {
    active = false,
    stop = false,
    step = 0,
    total = 0,
    name = '',
    hint = '',
    started = 0,
    results = {},
}

local NOTIFY_STYLES = { 'ticket', 'seam', 'compact', 'flood' }
local PROGRESS_STYLES = { 'blades', 'classic', 'slim', 'pips' }
local CIRCLE_STYLES = { 'ticks', 'solid', 'thin' }
local TEXTUI_STYLES = { 'keycap', 'minimal', 'accent' }
local NOTIFY_POSITIONS = { 'top-right', 'top', 'top-left', 'center-right', 'center-left', 'bottom-right', 'bottom', 'bottom-left' }
local TEXTUI_POSITIONS = { 'right-center', 'left-center', 'top-center', 'bottom-center' }
local RADIAL_IDS = { 'apx_test_r_vehicle', 'apx_test_r_ping', 'apx_test_r_event', 'apx_test_r_icon', 'apx_test_r_close' }
local ICON_URL = 'https://cdn.jsdelivr.net/npm/@fortawesome/fontawesome-free@6.5.2/svgs/solid/car.svg'

local sections = {}
local order = {}

-- ---------------------------------------------------------------------------
-- Utilitários
-- ---------------------------------------------------------------------------

local function log(fmt, ...)
    local msg = select('#', ...) > 0 and fmt:format(...) or fmt
    print(('^5[oxlibtest]^7 %s'):format(msg))
    state.results[#state.results + 1] = msg
end

local function fail(fmt, ...)
    local msg = select('#', ...) > 0 and fmt:format(...) or fmt
    print(('^1[oxlibtest] FAIL^7 %s'):format(msg))
    state.results[#state.results + 1] = 'FAIL: ' .. msg
end

local function encode(value)
    local ok, str = pcall(json.encode, value)
    if ok then return str end
    return tostring(value)
end

local function stopped() return state.stop end

---Espera `ms` em fatias de 50 ms. Devolve false se o teste foi abortado.
local function pause(ms)
    local deadline = GetGameTimer() + ms

    while GetGameTimer() < deadline do
        if state.stop then return false end
        Wait(50)
    end

    return true
end

---Espera até `fn()` ser verdadeiro (ou timeout). Devolve true se a condição foi satisfeita.
local function waitUntil(fn, timeout)
    local deadline = GetGameTimer() + (timeout or 60000)

    while GetGameTimer() < deadline do
        if state.stop then return false end
        if fn() then return true end
        Wait(100)
    end

    return false
end

local function hint(text) state.hint = text end

---Tema base = forçado (GlobalState) ou pessoal (KVP) ou {}. Nunca grava nada.
local function baseTheme()
    local forced = GlobalState['ox_lib:forcedTheme']
    local theme

    if type(forced) == 'table' and next(forced) then
        theme = table.clone(forced)
    else
        local stored = GetResourceKvpString('ox_lib:apex_theme')

        if stored then
            local ok, decoded = pcall(json.decode, stored)
            if ok and type(decoded) == 'table' then theme = decoded else theme = {} end
        else
            theme = {}
        end
    end

    -- posição/som são preferência pessoal (mesmas KVP do /ox_lib nativo)
    theme.notifyPosition = settings.notification_position
    theme.notifyAudio = settings.notification_audio

    return theme
end

---Aplica overrides de estilo só no NUI (o sanitize do NUI faz merge com os defaults).
local function pushStyles(overrides)
    local theme = baseTheme()

    if overrides then
        for k, v in pairs(overrides) do theme[k] = v end
    end

    SendNUIMessage({ action = 'apxTheme', data = theme })
end

local function restoreTheme() pushStyles(nil) end

---Fecha tudo o que o teste possa ter deixado aberto e repõe o tema.
local function cleanup()
    pcall(lib.closeAlertDialog)
    pcall(lib.closeInputDialog)
    pcall(lib.hideContext)
    pcall(lib.hideMenu)
    pcall(lib.hideTextUI)
    pcall(lib.hideRadial)

    if lib.progressActive() then pcall(lib.cancelProgress) end
    if lib.skillCheckActive() then pcall(lib.cancelSkillCheck) end

    for i = 1, #RADIAL_IDS do pcall(lib.removeRadialItem, RADIAL_IDS[i]) end

    restoreTheme()
end

-- HUD nativo (não passa pelo NUI, por isso nunca compete com o que está a ser testado)
local function drawLine(text, y, scale)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, 230)
    SetTextOutline()
    SetTextJustification(1)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.012, y)
end

local function startHud()
    CreateThread(function()
        while state.active do
            drawLine(('~b~OX_LIB TEST~s~  %02d/%02d  %s'):format(state.step, state.total, state.name), 0.925, 0.34)

            if state.hint ~= '' then
                drawLine('~c~' .. state.hint .. '~s~', 0.952, 0.30)
            end

            drawLine('~c~/oxlibtest stop (chat or F8) aborts~s~', 0.975, 0.26)
            Wait(0)
        end
    end)
end

local function section(key, name, fn)
    sections[key] = { key = key, name = name, run = fn }
    order[#order + 1] = key
end

-- Eventos usados pelo item de contexto com `event` e pelo item "Event" do radial
AddEventHandler('apx_test:ctxEvent', function(args)
    log('context: event apx_test:ctxEvent received, args = %s', encode(args))
    lib.notify({ title = 'Context event', description = 'apx_test:ctxEvent received with args `' .. encode(args) .. '`', type = 'success' })
end)

AddEventHandler('apx_test:radialEvent', function(...)
    log('radial: event apx_test:radialEvent received (%s)', encode({ ... }))
    lib.notify({ title = 'Radial event', description = 'apx_test:radialEvent received from the radial item.', type = 'success' })
end)

-- ---------------------------------------------------------------------------
-- 1. Notificações
-- ---------------------------------------------------------------------------
section('notify', 'Notifications', function()
    hint('Toasts appear at the corner set in /oxlibsettings (default top-right)')

    -- tipos semânticos + sem tipo (o default usa a cor brand)
    local types = { 'success', 'inform', 'warning', 'error', false }

    for i = 1, #types do
        local t = types[i]
        local title = t and (t:sub(1, 1):upper() .. t:sub(2)) or 'No type (brand colour)'

        lib.notify({
            title = title,
            description = ('Notification type **%s**'):format(t or 'nil'),
            type = t or nil,
        })

        if not pause(650) then return end
    end

    if not pause(2500) then return end

    -- opções: ícone custom, cor, animação, alinhamento, duração longa, sem contador, markdown
    hint('Custom icon/colour/animation, title-only, description-only, custom style')
    lib.notify({
        title = 'Custom icon & markdown',
        description = 'Icon **car**, amber colour, *bounce* animation, icon aligned top.\n- first line\n- second line',
        icon = 'car',
        iconColor = '#F59E0B',
        iconAnimation = 'bounce',
        alignIcon = 'top',
        duration = 6000,
        showDuration = false,
    })
    if not pause(800) then return end

    lib.notify({ title = 'Title only', duration = 3000 })
    if not pause(800) then return end

    lib.notify({ description = 'Description only: no title, no icon.', duration = 3000 })
    if not pause(800) then return end

    lib.notify({
        title = 'Custom style',
        description = 'style = { backgroundColor, color, borderRadius }',
        style = { backgroundColor = '#7C3AED', color = '#FFFFFF', borderRadius = 0 },
        duration = 4000,
    })
    if not pause(3500) then return end

    -- mesmo id = atualização in-place
    hint('Same id: the toast must UPDATE in place, not stack')

    for pct = 0, 100, 25 do
        lib.notify({ id = 'apx_test_dl', title = 'Downloading', description = ('Progress **%d%%**'):format(pct), type = 'inform', duration = 4000 })
        if not pause(600) then return end
    end

    lib.notify({ id = 'apx_test_dl', title = 'Download complete', description = 'Same id, final state.', type = 'success', duration = 2500 })
    if not pause(3000) then return end

    -- som (só toca com o áudio ligado nas settings)
    lib.notify({
        title = 'With sound',
        description = settings.notification_audio and 'Audio is ON: you should hear a frontend SELECT.' or 'Audio is OFF in settings: silent by design.',
        type = 'inform',
        sound = { set = 'HUD_FRONTEND_DEFAULT_SOUNDSET', name = 'SELECT' },
    })
    if not pause(2500) then return end

    -- tour pelas 8 posições
    hint('Position tour: one toast per corner/edge')

    for i = 1, #NOTIFY_POSITIONS do
        local pos = NOTIFY_POSITIONS[i]
        lib.notify({ title = pos, description = 'position = ' .. pos, type = 'inform', position = pos, duration = 3500 })
        if not pause(350) then return end
    end

    if not pause(3800) then return end

    -- os 4 estilos do tema
    for i = 1, #NOTIFY_STYLES do
        local style = NOTIFY_STYLES[i]
        hint(('notifyStyle = %s (%d/%d)'):format(style, i, #NOTIFY_STYLES))
        pushStyles({ notifyStyle = style })
        if not pause(150) then return end

        lib.notify({ title = 'Style: ' .. style, description = 'Success toast in the **' .. style .. '** layout.', type = 'success', duration = 3500 })
        if not pause(500) then return end

        lib.notify({ title = 'Style: ' .. style, description = 'Error toast in the same layout.', type = 'error', duration = 3000 })
        if not pause(3600) then return end
    end

    restoreTheme()

    -- caminho por evento (o que os scripts do servidor usam)
    hint('Same toasts through the net events ox_lib:notify / ox_lib:defaultNotify')
    TriggerEvent('ox_lib:notify', { title = 'Via event', description = 'ox_lib:notify triggered locally.', type = 'success' })
    if not pause(600) then return end

    TriggerEvent('ox_lib:defaultNotify', { title = 'Via defaultNotify', description = 'status = warning (v3 compat path)', status = 'warning' })
    if not pause(3000) then return end

    log('notify: 5 types, options, id update, sound, 8 positions, 4 styles, 2 events')
end)

-- ---------------------------------------------------------------------------
-- 2. TextUI
-- ---------------------------------------------------------------------------
section('textui', 'TextUI', function()
    local function show(text, opts, ms)
        lib.showTextUI(text, opts)
        local ok = pause(ms)

        if not lib.isTextUIOpen() then
            fail('textui: isTextUIOpen() is false while "%s" should be visible', text)
        end

        lib.hideTextUI()
        return ok and pause(250)
    end

    for i = 1, #TEXTUI_STYLES do
        local style = TEXTUI_STYLES[i]
        hint(('textUIStyle = %s (%d/%d): [E] must render as a keycap'):format(style, i, #TEXTUI_STYLES))
        pushStyles({ textUIStyle = style })
        if not pause(150) then return end

        if not show('[E] Open garage', { icon = 'warehouse' }, 2000) then return end
        if not show('[G] Hold to **lockpick**  ·  [ESC] Leave', { icon = 'key', iconColor = '#22C55E', position = 'left-center' }, 2000) then return end
    end

    restoreTheme()
    if not pause(150) then return end

    hint('4 positions, spinning icon, icon aligned top, custom style, no icon')

    for i = 1, #TEXTUI_POSITIONS do
        local pos = TEXTUI_POSITIONS[i]
        if not show(('[E] position = %s'):format(pos), { icon = 'location-dot', position = pos }, 1600) then return end
    end

    if not show('Searching...', { icon = 'spinner', iconAnimation = 'spin', position = 'bottom-center' }, 2200) then return end
    if not show('Long text with the icon aligned to the top. Second sentence to force a wrap, with **bold** markdown inside.', { icon = 'circle-info', alignIcon = 'top', position = 'right-center' }, 2600) then return end
    if not show('Custom style table (purple, square)', { icon = 'palette', style = { backgroundColor = '#7C3AED', color = '#FFFFFF', borderRadius = 0 } }, 2400) then return end
    if not show('No icon at all', nil, 1600) then return end

    if lib.isTextUIOpen() then fail('textui: still open after hideTextUI()') end

    log('textui: 3 styles x keycaps, 4 positions, spin, alignIcon, custom style, no icon')
end)

-- ---------------------------------------------------------------------------
-- 3. Progress bar
-- ---------------------------------------------------------------------------
section('progress', 'Progress bar', function()
    local configs = {
        {
            style = 'blades',
            hint = 'canCancel: press X to cancel (returns false), or let it finish (true)',
            data = { duration = 4500, label = 'Repairing engine...', canCancel = true },
        },
        {
            style = 'classic',
            hint = 'anim + prop in hand + move/car/combat disabled',
            data = {
                duration = 4500,
                label = 'Screwing bolts...',
                anim = { dict = 'mini@repair', clip = 'fixing_a_ped' },
                prop = { model = 'prop_tool_screwdvr01', bone = 57005, pos = vec3(0.15, 0.16, 0.02), rot = vec3(-100.0, 45.0, 0.0) },
                disable = { move = true, car = true, combat = true, sprint = true },
            },
        },
        {
            style = 'slim',
            hint = 'no label, cannot cancel, allowed while dead/ragdoll/swimming',
            data = { duration = 3500, useWhileDead = true, allowRagdoll = true, allowSwimming = true, allowCuffed = true, allowFalling = true },
        },
        {
            style = 'pips',
            hint = '6 seconds, canCancel',
            data = { duration = 6000, label = 'Cracking the safe...', canCancel = true },
        },
    }

    for i = 1, #configs do
        local cfg = configs[i]
        hint(('progressStyle = %s (%d/%d): %s'):format(cfg.style, i, #configs, cfg.hint))
        pushStyles({ progressStyle = cfg.style })
        if not pause(150) then return end

        local result = lib.progressBar(cfg.data)
        log('progress bar [%s] -> %s (active after: %s)', cfg.style, tostring(result), tostring(lib.progressActive()))
        if not pause(600) then return end
    end

    restoreTheme()

    hint('Programmatic lib.cancelProgress() after 1.5 s: do nothing (expect false)')
    SetTimeout(1500, function() pcall(lib.cancelProgress) end)

    local result = lib.progressBar({ duration = 5000, label = 'Cancelled by script in 1.5 s...', canCancel = true })
    log('progress bar cancelled by script -> %s', tostring(result))

    if result ~= false then fail('progress: expected false after cancelProgress, got %s', tostring(result)) end

    if not pause(400) then return end
end)

-- ---------------------------------------------------------------------------
-- 4. Progress circle
-- ---------------------------------------------------------------------------
section('circle', 'Progress circle', function()
    local configs = {
        { style = 'ticks', position = 'bottom', label = 'Searching the trunk...' },
        { style = 'solid', position = 'middle', label = 'Hacking terminal...' },
        { style = 'thin', position = 'bottom' },
    }

    for i = 1, #configs do
        local cfg = configs[i]
        hint(('circleStyle = %s (%d/%d) · position = %s%s'):format(cfg.style, i, #configs, cfg.position, cfg.label and '' or ' · no label'))
        pushStyles({ circleStyle = cfg.style })
        if not pause(150) then return end

        local result = lib.progressCircle({ duration = 3500, label = cfg.label, position = cfg.position, canCancel = true })
        log('progress circle [%s/%s] -> %s', cfg.style, cfg.position, tostring(result))
        if not pause(500) then return end
    end

    restoreTheme()
end)

-- ---------------------------------------------------------------------------
-- 5. Alert dialog
-- ---------------------------------------------------------------------------
section('alert', 'Alert dialog', function()
    hint('Basic dialog: confirm with Enter or click (returns "confirm")')
    local r = lib.alertDialog({ header = 'Welcome', content = 'A plain alert with **markdown** and a single confirm button.' })
    log('alert basic -> %s', tostring(r))
    if stopped() then return end

    hint('Centered + cancel + custom labels, size xs (Esc = "cancel")')
    r = lib.alertDialog({
        header = 'Delete vehicle?',
        content = 'This will **permanently** remove the vehicle.',
        centered = true,
        cancel = true,
        size = 'xs',
        labels = { confirm = 'Delete', cancel = 'Keep' },
    })
    log('alert centered/cancel/labels -> %s', tostring(r))
    if stopped() then return end

    hint('Size xl + overflow: long markdown must scroll inside the dialog')
    local long = {}

    for i = 1, 14 do
        long[#long + 1] = ('%d. Rule number %d of the server, written long enough to wrap onto a second line when rendered.'):format(i, i)
    end

    r = lib.alertDialog({
        header = 'Server rules',
        content = '## Read carefully\n\n' .. table.concat(long, '\n') .. '\n\nUse `/report` if you spot abuse.',
        size = 'xl',
        overflow = true,
        cancel = true,
    })
    log('alert xl/overflow -> %s', tostring(r))
    if stopped() then return end

    hint('Timeout: do nothing, it closes itself after 3 s (Await rejects with "timeout")')
    local ok, res = pcall(lib.alertDialog, { header = 'Auto-close', content = 'Do nothing. This dialog times out in **3 seconds**.', centered = true }, 3000)
    log('alert timeout -> ok=%s result=%s', tostring(ok), tostring(res))
    if stopped() then return end

    hint('Programmatic lib.closeAlertDialog() after 2 s: do nothing (resolves nil)')
    SetTimeout(2000, function() pcall(lib.closeAlertDialog) end)
    r = lib.alertDialog({ header = 'Closed by script', content = 'Do nothing. A script closes this one in 2 seconds.' })
    log('alert closeAlertDialog -> %s', tostring(r))
    if stopped() then return end

    hint('Opened through the net event ox_lib:alertDialog (what server scripts use). Confirm to continue')
    TriggerEvent('ox_lib:alertDialog', { header = 'Via event', content = 'Opened through **ox_lib:alertDialog**. Confirm to continue.', centered = true })
    Wait(300)
    if not waitUntil(function() return not IsNuiFocused() end, 120000) then return end

    log('alert: basic, centered/cancel/labels, xl/overflow, timeout, closeAlertDialog, event')
end)

-- ---------------------------------------------------------------------------
-- 6. Input dialog
-- ---------------------------------------------------------------------------
section('input', 'Input dialog', function()
    hint('Every field type in one dialog. Fill a few and confirm (Esc = nil)')
    local r = lib.inputDialog('Every field type', {
        { type = 'input', label = 'Plate', description = 'Required, 2 to 8 characters', placeholder = 'APEX 001', icon = 'hashtag', required = true, minLength = 2, maxLength = 8 },
        { type = 'input', label = 'Password', password = true, icon = 'lock', placeholder = 'hidden text' },
        { type = 'number', label = 'Mileage', description = 'min 0, max 999999, step 500', icon = 'gauge', default = 12500, min = 0, max = 999999, step = 500 },
        { type = 'checkbox', label = 'Insured', checked = true },
        { type = 'select', label = 'Class', description = 'clearable + searchable', icon = 'car', default = 'sports', clearable = true, searchable = true, options = {
            { value = 'sports', label = 'Sports' },
            { value = 'sedan', label = 'Sedan' },
            { value = 'suv', label = 'SUV' },
            { value = 'super', label = 'Super' },
            { value = 'muscle', label = 'Muscle' },
        } },
        { type = 'multi-select', label = 'Extras (max 2)', icon = 'layer-group', maxSelectedValues = 2, options = {
            { value = 'turbo', label = 'Turbo' },
            { value = 'neon', label = 'Neon' },
            { value = 'tint', label = 'Window tint' },
            { value = 'armor', label = 'Armor' },
        } },
        { type = 'slider', label = 'Condition', icon = 'wrench', default = 80, min = 0, max = 100, step = 5 },
        { type = 'color', label = 'Livery accent', default = '#1F5EFF', format = 'hex' },
        { type = 'date', label = 'Registered on', icon = 'calendar', default = true, format = 'DD/MM/YYYY', returnString = true },
        { type = 'date-range', label = 'Insurance period', icon = 'calendar-days', returnString = true },
        { type = 'time', label = 'Pickup time', icon = 'clock', format = '24' },
        { type = 'textarea', label = 'Notes', description = 'Autosize, 2 to 5 rows', placeholder = 'Anything worth noting...', autosize = true, min = 2, max = 5 },
    }, { size = 'md' })
    log('input all types -> %s', encode(r))
    if stopped() then return end

    hint('allowCancel = false, size lg, one disabled field: Esc does nothing, you must confirm')
    r = lib.inputDialog('Cannot be cancelled', {
        { type = 'input', label = 'Locked value', default = 'read only', disabled = true, icon = 'lock' },
        { type = 'input', label = 'Your name', required = true, icon = 'user' },
        { type = 'select', label = 'Pick one', required = true, options = { { value = 'a', label = 'Option A' }, { value = 'b', label = 'Option B' } } },
    }, { allowCancel = false, size = 'lg' })
    log('input allowCancel=false -> %s', encode(r))
    if stopped() then return end

    hint('Legacy string rows (v2 style) + size xs')
    r = lib.inputDialog('Legacy rows', { 'First name', 'Last name' }, { size = 'xs' })
    log('input legacy rows -> %s', encode(r))
    if stopped() then return end

    hint('Programmatic lib.closeInputDialog() after 2 s: do nothing (expect nil)')
    SetTimeout(2000, function() pcall(lib.closeInputDialog) end)
    r = lib.inputDialog('Closed by script', { { type = 'input', label = 'Do nothing' } })
    log('input closeInputDialog -> %s', tostring(r))

    if r ~= nil then fail('input: expected nil after closeInputDialog, got %s', encode(r)) end
end)

-- ---------------------------------------------------------------------------
-- 7. Context menu
-- ---------------------------------------------------------------------------
section('context', 'Context menu', function()
    local picked = {}

    lib.registerContext({
        id = 'apx_test_ctx',
        title = 'Los Santos Customs',
        onExit = function() log('context: onExit fired') end,
        options = {
            { title = 'Repair vehicle', description = 'progress + colorScheme + onSelect(args)', icon = 'wrench', progress = 64, colorScheme = 'apex.5', args = { price = 450 }, onSelect = function(args)
                picked[#picked + 1] = args
                lib.notify({ title = 'Repair', description = ('onSelect args: price = %s'):format(tostring(args and args.price)), type = 'success' })
            end },
            { title = 'Respray', description = 'Opens a SUB-MENU (test the back arrow and onBack)', icon = 'spray-can-sparkles', arrow = true, menu = 'apx_test_ctx_sub' },
            { title = 'Performance', description = 'metadata as label/value, one with progress', icon = 'gauge-high', iconColor = '#F59E0B', metadata = {
                { label = 'Engine', value = 'Level 3' },
                { label = 'Brakes', value = 'Level 2', progress = 40 },
            } },
            { title = 'Metadata as list', description = 'metadata = string[]', icon = 'list', metadata = { 'First line', 'Second line', 'Third line' } },
            { title = 'Metadata as string', icon = 'quote-left', metadata = 'Single string metadata' },
            { title = 'Image + icon URL', description = 'Hover: image in metadata; icon loaded from a URL', icon = ICON_URL, image = ICON_URL },
            { title = 'Fire an event', description = 'event = apx_test:ctxEvent with args', icon = 'bolt', event = 'apx_test:ctxEvent', args = { from = 'context' } },
            { title = 'Locked menu', description = 'canClose = false (must use its Exit option)', icon = 'lock', arrow = true, menu = 'apx_test_ctx_locked' },
            { title = 'Read only', description = 'readOnly = true: no hover, no click', icon = 'eye', readOnly = true },
            { title = 'Disabled', description = 'disabled = true', icon = 'ban', disabled = true },
            { title = 'Close menu', description = 'onSelect without args, closes the menu', icon = 'xmark', onSelect = function() log('context: close option selected') end },
        },
    })

    lib.registerContext({
        id = 'apx_test_ctx_sub',
        title = 'Respray',
        menu = 'apx_test_ctx',
        onBack = function() log('context: onBack fired') end,
        options = {
            { title = 'Matte black', icon = 'circle', iconColor = '#111827', onSelect = function() lib.notify({ title = 'Respray', description = 'Matte black', type = 'success' }) end },
            { title = 'Apex blue', icon = 'circle', iconColor = '#1F5EFF', onSelect = function() lib.notify({ title = 'Respray', description = 'Apex blue', type = 'success' }) end },
            { title = 'Back to main', description = 'option with menu = parent', icon = 'arrow-left', menu = 'apx_test_ctx' },
        },
    })

    lib.registerContext({
        id = 'apx_test_ctx_locked',
        title = 'Locked (Esc does nothing)',
        canClose = false,
        options = {
            { title = 'Esc is disabled here', description = 'canClose = false', icon = 'lock', readOnly = true },
            { title = 'Exit', description = 'The only way out', icon = 'right-from-bracket', onSelect = function() log('context: locked menu exited') end },
        },
    })

    hint('Explore every row (hover metadata, sub-menu, locked menu, event). Esc closes')
    lib.showContext('apx_test_ctx')
    Wait(300)

    if lib.getOpenContextMenu() ~= 'apx_test_ctx' then
        fail('context: getOpenContextMenu() = %s', tostring(lib.getOpenContextMenu()))
    end

    if not waitUntil(function() return not lib.getOpenContextMenu() end, 180000) then return end

    log('context: closed; onSelect args seen = %s', encode(picked))
end)

-- ---------------------------------------------------------------------------
-- 8. List menu (teclado)
-- ---------------------------------------------------------------------------
section('menu', 'List menu (keyboard)', function()
    local optionCount = 7
    local openNext = false

    lib.registerMenu({
        id = 'apx_test_menu',
        title = 'Vehicle options (top-left)',
        position = 'top-left',
        options = {
            { label = 'Engine', icon = 'car', values = { 'On', 'Off' }, defaultIndex = 2, description = 'values as strings, defaultIndex = 2' },
            { label = 'Doors', icon = 'door-open', description = 'values as {label, description}', values = {
                { label = 'All', description = 'Every door' },
                { label = 'Driver', description = 'Front left only' },
                { label = 'Trunk', description = 'Boot only' },
            } },
            { label = 'Neon lights', icon = 'lightbulb', iconColor = '#22C55E', checked = true, description = 'checkbox row (onCheck)' },
            { label = 'Wax level', icon = 'star', progress = 42, colorScheme = 'apex.5', description = 'progress row' },
            { label = 'Add a row (stays open)', icon = 'plus', close = false, args = { action = 'add' }, description = 'close = false + lib.setMenuOptions' },
            { label = 'Open second menu', icon = 'arrow-right', args = { action = 'next' }, description = 'closes this one, opens bottom-right' },
            { label = 'Sell vehicle', icon = 'dollar-sign', args = { action = 'sell' } },
        },
        onSideScroll = function(selected, scrollIndex) log('menu: onSideScroll row %d -> %s', selected, tostring(scrollIndex)) end,
        onSelected = function(selected) log('menu: onSelected row %d', selected) end,
        onCheck = function(selected, checked) log('menu: onCheck row %d = %s', selected, tostring(checked)) end,
        onClose = function(key) log('menu: onClose key = %s', tostring(key)) end,
    }, function(selected, scrollIndex, args)
        log('menu: confirmed row %d scroll = %s args = %s', selected, tostring(scrollIndex), encode(args))

        if args and args.action == 'add' then
            optionCount = optionCount + 1
            lib.setMenuOptions('apx_test_menu', { label = ('Added row #%d'):format(optionCount), icon = 'check', description = 'inserted live with setMenuOptions' }, optionCount)
            -- setMenuOptions só muda a tabela: re-mostrar re-envia o menu com a linha nova
            lib.showMenu('apx_test_menu', optionCount)
        elseif args and args.action == 'next' then
            openNext = true
        end
    end)

    lib.registerMenu({
        id = 'apx_test_menu_2',
        title = 'Second menu (bottom-right)',
        position = 'bottom-right',
        options = {
            { label = 'Only three rows', icon = 'list' },
            { label = 'Different corner', icon = 'compass' },
            { label = 'Esc or Backspace to close', icon = 'keyboard' },
        },
    }, function(selected) log('menu 2: confirmed row %d', selected) end)

    hint('Arrows move / side-scroll, Enter confirms, Esc or Backspace closes')
    lib.showMenu('apx_test_menu')
    Wait(300)

    if lib.getOpenMenu() ~= 'apx_test_menu' then
        fail('menu: getOpenMenu() = %s', tostring(lib.getOpenMenu()))
    end

    if not waitUntil(function() return not lib.getOpenMenu() end, 180000) then return end

    if openNext then
        Wait(300)
        hint('Second menu, bottom-right corner, opened on row 2')
        lib.showMenu('apx_test_menu_2', 2)
        if not waitUntil(function() return not lib.getOpenMenu() end, 180000) then return end
    end

    log('menu: done (rows now %d, second menu %s)', optionCount, openNext and 'opened' or 'skipped')
end)

-- ---------------------------------------------------------------------------
-- 9. Skill check
-- ---------------------------------------------------------------------------
section('skillcheck', 'Skill check', function()
    hint('Press E when the needle is inside the zone')
    local r = lib.skillCheck('easy')
    log('skillcheck easy -> %s', tostring(r))
    if stopped() then return end
    if not pause(700) then return end

    hint('Sequence easy > medium > hard, keys W A S D')
    r = lib.skillCheck({ 'easy', 'medium', 'hard' }, { 'w', 'a', 's', 'd' })
    log('skillcheck sequence -> %s', tostring(r))
    if stopped() then return end
    if not pause(700) then return end

    hint('Custom difficulty {areaSize 40, speedMultiplier 1.6} then medium, keys 1 2 3')
    r = lib.skillCheck({ { areaSize = 40, speedMultiplier = 1.6 }, 'medium' }, { '1', '2', '3' })
    log('skillcheck custom -> %s', tostring(r))
    if stopped() then return end
    if not pause(700) then return end

    hint('Programmatic lib.cancelSkillCheck() after 1.5 s: do nothing (expect false)')
    SetTimeout(1500, function() pcall(lib.cancelSkillCheck) end)
    r = lib.skillCheck('easy')
    log('skillcheck cancelled by script -> %s (active after: %s)', tostring(r), tostring(lib.skillCheckActive()))
end)

-- ---------------------------------------------------------------------------
-- 10. Radial
-- ---------------------------------------------------------------------------
section('radial', 'Radial menu', function()
    local pings = 0

    lib.registerRadial({
        id = 'apx_test_radial_sub',
        items = {
            { label = 'Lock', icon = 'lock', onSelect = function() lib.notify({ title = 'Radial', description = 'Sub-menu: Lock', type = 'success' }) end },
            { label = 'Trunk', icon = 'box-open', onSelect = function() lib.notify({ title = 'Radial', description = 'Sub-menu: Trunk', type = 'inform' }) end },
            { label = 'Engine', icon = 'car', onSelect = function(currentMenu, itemIndex) log('radial: sub item %s in %s', tostring(itemIndex), tostring(currentMenu)) end },
        },
    })

    lib.addRadialItem({
        { id = 'apx_test_r_vehicle', label = 'Vehicle', icon = 'car', menu = 'apx_test_radial_sub' },
        { id = 'apx_test_r_ping', label = 'Ping (stays open)', icon = 'bell', keepOpen = true, onSelect = function()
            pings = pings + 1
            lib.notify({ title = 'Radial', description = ('Ping #%d, the menu stays open (keepOpen)'):format(pings), type = 'inform' })
        end },
        -- onSelect em string = nome de um EXPORT do recurso que registou o item (dentro do
        -- próprio ox_lib o invoking resource é nil, por isso aqui dispara-se o evento por função)
        { id = 'apx_test_r_event', label = 'Event', icon = 'bolt', onSelect = function(currentMenu, itemIndex) TriggerEvent('apx_test:radialEvent', currentMenu, itemIndex) end },
        { id = 'apx_test_r_icon', label = 'Icon URL', icon = ICON_URL, iconWidth = 28, iconHeight = 28, onSelect = function() log('radial: icon URL item selected') end },
        { id = 'apx_test_r_close', label = 'Close', icon = 'xmark', onSelect = function() log('radial: close item selected') end },
    })

    hint('Opening the radial (Z also works). Try the sub-menu, Ping, Event, Icon URL, Close')
    ExecuteCommand('+ox_lib-radial')

    if not waitUntil(function() return IsNuiFocused() end, 8000) then
        fail('radial: menu did not open (another NUI focused, or the radial is disabled)')
    else
        log('radial: open (sub id = %s)', tostring(lib.getCurrentRadialId()))
        if not waitUntil(function() return not IsNuiFocused() end, 180000) then return end
    end

    -- lib.showRadialMenu(id) (upstream main, etiqueta 3.40.0): abre um menu registado
    -- DIRETAMENTE como raiz, sem passar pelo menu global nem pela tecla
    if stopped() then return end
    if type(lib.showRadialMenu) == 'function' then
        hint('lib.showRadialMenu: the sub-menu opens directly as a root menu (no back arrow). Pick or close')
        Wait(400)
        -- showRadialMenu bloqueia a thread de quem chama enquanto o menu estiver aberto
        CreateThread(function() lib.showRadialMenu('apx_test_radial_sub') end)

        if not waitUntil(function() return IsNuiFocused() end, 5000) then
            fail('radial: showRadialMenu did not open the registered menu')
        else
            log('radial: showRadialMenu opened (current id = %s)', tostring(lib.getCurrentRadialId()))
            if not waitUntil(function() return not IsNuiFocused() end, 180000) then return end
        end
    else
        log('radial: lib.showRadialMenu not available in this build (needs the 3.40.x radial.lua)')
    end

    for i = 1, #RADIAL_IDS do lib.removeRadialItem(RADIAL_IDS[i]) end

    log('radial: closed, pings = %d', pings)
end)

-- ---------------------------------------------------------------------------
-- 11. Clipboard
-- ---------------------------------------------------------------------------
section('clipboard', 'Clipboard', function()
    local text = ('ox_lib clipboard test %d'):format(GetGameTimer())

    lib.setClipboard(text)
    hint('Paste with Ctrl+V into the chat (T) to verify: ' .. text)
    lib.notify({ title = 'Clipboard set', description = ('Paste (Ctrl+V) in chat to verify: `%s`'):format(text), type = 'inform', duration = 8000 })
    log('clipboard: set "%s"', text)

    if not pause(6000) then return end
end)

-- ---------------------------------------------------------------------------
-- 12. Interface settings
-- ---------------------------------------------------------------------------
section('settings', 'Interface settings (/oxlibsettings)', function()
    hint('The Interface Studio opens: check the tabs and the live preview, then close it to finish')
    ExecuteCommand('oxlibsettings')

    if not waitUntil(function() return IsNuiFocused() end, 5000) then
        fail('settings: /oxlibsettings did not open')
        return
    end

    if not waitUntil(function() return not IsNuiFocused() end, 300000) then return end

    log('settings: opened and closed')
end)

-- ---------------------------------------------------------------------------
-- Runner
-- ---------------------------------------------------------------------------
local function run(keys)
    state.active = true
    state.stop = false
    state.step = 0
    state.total = #keys
    state.name = ''
    state.hint = ''
    state.results = {}
    state.started = GetGameTimer()
    startHud()

    log('=== ox_lib UI test started (%d sections) ===', #keys)
    lib.notify({ title = 'ox_lib UI test', description = ('%d sections. **/oxlibtest stop** aborts at any time.'):format(#keys), type = 'inform' })
    Wait(1500)

    local crashes = 0

    for i = 1, #keys do
        if state.stop then break end

        local s = sections[keys[i]]
        state.step = i
        state.name = s.name
        state.hint = ''
        print(('^5[oxlibtest]^7 --- %02d/%02d %s ---'):format(i, #keys, s.name))

        local ok, err = pcall(s.run)

        if not ok then
            crashes = crashes + 1
            fail('%s crashed: %s', s.name, tostring(err))
            cleanup()
        end

        Wait(500)
    end

    cleanup()

    local elapsed = (GetGameTimer() - state.started) / 1000
    local fails = 0

    for i = 1, #state.results do
        if state.results[i]:sub(1, 5) == 'FAIL:' then fails = fails + 1 end
    end

    print('^5[oxlibtest]^7 ================ REPORT ================')

    for i = 1, #state.results do
        print(('^5[oxlibtest]^7 %s'):format(state.results[i]))
    end

    print(('^5[oxlibtest]^7 %s after %.0f s · sections %d/%d · failures %d · crashes %d'):format(state.stop and 'ABORTED' or 'COMPLETE', elapsed, state.step, #keys, fails, crashes))

    lib.notify({
        title = state.stop and 'UI test aborted' or 'UI test complete',
        description = ('%d/%d sections · %d failures · %d crashes · %.0f s. Full report in F8.'):format(state.step, #keys, fails, crashes, elapsed),
        type = (fails + crashes) > 0 and 'warning' or 'success',
        duration = 8000,
    })

    state.active = false
end

local function testCommand(_, args)
    local arg = args[1] and args[1]:lower()

    if arg == 'stop' then
        if not state.active then
            print('^5[oxlibtest]^7 nothing is running')
            return
        end

        state.stop = true
        cleanup()
        return
    end

    if arg == 'list' then
        print('^5[oxlibtest]^7 sections: ' .. table.concat(order, ', '))
        return
    end

    if state.active then
        lib.notify({ title = 'ox_lib UI test', description = 'Already running. Use **/oxlibtest stop** first.', type = 'warning' })
        return
    end

    local keys

    if arg then
        if not sections[arg] then
            lib.notify({ title = 'ox_lib UI test', description = ('Unknown section **%s**. See /oxlibtest list.'):format(arg), type = 'error' })
            return
        end

        keys = { arg }
    else
        keys = order
    end

    CreateThread(function() run(keys) end)
end

RegisterCommand('oxlibtest', testCommand, false)
-- Atalho: os compradores escrevem /oxtest e recebiam "comando desconhecido".
RegisterCommand('oxtest', testCommand, false)

local testParams = {
    { name = 'section', help = 'optional: ' .. table.concat(order, ', ') .. ' · list · stop' },
}

TriggerEvent('chat:addSuggestion', '/oxlibtest', 'Exhaustive test of every ox_lib interface (all options and theme styles)', testParams)
TriggerEvent('chat:addSuggestion', '/oxtest', 'Exhaustive test of every ox_lib interface (same as /oxlibtest)', testParams)
