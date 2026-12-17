--[[
    /oxlibdemo — percorre as UIs do ox_lib com dados de exemplo.
    Para validar o tema e para gravar showcases. Sem estado: cada passo é
    independente e a sequência aguenta cancelamentos.
]]

local function demoNotifies()
    lib.notify({ title = 'Payment received', description = 'You received **$2,500** from Los Santos Customs.', type = 'success' })
    Wait(600)
    lib.notify({ title = 'New message', description = 'Dispatch: unit requested at Legion Square.', type = 'inform' })
    Wait(600)
    lib.notify({ title = 'Low fuel', description = 'Your vehicle is running on fumes.', type = 'warning' })
    Wait(600)
    lib.notify({ title = 'Action failed', description = 'You do not have the required item.', type = 'error' })
end

RegisterCommand('oxlibdemo', function()
    -- 1. Notificações (as 4 semânticas)
    demoNotifies()
    Wait(2000)

    -- 2. TextUI
    lib.showTextUI('[E] Open garage', { icon = 'warehouse' })
    Wait(2500)
    lib.hideTextUI()

    -- 3. Progress bar
    lib.progressBar({ duration = 3000, label = 'Repairing engine...', useWhileDead = false, canCancel = true })

    -- 4. Progress circle
    lib.progressCircle({ duration = 3000, label = 'Searching the trunk...', position = 'middle' })

    -- 5. Alert dialog
    lib.alertDialog({
        header = 'Delete vehicle?',
        content = 'This will **permanently** remove the vehicle from your garage.',
        centered = true,
        cancel = true,
    })

    -- 6. Input dialog (vários fields)
    lib.inputDialog('Register vehicle', {
        { type = 'input', label = 'Plate', description = 'Up to 8 characters', placeholder = 'APEX 001', icon = 'hashtag', required = true, max = 8 },
        { type = 'number', label = 'Mileage', icon = 'gauge', default = 12500 },
        { type = 'select', label = 'Class', icon = 'car', options = {
            { value = 'sports', label = 'Sports' },
            { value = 'sedan', label = 'Sedan' },
            { value = 'suv', label = 'SUV' },
        }, default = 'sports' },
        { type = 'slider', label = 'Condition', icon = 'wrench', default = 80, min = 0, max = 100 },
        { type = 'checkbox', label = 'Insured', checked = true },
        { type = 'color', label = 'Livery accent', default = '#1F5EFF' },
    })

    -- 7. Context menu
    lib.registerContext({
        id = 'apx_demo_garage',
        title = 'Los Santos Customs',
        options = {
            { title = 'Repair vehicle', description = 'Full body and engine repair', icon = 'wrench', progress = 64, colorScheme = 'apex.5' },
            { title = 'Respray', description = 'Pick a new colour', icon = 'spray-can-sparkles', arrow = true },
            { title = 'Performance', description = 'Engine, brakes, transmission', icon = 'gauge-high', metadata = { { label = 'Engine', value = 'Level 3' }, { label = 'Brakes', value = 'Level 2' } } },
            { title = 'Sell vehicle', description = 'Requires the title deed', icon = 'file-signature', disabled = true },
        },
    })
    lib.showContext('apx_demo_garage')

    -- espera que o context feche antes de seguir
    while lib.getOpenContextMenu() do Wait(200) end
    Wait(400)

    -- 8. List menu (menu de teclado)
    lib.registerMenu({
        id = 'apx_demo_list',
        title = 'Vehicle options',
        position = 'top-left',
        options = {
            { label = 'Engine', icon = 'car', values = { 'On', 'Off' } },
            { label = 'Doors', icon = 'door-open', values = { 'All', 'Driver', 'Trunk' } },
            { label = 'Neon lights', icon = 'lightbulb', checked = true },
            { label = 'Wax level', icon = 'star', progress = 42, colorScheme = 'apex.5' },
            { label = 'Sell vehicle', icon = 'dollar-sign' },
        },
    }, function() end)
    lib.showMenu('apx_demo_list')

    while lib.getOpenMenu() do Wait(200) end
    Wait(400)

    -- 9. Skillcheck
    lib.skillCheck({ 'easy', 'medium' }, { 'w', 'a', 's', 'd' })
    Wait(600)

    -- 10. Radial
    lib.registerRadial({
        id = 'apx_demo_radial',
        items = {
            { label = 'Repair', icon = 'wrench' },
            { label = 'Respray', icon = 'spray-can-sparkles' },
            { label = 'Tune', icon = 'gauge-high' },
            { label = 'Sell', icon = 'dollar-sign' },
        },
    })
    lib.addRadialItem({ id = 'apx_demo_open', label = 'Garage', icon = 'warehouse', menu = 'apx_demo_radial' })
    ExecuteCommand('+ox_lib-radial')

    local timeout = GetGameTimer() + 8000
    while not IsNuiFocused() and GetGameTimer() < timeout do Wait(100) end
    while IsNuiFocused() and GetGameTimer() < timeout + 20000 do Wait(200) end
    lib.removeRadialItem('apx_demo_open')

    lib.notify({ title = 'Demo complete', description = 'Open /oxlibsettings to make it yours.', type = 'success' })
end, false)

TriggerEvent('chat:addSuggestion', '/oxlibdemo', 'Cycle through every ox_lib interface with sample data')
