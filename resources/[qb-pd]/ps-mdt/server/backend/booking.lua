local resourceName = 'ps-mdt' -- legacy event prefix: pinned so MDT event names do not change with the folder name

-- mdt_bookings itself (CREATE TABLE + the insert-at-arrest-time write) lives in
-- reports.lua, next to the arrest logging it's a snapshot of. This file only
-- covers reading/editing an existing booking sheet.

-- Get the most recent booking sheet for a report (one arrest can book several
-- suspects; the report is looked up as the join point from the report view).
ps.registerCallback(resourceName .. ':server:getBookingsForReport', function(source, reportId)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized', bookings = {} } end

    reportId = tonumber(reportId)
    if not reportId then
        return { success = false, error = 'Invalid report id', bookings = {} }
    end

    local ok, rows = pcall(MySQL.query.await, [[
        SELECT id, reportid, citizenid, arresting_officer_citizenid, arresting_officer_name,
               booked_at, charges_json, property_json, mugshot_url, bail_amount, bail_status
        FROM mdt_bookings
        WHERE reportid = ?
        ORDER BY booked_at DESC
    ]], { reportId })

    if not ok then
        ps.warn('[getBookingsForReport] Query failed (has sql/booking.sql been applied? see reports.lua boot check): ' .. tostring(rows))
        return { success = false, error = 'Booking data unavailable', bookings = {} }
    end

    for _, row in ipairs(rows or {}) do
        if row.charges_json and row.charges_json ~= '' then
            local decOk, decoded = pcall(json.decode, row.charges_json)
            row.charges = decOk and decoded or {}
        else
            row.charges = {}
        end
        if row.property_json and row.property_json ~= '' then
            local decOk, decoded = pcall(json.decode, row.property_json)
            row.property = decOk and decoded or {}
        else
            row.property = {}
        end
    end

    return { success = true, bookings = rows or {} }
end)

-- Get every booking sheet on file for a citizen (their booking history).
ps.registerCallback(resourceName .. ':server:getBookingsForCitizen', function(source, citizenid)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized', bookings = {} } end
    if not citizenid or citizenid == '' then
        return { success = false, error = 'Missing citizen id', bookings = {} }
    end

    local ok, rows = pcall(MySQL.query.await, [[
        SELECT id, reportid, citizenid, arresting_officer_name, booked_at,
               charges_json, bail_amount, bail_status, mugshot_url
        FROM mdt_bookings
        WHERE citizenid = ?
        ORDER BY booked_at DESC
    ]], { citizenid })

    if not ok then
        ps.warn('[getBookingsForCitizen] Query failed: ' .. tostring(rows))
        return { success = false, error = 'Booking data unavailable', bookings = {} }
    end

    for _, row in ipairs(rows or {}) do
        if row.charges_json and row.charges_json ~= '' then
            local decOk, decoded = pcall(json.decode, row.charges_json)
            row.charges = decOk and decoded or {}
        else
            row.charges = {}
        end
    end

    return { success = true, bookings = rows or {} }
end)

-- Edit the bail amount before it's posted. Bound to Config.Bail.Min/Max the
-- same way the computed default already is, so an officer can't type in an
-- arbitrary number and bypass the config ceiling.
ps.registerCallback(resourceName .. ':server:updateBookingBail', function(source, bookingId, amount)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized' } end
    if not CheckPermission(src, 'booking_manage') then
        return { success = false, error = 'No permission to manage bookings' }
    end

    bookingId = tonumber(bookingId)
    amount = tonumber(amount)
    if not bookingId or not amount or amount ~= amount then
        return { success = false, error = 'Invalid booking id or amount' }
    end

    local bailCfg = Config.Bail or {}
    if bailCfg.Min then amount = math.max(amount, bailCfg.Min) end
    if bailCfg.Max then amount = math.min(amount, bailCfg.Max) end

    local updated = MySQL.update.await('UPDATE mdt_bookings SET bail_amount = ? WHERE id = ?', { amount, bookingId })
    if not updated or updated == 0 then
        return { success = false, error = 'Booking not found' }
    end

    if ps.auditLog then
        ps.auditLog(src, 'booking_bail_updated', 'booking', bookingId, { amount = amount })
    end

    return { success = true, amount = amount }
end)

-- Post/deny bail. 'posted' and 'denied' are terminal for this booking; only
-- 'unpaid' can transition (no re-opening a denied/posted bail from here).
ps.registerCallback(resourceName .. ':server:setBookingBailStatus', function(source, bookingId, status)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized' } end
    if not CheckPermission(src, 'booking_manage') then
        return { success = false, error = 'No permission to manage bookings' }
    end

    bookingId = tonumber(bookingId)
    local valid = { posted = true, denied = true }
    if not bookingId or not valid[status] then
        return { success = false, error = 'Invalid booking id or status' }
    end

    local updated = MySQL.update.await(
        "UPDATE mdt_bookings SET bail_status = ? WHERE id = ? AND bail_status = 'unpaid'",
        { status, bookingId }
    )
    if not updated or updated == 0 then
        return { success = false, error = 'Booking not found or bail already resolved' }
    end

    if ps.auditLog then
        ps.auditLog(src, 'booking_bail_' .. status, 'booking', bookingId, {})
    end

    return { success = true }
end)

-- Attach a property item logged at intake (property_json is a simple JSON
-- array appended to, not a separate table -- a booking's property list is
-- short and never queried independently of its booking).
ps.registerCallback(resourceName .. ':server:addBookingProperty', function(source, bookingId, item)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized' } end

    bookingId = tonumber(bookingId)
    if not bookingId or not item or not item.label or item.label == '' then
        return { success = false, error = 'Invalid booking id or item' }
    end

    local row = MySQL.single.await('SELECT property_json FROM mdt_bookings WHERE id = ?', { bookingId })
    if not row then
        return { success = false, error = 'Booking not found' }
    end

    local property = {}
    if row.property_json and row.property_json ~= '' then
        local ok, decoded = pcall(json.decode, row.property_json)
        if ok and type(decoded) == 'table' then property = decoded end
    end

    property[#property + 1] = {
        label = tostring(item.label):sub(1, 200),
        notes = item.notes and tostring(item.notes):sub(1, 500) or '',
        loggedAt = os.date('%Y-%m-%d %H:%M:%S'),
    }

    MySQL.update.await('UPDATE mdt_bookings SET property_json = ? WHERE id = ?', { json.encode(property), bookingId })

    if ps.auditLog then
        ps.auditLog(src, 'booking_property_added', 'booking', bookingId, { label = item.label })
    end

    return { success = true, property = property }
end)

-- Attach a mugshot URL already captured via the existing triggerSuspectMugshot
-- NUI flow (client/mugshot.lua's CaptureMugshot) -- this does NOT trigger a
-- new capture itself, it just records the resulting URL on the booking row.
ps.registerCallback(resourceName .. ':server:setBookingMugshot', function(source, bookingId, imageUrl)
    local src = source
    if not CheckAuth(src) then return { success = false, error = 'Unauthorized' } end

    bookingId = tonumber(bookingId)
    if not bookingId or not imageUrl or imageUrl == '' then
        return { success = false, error = 'Invalid booking id or image' }
    end

    MySQL.update.await('UPDATE mdt_bookings SET mugshot_url = ? WHERE id = ?', { imageUrl, bookingId })

    if ps.auditLog then
        ps.auditLog(src, 'booking_mugshot_set', 'booking', bookingId, {})
    end

    return { success = true }
end)
