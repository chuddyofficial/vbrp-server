-- Use-of-force auto-logging: when an on-duty officer draws a weapon (not
-- fists/melee) or tases/cuffs someone, flag the moment server-side so a
-- draft "Use of Force" MDT record exists automatically, rather than relying
-- on the officer to remember to write one after the fact. This does not
-- control ps-mdt's actual bodycam camera state (that's private to that
-- resource) - it's a paper-trail safety net, separate from live recording.

local lastLoggedWeapon = nil
local lastLogAt = 0
local LOG_COOLDOWN_MS = 30000

CreateThread(function()
    while true do
        Wait(500)
        if PlayerJob.type == 'leo' and PlayerJob.onduty then
            local ped = PlayerPedId()
            local weapon = GetSelectedPedWeapon(ped)
            local isUnarmed = weapon == `WEAPON_UNARMED`
            local now = GetGameTimer()

            if not isUnarmed and weapon ~= lastLoggedWeapon and (now - lastLogAt) > LOG_COOLDOWN_MS then
                lastLoggedWeapon = weapon
                lastLogAt = now
                TriggerServerEvent('qb-policejob:server:logWeaponDraw', weapon)
            elseif isUnarmed then
                lastLoggedWeapon = nil
            end
        else
            Wait(2000)
        end
    end
end)
