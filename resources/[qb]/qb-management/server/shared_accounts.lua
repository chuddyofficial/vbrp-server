-- Player-created pooled accounts (org_type='shared'): friends splitting money, not tied to any
-- QBCore job/gang. Reuses the exact same ledger/permission/finance/invoice machinery as jobs and
-- gangs -- the only genuinely new surface here is account lifecycle (create/rename/delete/members),
-- since job/gang membership comes from QBCore itself but shared accounts need their own roster.

local function slugify(citizenid, name)
    local cleaned = (name or ''):lower():gsub('[^%w]+', '_'):gsub('^_+', ''):gsub('_+$', '')
    if cleaned == '' then cleaned = 'account' end
    return 'shared_' .. citizenid .. '_' .. cleaned
end

QBCore.Functions.CreateCallback('qb-management:server:getMySharedAccounts', function(source, cb)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local citizenid = Player.PlayerData.citizenid

    local orgNames = {}
    for orgName, members in pairs(SharedMembers) do
        if members[citizenid] then orgNames[#orgNames + 1] = orgName end
    end

    local result = {}
    for _, orgName in ipairs(orgNames) do
        local business = GetBusiness('shared', orgName)
        if business then
            result[#result + 1] = {
                orgName = orgName,
                label = business.label,
                role = SharedMembers[orgName][citizenid].role,
                balance = GetLedgerBalance('shared', orgName, 'checking'),
            }
        end
    end

    cb(result)
end)

QBCore.Functions.CreateCallback('qb-management:server:createSharedAccount', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local citizenid = Player.PlayerData.citizenid

    local label = data.label
    if not label or label == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    local initialAmount = tonumber(data.amount) or 0
    if initialAmount < 0 then return cb({ success = false, message = Lang:t('error.amount') }) end
    if initialAmount > 0 and Player.PlayerData.money.cash < initialAmount then
        return cb({ success = false, message = Lang:t('error.money') })
    end

    local orgName = slugify(citizenid, label)
    if GetBusiness('shared', orgName) then
        return cb({ success = false, message = Lang:t('error.error') })
    end

    if initialAmount > 0 then Player.RemoveMoney('cash', initialAmount, 'Opened shared account: ' .. label) end

    EnsureBusinessRow('shared', orgName, label)
    if not SharedMembers[orgName] then SharedMembers[orgName] = {} end
    SharedMembers[orgName][citizenid] = { role = 'owner', spending_limit = 0, spent_today = 0, spent_reset_at = os.time() }
    MySQL.insert.await('INSERT INTO mgmt_account_members (org_name, citizenid, role, spending_limit) VALUES (?, ?, ?, ?)',
        { orgName, citizenid, 'owner', 0 })

    if initialAmount > 0 then
        ApplyLedgerTransaction('shared', orgName, 'checking', initialAmount, 'deposit', 'Initial deposit', citizenid)
    end

    LogActivity('shared', orgName, string.format('Account created by %s', citizenid))
    cb({ success = true, message = Lang:t('success.sharedAccountCreated'), orgName = orgName })
end)

QBCore.Functions.CreateCallback('qb-management:server:renameSharedAccount', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, 'shared', data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end
    if not data.label or data.label == '' then return cb({ success = false, message = Lang:t('error.error') }) end

    MySQL.update.await('UPDATE mgmt_businesses SET label = ?, label_customized = 1 WHERE org_type = ? AND org_name = ?',
        { data.label, 'shared', data.orgName })
    if Businesses['shared'] and Businesses['shared'][data.orgName] then
        Businesses['shared'][data.orgName].label = data.label
        Businesses['shared'][data.orgName].label_customized = 1
    end

    cb({ success = true, message = Lang:t('success.settingsUpdated') })
end)

QBCore.Functions.CreateCallback('qb-management:server:deleteSharedAccount', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, 'shared', data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    local balance = GetLedgerBalance('shared', data.orgName, 'checking')
    if balance > 0 then
        Player.AddMoney('bank', balance, 'Closed shared account: ' .. data.orgName)
        ApplyLedgerTransaction('shared', data.orgName, 'checking', -balance, 'withdraw', 'Account closed, balance refunded', Player.PlayerData.citizenid)
    end

    MySQL.rawExecute('DELETE FROM mgmt_account_members WHERE org_name = ?', { data.orgName })
    MySQL.rawExecute('DELETE FROM mgmt_businesses WHERE org_type = ? AND org_name = ?', { 'shared', data.orgName })
    MySQL.rawExecute('DELETE FROM mgmt_ledgers WHERE org_type = ? AND org_name = ?', { 'shared', data.orgName })

    SharedMembers[data.orgName] = nil
    if Businesses['shared'] then Businesses['shared'][data.orgName] = nil end

    cb({ success = true, message = Lang:t('success.sharedAccountDeleted'), refunded = balance })
end)

QBCore.Functions.CreateCallback('qb-management:server:inviteToSharedAccount', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, 'shared', data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    local targetCitizenId = data.citizenid
    if not targetCitizenId or targetCitizenId == '' then return cb({ success = false, message = Lang:t('error.noUser') }) end

    local targetExists = MySQL.scalar.await('SELECT citizenid FROM players WHERE citizenid = ?', { targetCitizenId })
    if not targetExists then return cb({ success = false, message = Lang:t('error.noUser') }) end

    if not SharedMembers[data.orgName] then SharedMembers[data.orgName] = {} end
    if SharedMembers[data.orgName][targetCitizenId] then return cb({ success = false, message = Lang:t('error.user') }) end

    SharedMembers[data.orgName][targetCitizenId] = { role = 'member', spending_limit = 0, spent_today = 0, spent_reset_at = os.time() }
    MySQL.insert.await('INSERT INTO mgmt_account_members (org_name, citizenid, role, spending_limit) VALUES (?, ?, ?, ?)',
        { data.orgName, targetCitizenId, 'member', 0 })

    local Target = QBCore.Functions.GetPlayerByCitizenId(targetCitizenId)
    if Target then
        local business = GetBusiness('shared', data.orgName)
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source,
            Lang:t('success.addedToSharedAccount', { label = business and business.label or data.orgName }), 'success')
    end

    cb({ success = true, message = Lang:t('success.userAdd') })
end)

QBCore.Functions.CreateCallback('qb-management:server:removeFromSharedAccount', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, 'shared', data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    if not SharedMembers[data.orgName] or not SharedMembers[data.orgName][data.citizenid] then
        return cb({ success = false, message = Lang:t('error.noUser') })
    end
    if SharedMembers[data.orgName][data.citizenid].role == 'owner' then
        return cb({ success = false, message = Lang:t('error.access') })
    end

    SharedMembers[data.orgName][data.citizenid] = nil
    MySQL.rawExecute('DELETE FROM mgmt_account_members WHERE org_name = ? AND citizenid = ?', { data.orgName, data.citizenid })

    cb({ success = true, message = Lang:t('success.userRemove') })
end)

QBCore.Functions.CreateCallback('qb-management:server:setSharedMemberLimit', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, 'shared', data.orgName)
    if not grade or not isBoss then return cb({ success = false, message = Lang:t('error.access') }) end

    local member = SharedMembers[data.orgName] and SharedMembers[data.orgName][data.citizenid]
    if not member or member.role == 'owner' then return cb({ success = false, message = Lang:t('error.noUser') }) end

    local spendingLimit = tonumber(data.spendingLimit) or 0
    member.spending_limit = spendingLimit
    MySQL.update('UPDATE mgmt_account_members SET spending_limit = ? WHERE org_name = ? AND citizenid = ?',
        { spendingLimit, data.orgName, data.citizenid })

    cb({ success = true, message = Lang:t('success.roleUpdated') })
end)
