local dealerCoords = vector3(145.1106, -1532.807, 36.68647)
local iplLoaded = false

local function loadDealerIpl()
	if iplLoaded then return end

	RequestIpl("igro45_cardealer_milo_")

	local timeout = GetGameTimer() + 10000
	while not IsIplActive("igro45_cardealer_milo_") and GetGameTimer() < timeout do
		Citizen.Wait(0)
	end

	local interiorID = GetInteriorAtCoords(dealerCoords.x, dealerCoords.y, dealerCoords.z)

	if IsValidInterior(interiorID) then
		EnableInteriorProp(interiorID, "igro45_cardealer_porps_room02")
		EnableInteriorProp(interiorID, "igro45_cardealer_porps_room01")
		RefreshInterior(interiorID)
		iplLoaded = true
	end
end

Citizen.CreateThread(function()
	while true do
		local sleep = 2000
		local ped = PlayerPedId()
		if DoesEntityExist(ped) then
			local coords = GetEntityCoords(ped)
			local dist = #(coords - dealerCoords)
			if dist < 200.0 then
				sleep = 500
				if dist < 100.0 and not iplLoaded then
					loadDealerIpl()
				end
			end
		end
		Citizen.Wait(sleep)
	end
end)
