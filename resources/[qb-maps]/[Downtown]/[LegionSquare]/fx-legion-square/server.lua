Config = {}

Config.VersionChecker = true

Citizen.CreateThread(function()
    if not Config or not Config.VersionChecker then return end

    local resource_name = 'fx-legion-square'
    local current_version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0)

    PerformHttpRequest('https://raw.githubusercontent.com/MianRizz4real/fx-versionchecker/main/version.json', function(error, result, headers)
        if not result then
            print('^1Version check disabled because GitHub is down.^0')
            return
        end

        local decoded = json.decode(result)
        if decoded and tonumber(decoded[resource_name]) then
            local latest_version = tonumber(decoded[resource_name])
            local current_num = tonumber(current_version)
            if latest_version > current_num then
                print('\n^1======================================================================^0')
                print(('^1%s is outdated! Latest version: %s | Your version: %s^0'):format(resource_name, latest_version, current_version))
                print('^1======================================================================^0\n')
            elseif latest_version == current_num then
                print(('^2%s is up to date! ^4Thanks for using ForgeX Scripts ❤️^0'):format(resource_name))
            elseif latest_version < current_num then
                print(('^3%s is running a higher version than the official version!^0'):format(resource_name))
            end
        else
            print(('^1%s is not listed in the version database.^0'):format(resource_name))
        end
    end, 'GET')
end)