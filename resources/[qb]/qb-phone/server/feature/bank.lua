lib.callback.register('z-phone:server:GetBank', function(source)
    local Player = xCore.GetPlayerBySource(source)
    if Player ~= nil then
        local citizenid = Player.citizenid

        local histories = xCore.bankHistories(citizenid)
        local bills = xCore.bankInvoices(citizenid)

        return {
            histories = histories,
            bills = bills,
            balance = Player.money.bank
        }
    end
    return {}
end)

lib.callback.register('z-phone:server:PayInvoice', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then 
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Failed to pay bill"
        })
        return false
    end

    if type(body) ~= 'table' or tonumber(body.id) == nil then return false end

    local citizenid = Player.citizenid
    local invoice = xCore.bankInvoiceByCitizenID(tonumber(body.id), citizenid)

    if not invoice then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Failed to pay bill"
        })
        return false
    end

    -- Everything below uses the amount stored on the invoice. The amount the phone sends is never trusted.
    local amount = tonumber(invoice.amount) or 0
    if amount <= 0 then return false end
    local reason = (invoice.reason and invoice.reason ~= '') and invoice.reason or 'Invoice payment'

    if Player.money.bank < amount then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Balance is not enough"
        })
        return false
    end

    -- 1) take the money (refused when the balance is too low), 2) claim the invoice so it can only be settled once,
    -- 3) only then credit the society. If the claim is lost to a second request the money is given back.
    if not Player.removeAccountMoney('bank', amount, reason) then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Failed to pay bill"
        })
        return false
    end

    local claimed
    if xCore.claimBankInvoice then
        claimed = xCore.claimBankInvoice(invoice.id, citizenid)
    else
        xCore.deleteBankInvoiceByID(invoice.id)
        claimed = true
    end
    if not claimed then
        Player.addAccountMoney('bank', amount, 'Invoice refund')
        return false
    end

    xCore.AddMoneyBankSociety(invoice.society, amount, reason)

    TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
        type = "Notification",
        from = "Wallet",
        message = "Success pay bill"
    })
    return true
end)

lib.callback.register('z-phone:server:TransferCheck', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then 
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Failed to check receiver!"
        })
        return {
            isValid = false,
            name = ""
        }
    end

    if type(body) ~= 'table' then return { isValid = false, name = "" } end
    local citizenid = Player.citizenid
    local queryGetCitizenByIban = "select citizenid from zp_users where iban = ?"
    local receiverCitizenid = MySQL.scalar.await(queryGetCitizenByIban, {
        body.iban
    })

    if not receiverCitizenid then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "IBAN not registered!"
        })
        return {
            isValid = false,
            name = ""
        }
    end

    if receiverCitizenid == citizenid then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Cannot transfer to your self!"
        })
        return {
            isValid = false,
            name = ""
        }
    end

    local ReceiverPlayer = xCore.GetPlayerByIdentifier(receiverCitizenid)
    if ReceiverPlayer == nil then 
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Receiver is offline!"
        })
        return {
            isValid = false,
            name = ""
        }
    end

    return {
        isValid = true,
        name = ReceiverPlayer.name
    }
end)

lib.callback.register('z-phone:server:Transfer', function(source, body)
    local Player = xCore.GetPlayerBySource(source)
    if Player == nil then 
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Failed to check receiver!"
        })
        return false
    end

    if type(body) ~= 'table' or type(body.total) ~= 'number' then return false end
    -- SECURITY: positive, finite amount only (NaN / negative / infinite corrupt balances)
    if body.total ~= body.total or body.total <= 0 or body.total == math.huge or body.total > 1000000000 then return false end
    body.note = tostring(body.note or ''):sub(1, 120)

    local citizenid = Player.citizenid

    if Player.money.bank < body.total then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Balance is not enough"
        })
        return false
    end

    local queryGetCitizenByIban = "select citizenid from zp_users where iban = ?"
    local receiverCitizenid = MySQL.scalar.await(queryGetCitizenByIban, {
        body.iban
    })

    if not receiverCitizenid then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "IBAN not registered!"
        })
        return false
    end

    if receiverCitizenid == citizenid then
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Cannot transfer to your self!"
        })
        return false
    end

    local ReceiverPlayer = xCore.GetPlayerByIdentifier(receiverCitizenid)
    if ReceiverPlayer == nil then 
        TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
            type = "Notification",
            from = "Wallet",
            message = "Receiver is offline!"
        })
        return false
    end

    local senderReason = string.format("Transfer send: %s - to %s", body.note, body.iban)
    local receiverReason = string.format("%s - from %s", "Transfer received", body.iban)
    -- SECURITY: only credit the receiver if the sender really paid
    if not Player.removeAccountMoney('bank', body.total, senderReason) then return false end
    ReceiverPlayer.addAccountMoney('bank', body.total, receiverReason)

    local content = [[
We are pleased to inform you that your recent money transfer has been successfully completed. 
\
Here are the details of the transaction:
\
Total: %s \
IBAN : %s \
Note : %s \
\
If you have any questions or need further assistance, please don't hesitate to reach out.
\
Thank you for choosing our services!
    ]]
    MySQL.Async.insert('INSERT INTO zp_emails (institution, citizenid, subject, content) VALUES (?, ?, ?, ?)', {
        "wallet",
        Player.citizenid,
        "Successful Money Transfer Confirmation",
        string.format(content, body.total, body.iban, body.note),
    })

    TriggerClientEvent("z-phone:client:sendNotifInternal", source, {
        type = "Notification",
        from = "Wallet",
        message = "Successful Money Transfer"
    })

    TriggerClientEvent("z-phone:client:sendNotifInternal", ReceiverPlayer.source, {
        type = "Notification",
        from = "Wallet",
        message = "Received Money Transfer"
    })
    return true
end)