DB = {}

-- ── Notes ───────────────────────────────────────────────

function DB.GetNotes(identifier)
    if not Config.UseDatabase then return {} end
    return MySQL.query.await('SELECT * FROM tablet_notes WHERE identifier = ? ORDER BY created_at DESC', { identifier }) or {}
end

function DB.AddNote(identifier, title, content)
    if not Config.UseDatabase then return nil end
    return MySQL.insert.await('INSERT INTO tablet_notes (identifier, title, content) VALUES (?, ?, ?)', { identifier, title, content })
end

function DB.DeleteNote(identifier, noteId)
    if not Config.UseDatabase then return end
    MySQL.query.await('DELETE FROM tablet_notes WHERE id = ? AND identifier = ?', { noteId, identifier })
end

-- ── Reports ─────────────────────────────────────────────

function DB.GetReports()
    if not Config.UseDatabase then return {} end
    return MySQL.query.await('SELECT * FROM tablet_reports ORDER BY created_at DESC LIMIT 200') or {}
end

function DB.CreateReport(caseNumber, title, content, authorIdentifier, authorName, job)
    if not Config.UseDatabase then return nil end
    return MySQL.insert.await(
        'INSERT INTO tablet_reports (case_number, title, content, author_identifier, author_name, job) VALUES (?, ?, ?, ?, ?, ?)',
        { caseNumber, title, content, authorIdentifier, authorName, job }
    )
end

function DB.SetReportStatus(reportId, status)
    if not Config.UseDatabase then return end
    MySQL.query.await('UPDATE tablet_reports SET status = ? WHERE id = ?', { status, reportId })
end

function DB.NextCaseNumber()
    if not Config.UseDatabase then return tostring(os.time()) end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM tablet_reports') or 0
    return ("%s-%04d"):format(os.date("%Y"), count + 1)
end

-- ── Warrants ────────────────────────────────────────────

function DB.GetWarrants()
    if not Config.UseDatabase then return {} end
    return MySQL.query.await("SELECT * FROM tablet_warrants WHERE status = 'active' ORDER BY created_at DESC") or {}
end

function DB.GetWarrantsForIdentifier(identifier)
    if not Config.UseDatabase then return {} end
    return MySQL.query.await("SELECT * FROM tablet_warrants WHERE target_identifier = ? AND status = 'active'", { identifier }) or {}
end

function DB.CreateWarrant(targetIdentifier, targetName, reason, issuedByIdentifier, issuedByName)
    if not Config.UseDatabase then return nil end
    return MySQL.insert.await(
        'INSERT INTO tablet_warrants (target_identifier, target_name, reason, issued_by_identifier, issued_by_name) VALUES (?, ?, ?, ?, ?)',
        { targetIdentifier, targetName, reason, issuedByIdentifier, issuedByName }
    )
end

function DB.ClearWarrant(warrantId)
    if not Config.UseDatabase then return end
    MySQL.query.await("UPDATE tablet_warrants SET status = 'served' WHERE id = ?", { warrantId })
end

-- ── Announcements ───────────────────────────────────────

function DB.GetAnnouncements()
    if not Config.UseDatabase then return {} end
    return MySQL.query.await('SELECT * FROM tablet_announcements ORDER BY created_at DESC LIMIT 50') or {}
end

function DB.CreateAnnouncement(title, content, authorName)
    if not Config.UseDatabase then return nil end
    return MySQL.insert.await('INSERT INTO tablet_announcements (title, content, author_name) VALUES (?, ?, ?)', { title, content, authorName })
end
