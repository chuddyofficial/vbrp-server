QBCore.Functions.CreateCallback('qb-management:server:getAnnouncements', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(created_at) * 1000 as created_ms FROM mgmt_announcements WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 30',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:postAnnouncement', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'announcements') then return cb({ success = false, message = Lang:t('error.access') }) end
    if not data.message or data.message == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.insert.await('INSERT INTO mgmt_announcements (org_type, org_name, author, message) VALUES (?, ?, ?, ?)',
        { data.orgType, data.orgName, Player.PlayerData.citizenid, data.message })

    local employees = GetEmployees(data.orgType, data.orgName)
    local business = GetBusiness(data.orgType, data.orgName)
    for _, employee in ipairs(employees) do
        local Target = QBCore.Functions.GetPlayerByCitizenId(employee.citizenid)
        if Target then
            TriggerClientEvent('qb-management:client:announcement', Target.PlayerData.source, {
                label = business and business.label or data.orgName,
                message = data.message,
            })
        end
    end

    SendDiscordLog(data.orgType, data.orgName, 'Announcement', data.message, 10181046)
    cb({ success = true, message = Lang:t('success.announcementPosted') })
end)
