-- VBRP ui style for ox_lib.
-- ox_lib 3.x has no lib.setNotificationStyle; its only supported global theming is the replicated convars
-- ox:primaryColor (Mantine colour name) and ox:primaryShade, which colour context menus, inputs, alerts,
-- progress bars and notification accents. ox_lib's NUI reads them when it asks for its config.
-- Start order: this resource must start AFTER ox_lib; players joining later get the replicated values.
-- If you prefer, put these two lines in server.cfg instead (before ensure ox_lib):
--   setr ox:primaryColor pink
--   setr ox:primaryShade 5
local COLOR = 'pink'
local SHADE = 5

CreateThread(function()
    SetConvarReplicated('ox:primaryColor', COLOR)
    SetConvarReplicated('ox:primaryShade', tostring(SHADE))
    print(('[vbrp-uistyle] ox_lib theme set to %s (shade %d)'):format(COLOR, SHADE))
end)