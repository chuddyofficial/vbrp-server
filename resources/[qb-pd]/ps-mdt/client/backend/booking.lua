local resourceName = 'ps-mdt' -- legacy event prefix: pinned so MDT event names do not change with the folder name

RegisterNUICallback('getBookingsForReport', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.reportId then
        cb({ success = false, message = 'Missing report ID' })
        return
    end

    local result = ps.callback(resourceName .. ':server:getBookingsForReport', data.reportId)
    cb(result or { success = false, bookings = {} })
end)

RegisterNUICallback('getBookingsForCitizen', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.citizenid then
        cb({ success = false, message = 'Missing citizen ID' })
        return
    end

    local result = ps.callback(resourceName .. ':server:getBookingsForCitizen', data.citizenid)
    cb(result or { success = false, bookings = {} })
end)

RegisterNUICallback('updateBookingBail', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.bookingId then
        cb({ success = false, message = 'Missing booking ID' })
        return
    end

    local result = ps.callback(resourceName .. ':server:updateBookingBail', data.bookingId, data.amount)
    cb(result or { success = false })
end)

RegisterNUICallback('setBookingBailStatus', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.bookingId or not data.status then
        cb({ success = false, message = 'Missing booking ID or status' })
        return
    end

    local result = ps.callback(resourceName .. ':server:setBookingBailStatus', data.bookingId, data.status)
    cb(result or { success = false })
end)

RegisterNUICallback('addBookingProperty', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.bookingId or not data.item then
        cb({ success = false, message = 'Missing booking ID or item' })
        return
    end

    local result = ps.callback(resourceName .. ':server:addBookingProperty', data.bookingId, data.item)
    cb(result or { success = false })
end)

RegisterNUICallback('setBookingMugshot', function(data, cb)
    if not MDTOpen then
        cb({ success = false, message = 'MDT is not open' })
        return
    end
    if not data or not data.bookingId or not data.imageUrl then
        cb({ success = false, message = 'Missing booking ID or image' })
        return
    end

    local result = ps.callback(resourceName .. ':server:setBookingMugshot', data.bookingId, data.imageUrl)
    cb(result or { success = false })
end)
