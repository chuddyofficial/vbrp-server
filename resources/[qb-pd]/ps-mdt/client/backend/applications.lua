local resourceName = 'ps-mdt' -- legacy event prefix: pinned so MDT event names do not change with the folder name

RegisterNUICallback('getApplications', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open', applications = {} })
        return
    end

    local result = ps.callback(resourceName .. ':server:getApplications', data)
    cb(result or { success = false, applications = {} })
end)

RegisterNUICallback('approveApplication', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.id then
        cb({ success = false, message = 'Missing application id' })
        return
    end

    local result = ps.callback(resourceName .. ':server:approveApplication', data)
    cb(result or { success = false })
end)

RegisterNUICallback('denyApplication', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.id then
        cb({ success = false, message = 'Missing application id' })
        return
    end

    local result = ps.callback(resourceName .. ':server:denyApplication', data)
    cb(result or { success = false })
end)
