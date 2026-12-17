QBCore.Functions.CreateCallback('qb-management:server:getBusinessInvoices', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'invoices') then return cb({}) end

    local rows = MySQL.query.await(
        'SELECT *, UNIX_TIMESTAMP(due_at) * 1000 as due_ms FROM mgmt_invoices WHERE org_type = ? AND org_name = ? ORDER BY created_at DESC LIMIT 100',
        { data.orgType, data.orgName })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:sendBusinessInvoice', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'invoices') then return cb({ success = false, message = Lang:t('error.access') }) end

    local citizenid = data.citizenid
    local amount = tonumber(data.amount)
    local reason = data.reason
    if not citizenid or not amount or amount <= 0 or not reason then return cb({ success = false, message = Lang:t('error.amount') }) end

    local targetExists = MySQL.scalar.await('SELECT citizenid FROM players WHERE citizenid = ?', { citizenid })
    if not targetExists then return cb({ success = false, message = Lang:t('error.noUser') }) end

    local dueDays = tonumber(data.dueDays) or Config.Invoices.defaultDueDays
    local dueAt = os.time() + (dueDays * 86400)

    MySQL.insert.await(
        'INSERT INTO mgmt_invoices (org_type, org_name, citizenid, reason, amount, due_at) VALUES (?, ?, ?, ?, ?, FROM_UNIXTIME(?))',
        { data.orgType, data.orgName, citizenid, reason, amount, dueAt })

    local Target = QBCore.Functions.GetPlayerByCitizenId(citizenid)
    if Target then
        local business = GetBusiness(data.orgType, data.orgName)
        TriggerClientEvent('QBCore:Notify', Target.PlayerData.source,
            Lang:t('success.invoiceReceived', { label = business and business.label or data.orgName, amount = amount }), 'primary')
    end

    LogActivity(data.orgType, data.orgName, string.format('Invoice sent to %s for $%s', citizenid, amount))
    cb({ success = true, message = Lang:t('success.invoiceSent') })
end)

QBCore.Functions.CreateCallback('qb-management:server:cancelBusinessInvoice', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end
    local grade, isBoss = GetPlayerOrgContext(Player, data.orgType, data.orgName)
    if not grade or not HasPermission(data.orgType, data.orgName, grade, isBoss, 'invoices') then return cb({ success = false, message = Lang:t('error.access') }) end

    MySQL.update.await("UPDATE mgmt_invoices SET status = 'expired' WHERE id = ? AND org_type = ? AND org_name = ? AND status = 'pending'",
        { tonumber(data.invoiceId), data.orgType, data.orgName })
    cb({ success = true, message = Lang:t('success.invoiceCancelled') })
end)

-- Player-facing: pay/decline invoices addressed to them, regardless of org membership.

QBCore.Functions.CreateCallback('qb-management:server:getMyInvoices', function(source, cb)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({}) end
    local rows = MySQL.query.await(
        "SELECT mi.*, mb.label FROM mgmt_invoices mi LEFT JOIN mgmt_businesses mb ON mb.org_type = mi.org_type AND mb.org_name = mi.org_name WHERE mi.citizenid = ? AND mi.status = 'pending' ORDER BY mi.created_at DESC",
        { Player.PlayerData.citizenid })
    cb(rows)
end)

QBCore.Functions.CreateCallback('qb-management:server:payMyInvoice', function(source, cb, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return cb({ success = false }) end

    local invoice = MySQL.single.await("SELECT * FROM mgmt_invoices WHERE id = ? AND citizenid = ? AND status = 'pending'",
        { tonumber(data.invoiceId), Player.PlayerData.citizenid })
    if not invoice then return cb({ success = false, message = Lang:t('error.invoiceMissing') }) end
    if Player.PlayerData.money.bank < invoice.amount then return cb({ success = false, message = Lang:t('error.money') }) end

    Player.RemoveMoney('bank', invoice.amount, 'Invoice: ' .. invoice.reason)
    local ok = ApplyLedgerTransaction(invoice.org_type, invoice.org_name, 'checking', invoice.amount, 'invoice', invoice.reason, Player.PlayerData.citizenid)
    if not ok then
        Player.AddMoney('bank', invoice.amount, 'Refund: invoice payment failed')
        return cb({ success = false, message = Lang:t('error.error') })
    end

    MySQL.update.await("UPDATE mgmt_invoices SET status = 'paid', resolved_at = NOW() WHERE id = ?", { invoice.id })
    LogActivity(invoice.org_type, invoice.org_name, string.format('Invoice paid by %s: $%s', Player.PlayerData.citizenid, invoice.amount))
    cb({ success = true, message = Lang:t('success.invoicePaid') })
end)

QBCore.Functions.CreateCallback('qb-management:server:declineMyInvoice', function(source, cb, data)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb({ success = false }) end

    local result = MySQL.update.await("UPDATE mgmt_invoices SET status = 'declined', resolved_at = NOW() WHERE id = ? AND citizenid = ? AND status = 'pending'",
        { tonumber(data.invoiceId), Player.PlayerData.citizenid })
    if not result or result == 0 then return cb({ success = false, message = Lang:t('error.invoiceMissing') }) end
    cb({ success = true, message = Lang:t('success.invoiceDeclined') })
end)

-- Sweep overdue invoices.
CreateThread(function()
    while true do
        Wait(15 * 60 * 1000)
        MySQL.update("UPDATE mgmt_invoices SET status = 'expired' WHERE status = 'pending' AND due_at < NOW()")
    end
end)
