-- VBRP bridge (client): exports['qb-phone']:SendNotification(app, title, msg)
exports('SendNotification', function(app, title, msg)
    TriggerEvent('z-phone:client:sendNotifInternal', {
        type = 'Notification',
        from = tostring(title or app or 'Phone'),
        message = tostring(msg or ''),
    })
end)
