-- Citation/ticket writing: pick a real penal code (ps-mdt's mdt_penal_codes),
-- bill the fine automatically, and log it as a proper MDT record (mdt_reports
-- + mdt_reports_charges) so it shows up in the citizen's real record instead
-- of just being a chat-command money transfer with no paper trail.

QBCore.Functions.CreateCallback('qb-policejob:server:getPenalCodes', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player or Player.PlayerData.job.type ~= 'leo' then return cb({}) end
    local rows = MySQL.query.await('SELECT code, label, charge_class, fine, description FROM mdt_penal_codes ORDER BY label ASC', {})
    cb(rows or {})
end)

QBCore.Functions.CreateCallback('qb-policejob:server:issueCitation', function(source, cb, data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.type ~= 'leo' or not Player.PlayerData.job.onduty then
        return cb({ success = false, message = Lang:t('error.on_duty_police_only') })
    end

    if type(data) ~= 'table' then return cb({ success = false, message = Lang:t('error.not_online') }) end
    local Target = QBCore.Functions.GetPlayer(tonumber(data.targetServerId))
    if not Target then return cb({ success = false, message = Lang:t('error.not_online') }) end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(Target.PlayerData.source))) > 15.0 then
        return cb({ success = false, message = Lang:t('error.not_online') })
    end
    if Target.PlayerData.citizenid == Player.PlayerData.citizenid then
        return cb({ success = false, message = Lang:t('error.fine_yourself') })
    end

    local code = MySQL.single.await('SELECT code, label, fine FROM mdt_penal_codes WHERE code = ?', { data.code })
    if not code then return cb({ success = false, message = Lang:t('error.invalid_citation_code') }) end

    -- fine amount comes from the penal code table, never from the client (client always sends code.fine anyway)
    local fineAmount = tonumber(code.fine)
    if not fineAmount or fineAmount <= 0 then return cb({ success = false, message = Lang:t('error.amount_higher') }) end

    -- Bill the fine the same way /fine does: bank, then cash, then a payable invoice.
    local billed = false
    if Target.Functions.RemoveMoney('bank', fineAmount, 'citation-' .. code.code) then
        billed = true
    elseif Target.Functions.RemoveMoney('cash', fineAmount, 'citation-' .. code.code) then
        billed = true
    end

    if billed then
        exports['qb-management']:ApplyLedgerTransaction('job', Player.PlayerData.job.name, 'checking', fineAmount, 'deposit', 'Citation: ' .. code.label, Player.PlayerData.citizenid)
    else
        if GetResourceState('qb-phone') == 'started' then
            exports['qb-phone']:CreateBill(Target.PlayerData.citizenid, { senderName = Player.PlayerData.job.label or Player.PlayerData.charinfo.firstname, amount = fineAmount, reason = 'Citation: ' .. code.label, society = Player.PlayerData.job.name })
        else
            MySQL.insert(
                'INSERT INTO phone_invoices (citizenid, amount, society, sender, sendercitizenid) VALUES (?, ?, ?, ?, ?)',
                { Target.PlayerData.citizenid, fineAmount, Player.PlayerData.job.name, Player.PlayerData.charinfo.firstname, Player.PlayerData.citizenid })
        end
    end

    -- Log a real MDT record so this shows up in the citizen's history.
    -- mdt_reports.title is varchar(50); some penal code labels run past that
    -- once prefixed, so truncate to fit rather than risk a failed insert.
    local officerName = Player.PlayerData.charinfo.firstname .. ' ' .. Player.PlayerData.charinfo.lastname
    local targetName = Target.PlayerData.charinfo.firstname .. ' ' .. Target.PlayerData.charinfo.lastname
    local title = ('Citation - %s'):format(code.label)
    if #title > 50 then title = title:sub(1, 47) .. '...' end
    local plainText = ('Citation issued to %s for %s (%s). Fine: $%d.'):format(targetName, code.label, code.code, fineAmount)

    local reportId = MySQL.insert.await(
        'INSERT INTO mdt_reports (title, type, contentplaintext, author, authorplaintext) VALUES (?, ?, ?, ?, ?)',
        { title, 'Traffic Report', plainText, Player.PlayerData.citizenid, officerName })

    if reportId then
        MySQL.insert(
            'INSERT INTO mdt_reports_charges (reportid, citizenid, charge, count, fine) VALUES (?, ?, ?, ?, ?)',
            { reportId, Target.PlayerData.citizenid, code.label, 1, fineAmount })
    end

    TriggerClientEvent('QBCore:Notify', Target.PlayerData.source, Lang:t('info.citation_received', { value = code.label, value2 = fineAmount }), 'error', 8000)
    cb({ success = true, message = Lang:t('info.citation_issued', { value = targetName }) })
end)
