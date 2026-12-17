-- fade out before the character is logged out
RegisterNetEvent('vbrp-fulldeath:client:prepare', function(ms)
    DoScreenFadeOut(tonumber(ms) or 1200)
end)

-- the logged-out ped may still be dead: bring it back before the character menu takes over
RegisterNetEvent('vbrp-fulldeath:client:wake', function()
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedDeadOrDying(ped, true) then
        local c = GetEntityCoords(ped)
        NetworkResurrectLocalPlayer(c.x, c.y, c.z, GetEntityHeading(ped), true, false)
        ped = PlayerPedId()
    end
    ClearPedTasksImmediately(ped)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
    SetNuiFocus(false, false)
end)
