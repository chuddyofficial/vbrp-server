QBCore.Functions.CreateCallback('qb-management:server:getBusinessSettings', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(nil) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb(nil) end

    cb(SanitizeBusinessForNui(GetBusiness(data.orgType, data.orgName)))
end)

QBCore.Functions.CreateCallback('qb-management:server:updateBusinessSettings', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'settings') then return cb({ success = false, message = Lang:t('error.access') }) end

    local taxPercent = tonumber(data.taxPercent) or 0
    local openingHour = tonumber(data.openingHour) or 0
    local closingHour = tonumber(data.closingHour) or 24

    local sharedTable = data.orgType == 'job' and QBCore.Shared.Jobs[data.orgName] or (QBCore.Shared.Gangs and QBCore.Shared.Gangs[data.orgName])
    local sharedLabel = sharedTable and sharedTable.label
    local labelCustomized = (data.label ~= sharedLabel) and 1 or 0

    if type(data.label) ~= 'string' or data.label == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    -- The stored webhook is never sent to the client (see SanitizeBusinessForNui), so a missing field
    -- means "keep what is stored"; an empty string clears it; anything else must be a Discord webhook URL.
    local current = GetBusiness(data.orgType, data.orgName)
    local webhook = current and current.discord_webhook or nil
    if data.discordWebhook ~= nil then
        if data.discordWebhook == '' then
            webhook = nil
        elseif type(data.discordWebhook) == 'string' and #data.discordWebhook <= 255
            and (data.discordWebhook:find('^https://discord%.com/api/webhooks/') or data.discordWebhook:find('^https://discordapp%.com/api/webhooks/')
                or data.discordWebhook:find('^https://canary%.discord%.com/api/webhooks/') or data.discordWebhook:find('^https://ptb%.discord%.com/api/webhooks/')) then
            webhook = data.discordWebhook
        else
            return cb({ success = false, message = Lang:t('error.error') })
        end
    end

    MySQL.update.await(
        'UPDATE mgmt_businesses SET label = ?, label_customized = ?, logo_url = ?, color = ?, description = ?, banner_url = ?, opening_hour = ?, closing_hour = ?, tax_percent = ?, discord_webhook = ? WHERE org_type = ? AND org_name = ?',
        { data.label, labelCustomized, data.logoUrl, data.color, data.description, data.bannerUrl, openingHour, closingHour, taxPercent, webhook, data.orgType, data.orgName })

    Businesses[data.orgType][data.orgName] = MySQL.single.await(
        'SELECT * FROM mgmt_businesses WHERE org_type = ? AND org_name = ?', { data.orgType, data.orgName })

    cb({ success = true, message = Lang:t('success.settingsUpdated') })
end)

QBCore.Functions.CreateCallback('qb-management:server:getRankPermissions', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not isBoss then return cb({}) end

    if data.orgType == 'shared' then
        -- Shared accounts have no QBCore grade ladder: owner is the boss-equivalent (handled
        -- entirely client-side, no editable row) and every other member sits at one virtual
        -- grade whose permissions/pay are still stored the normal mgmt_ranks way.
        local rank = GetRank('shared', data.orgName, 0)
        local ok, perms = pcall(json.decode, rank.permissions or '{}')
        return cb({ {
            grade = 0,
            name = 'Member',
            isboss = false,
            hourlyPay = 0,
            bonusPercent = 0,
            overtimePercent = 0,
            permissions = ok and perms or {},
        } })
    end

    local grades = data.orgType == 'job'
        and QBCore.Shared.Jobs[data.orgName] and QBCore.Shared.Jobs[data.orgName].grades
        or (QBCore.Shared.Gangs and QBCore.Shared.Gangs[data.orgName] and QBCore.Shared.Gangs[data.orgName].grades)
    if not grades then return cb({}) end

    local result = {}
    for gradeLevel, gradeData in pairs(grades) do
        local level = tonumber(gradeLevel)
        local rank = GetRank(data.orgType, data.orgName, level)
        local ok, perms = pcall(json.decode, rank.permissions or '{}')
        result[#result + 1] = {
            grade = level,
            name = gradeData.name,
            isboss = gradeData.isboss or false,
            hourlyPay = rank.hourly_pay,
            bonusPercent = rank.bonus_percent,
            overtimePercent = rank.overtime_percent,
            permissions = ok and perms or {},
        }
    end
    table.sort(result, function(a, b) return a.grade < b.grade end)
    cb(result)
end)

QBCore.Functions.CreateCallback('qb-management:server:setRankPermissions', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    local targetGrade = tonumber(data.grade)
    if not targetGrade then return cb({ success = false, message = Lang:t('error.error') }) end
    local permissions = {}
    for _, perm in ipairs(Config.Permissions) do
        permissions[perm] = data.permissions and data.permissions[perm] == true or false
    end
    local encoded = json.encode(permissions)

    MySQL.insert.await(
        'INSERT INTO mgmt_ranks (org_type, org_name, grade, permissions) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE permissions = ?',
        { data.orgType, data.orgName, targetGrade, encoded, encoded })

    if not Ranks[data.orgType] then Ranks[data.orgType] = {} end
    if not Ranks[data.orgType][data.orgName] then Ranks[data.orgType][data.orgName] = {} end
    if not Ranks[data.orgType][data.orgName][targetGrade] then
        Ranks[data.orgType][data.orgName][targetGrade] = MySQL.single.await(
            'SELECT * FROM mgmt_ranks WHERE org_type = ? AND org_name = ? AND grade = ?', { data.orgType, data.orgName, targetGrade })
    else
        Ranks[data.orgType][data.orgName][targetGrade].permissions = encoded
    end

    cb({ success = true, message = Lang:t('success.permissionsUpdated') })
end)
