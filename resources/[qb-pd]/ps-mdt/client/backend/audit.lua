local resourceName = 'ps-mdt' -- legacy event prefix: pinned so MDT event names do not change with the folder name

RegisterNUICallback('getAuditLogs', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end

    local result = ps.callback(resourceName .. ':server:getAuditLogs', data)
    cb(result or {})
end)

RegisterNUICallback('getAuditLogsByCase', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end

    local result = ps.callback(
        resourceName .. ':server:getAuditLogsByCase',
        data.caseId,
        data.page,
        data.limit
    )
    cb(result or {})
end)
