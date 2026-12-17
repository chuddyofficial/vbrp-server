-- VBRP bridge: lets other resources (police, ambulance, weapons, blackmarket, speedcams, news) reach this phone.
-- Same call shapes the old apex_phone exports used, so those scripts only needed the resource name swapped.

local function cleanText(s, max)
    s = tostring(s or '')
    s = s:gsub('<br ?/?>', '\n'):gsub('<[^>]+>', '')
    return s:sub(1, max)
end

-- exports['qb-phone']:SendMail(citizenid, { sender = '', subject = '', body = '' })
exports('SendMail', function(citizenid, mail)
    if type(citizenid) ~= 'string' or type(mail) ~= 'table' then return false end
    MySQL.insert('INSERT INTO zp_emails (institution, citizenid, subject, content) VALUES (?, ?, ?, ?)', {
        cleanText(mail.sender or 'System', 60), citizenid, cleanText(mail.subject or '', 100), cleanText(mail.body or mail.message or '', 1000)
    })
    return true
end)

-- exports['qb-phone']:SendNotification(source, { app = '', title = '', msg = '' })
exports('SendNotification', function(src, data)
    src = tonumber(src)
    if not src or type(data) ~= 'table' then return false end
    local from = cleanText(data.title or data.app or 'Phone', 60)
    TriggerClientEvent('z-phone:client:sendNotifInternal', src, {
        type = 'Notification',
        from = from,
        message = cleanText(data.msg or data.message or '', 200),
    })
    return true
end)

-- exports['qb-phone']:CreateBill(citizenid, { senderName = '', amount = 0, reason = '', society = 'police' })
exports('CreateBill', function(citizenid, bill)
    if type(citizenid) ~= 'string' or type(bill) ~= 'table' then return false end
    local amount = math.floor(tonumber(bill.amount) or 0)
    if amount <= 0 then return false end
    local sender = cleanText(bill.senderName or 'Billing', 60)
    local society = tostring(bill.society or 'police')
    local ok = pcall(function()
        MySQL.insert.await('INSERT INTO phone_invoices (citizenid, amount, society, sender, sendercitizenid, reason) VALUES (?, ?, ?, ?, ?, ?)',
            { citizenid, amount, society, sender, 'SYSTEM', cleanText(bill.reason or '', 120) })
    end)
    if not ok then -- table without a reason column
        ok = pcall(function()
            MySQL.insert.await('INSERT INTO phone_invoices (citizenid, amount, society, sender, sendercitizenid) VALUES (?, ?, ?, ?, ?)',
                { citizenid, amount, society, sender, 'SYSTEM' })
        end)
    end
    return ok
end)
