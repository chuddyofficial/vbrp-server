local QBCore = exports['qb-core']:GetCoreObject()

local submitting = {}   -- [src] = true while a submission is being written
local lastSubmit = {}   -- [src] = GetGameTimer() of the last accepted attempt

--- Cap a free-text field's length and coerce to a plain string. Never trust
--- client-supplied text lengths/types when writing to the DB.
---@param value any
---@param maxLen number
---@return string
local function sanitizeText(value, maxLen)
    if type(value) ~= 'string' then
        value = tostring(value or '')
    end
    value = value:gsub('[\1-\8\11\12\14-\31]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #value > maxLen then
        value = value:sub(1, maxLen)
    end
    return value
end

--- Age from the character's own birthdate. Exact for YYYY-MM-DD, year-only for
--- other layouts, nil when the date is unusable (e.g. the 00-00-0000 default).
---@param birthdate any
---@return number|nil
local function ageFromBirthdate(birthdate)
    if type(birthdate) ~= 'string' then return nil end
    local now = os.date('*t')

    local y, m, d = birthdate:match('^(%d%d%d%d)[-/](%d%d?)[-/](%d%d?)$')
    if y then
        y, m, d = tonumber(y), tonumber(m), tonumber(d)
        if y < 1900 or y > now.year or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
        local age = now.year - y
        if now.month < m or (now.month == m and now.day < d) then age = age - 1 end
        return age
    end

    y = birthdate:match('(%d%d%d%d)$')
    if y then
        y = tonumber(y)
        if y < 1900 or y > now.year then return nil end
        return now.year - y
    end
    return nil
end

local function characterName(Player)
    local charinfo = Player.PlayerData.charinfo or {}
    local name = ((charinfo.firstname or '') .. ' ' .. (charinfo.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
    if name == '' then name = 'Unknown' end
    return name
end

--- In-game heads-up for on-duty-or-not command staff who can review applications.
local function notifyStaff(name)
    local minGrade = Config.NotifyMinGrade or 11
    for _, ply in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = ply.PlayerData.job
        if job and job.name == Config.Job.name and job.grade and (tonumber(job.grade.level) or 0) >= minGrade then
            QBCore.Functions.Notify(ply.PlayerData.source, ('New LSPD application from %s. Review it in the MDT, Applications tab.'):format(name), 'primary', 8000)
        end
    end
end

--- Optional Discord alert. The URL is read from a convar so it never lives in this resource:
---   set vbrp_apply_webhook "https://discord.com/api/webhooks/..."
local function notifyWebhook(id, name)
    local url = GetConvar('vbrp_apply_webhook', '')
    if url == '' then return end
    PerformHttpRequest(url, function() end, 'POST', json.encode({
        username = 'LSPD Applications',
        embeds = { {
            title = 'New LSPD application',
            description = ('**%s** submitted application **#%d**. Review it in the MDT, Applications tab.'):format(name, id),
            color = 3900150,
            timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
        } },
    }), { ['Content-Type'] = 'application/json' })
end

--- Where does this citizen stand right now?
--- state: member | pending | cooldown | open
local function getStatus(Player)
    if Player.PlayerData.job and Player.PlayerData.job.name == Config.Job.name then
        return { state = 'member', message = 'You are already a member of the LSPD.' }
    end

    local citizenid = Player.PlayerData.citizenid

    local pending = MySQL.single.await(
        "SELECT id, DATE_FORMAT(submitted_at, '%Y-%m-%d %H:%i') AS submitted FROM mdt_applications WHERE citizenid = ? AND status = ? ORDER BY id DESC LIMIT 1",
        { citizenid, 'pending' })
    if pending then
        -- Place in the review queue: pending applications submitted before this one, plus this one.
        local ahead = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM mdt_applications WHERE status = 'pending' AND id < ?", { pending.id })) or 0
        return {
            state = 'pending',
            id = pending.id,
            position = ahead + 1,
            submitted = pending.submitted,
            message = ('Your application (#%d, submitted %s) is in the review queue at position %d. You will be notified when a decision is made.'):format(pending.id, pending.submitted or 'recently', ahead + 1),
        }
    end

    local lastDenied = MySQL.single.await([[
        SELECT id, review_notes, TIMESTAMPDIFF(SECOND, denied_at, NOW()) AS elapsed
        FROM mdt_applications
        WHERE citizenid = ? AND status = ? AND denied_at IS NOT NULL
        ORDER BY id DESC LIMIT 1
    ]], { citizenid, 'denied' })

    if lastDenied then
        local cooldownSeconds = (Config.ReapplyCooldownDays or 3) * 86400
        local elapsed = tonumber(lastDenied.elapsed) or cooldownSeconds
        if elapsed < cooldownSeconds then
            local remaining = math.ceil((cooldownSeconds - elapsed) / 86400)
            local msg = ('Your last application was denied. You may re-apply in %d day(s).'):format(remaining)
            if lastDenied.review_notes and lastDenied.review_notes ~= '' then
                msg = msg .. ' Reviewer notes: ' .. lastDenied.review_notes
            end
            return { state = 'cooldown', message = msg, daysLeft = remaining }
        end
    end

    return { state = 'open' }
end

QBCore.Functions.CreateCallback('vbrp_lspd_apply:server:status', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then cb({ state = 'error', message = 'Player not found.' }) return end
    cb(getStatus(Player))
end)

QBCore.Functions.CreateCallback('vbrp_lspd_apply:server:submit', function(source, cb, data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then
        cb({ success = false, message = 'Player not found.' })
        return
    end

    -- One submission at a time per player, and a short pause between attempts.
    local now = GetGameTimer()
    if submitting[src] or (lastSubmit[src] and now - lastSubmit[src] < (Config.SubmitCooldownSeconds or 15) * 1000) then
        cb({ success = false, message = 'Please wait a moment before trying again.' })
        return
    end
    submitting[src] = true
    local function finish(result)
        submitting[src] = nil
        cb(result)
    end

    -- Eligibility is decided from server state only: current job, pending row, denial cooldown.
    local status = getStatus(Player)
    if status.state ~= 'open' then
        finish({ success = false, message = status.message })
        return
    end

    data = type(data) == 'table' and data or {}
    local maxLen = Config.MaxAnswerLength or 3000
    local minLen = Config.MinAnswerLength or 40

    -- Age comes from the character record; the form value is only a fallback for unusable dates.
    local charinfo = Player.PlayerData.charinfo or {}
    local age = ageFromBirthdate(charinfo.birthdate)
    if not age then age = math.floor(tonumber(data.age) or 0) end
    local minAge = Config.MinAge or 18
    if age < minAge then
        finish({ success = false, field = 'age', message = ('You must be at least %d years old to apply.'):format(minAge) })
        return
    end
    if age > 100 then
        finish({ success = false, field = 'age', message = 'Please enter a valid age.' })
        return
    end

    local answers = {
        age = tostring(age),
        whyJoin = sanitizeText(data.whyJoin, maxLen),
        priorExperience = sanitizeText(data.priorExperience, maxLen),
        availability = sanitizeText(data.availability, 300),
        scenarioAnswer = sanitizeText(data.scenarioAnswer, maxLen),
    }

    if #answers.whyJoin < minLen then
        finish({ success = false, field = 'whyJoin', message = ('Please give a fuller answer to "Why do you want to join?" (at least %d characters).'):format(minLen) })
        return
    end
    if #answers.scenarioAnswer < minLen then
        finish({ success = false, field = 'scenarioAnswer', message = ('Please give a fuller answer to the scenario question (at least %d characters).'):format(minLen) })
        return
    end
    if answers.availability == '' then
        finish({ success = false, field = 'availability', message = 'Please tell us your availability.' })
        return
    end
    if data.confirm ~= true then
        finish({ success = false, field = 'confirm', message = 'Please confirm that the answers are your own and that you have read the LSPD rules.' })
        return
    end

    local discord = sanitizeText(data.discord, 60)
    local resolvedDiscord = QBCore.Functions.GetIdentifier(src, 'discord')
    if resolvedDiscord and resolvedDiscord ~= '' then
        discord = resolvedDiscord
    end

    local name = characterName(Player)
    local citizenid = Player.PlayerData.citizenid

    -- Conditional insert: if a pending row appeared since getStatus (two clients, two tabs), nothing is written.
    local insertId = MySQL.insert.await([[
        INSERT INTO mdt_applications (citizenid, character_name, discord, answers, status)
        SELECT ?, ?, ?, ?, 'pending' FROM DUAL
        WHERE NOT EXISTS (SELECT 1 FROM mdt_applications WHERE citizenid = ? AND status = 'pending')
    ]], { citizenid, name, discord, json.encode(answers), citizenid })

    if not insertId or insertId == 0 then
        finish({ success = false, message = 'You already have a pending application. Please wait for it to be reviewed.' })
        return
    end

    lastSubmit[src] = GetGameTimer()
    QBCore.Functions.Notify(src, 'Your LSPD application has been submitted for review.', 'success')
    notifyStaff(name)
    notifyWebhook(insertId, name)
    local ahead = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM mdt_applications WHERE status = 'pending' AND id < ?", { insertId })) or 0
    finish({ success = true, message = ('Application #%d submitted. You are number %d in the review queue and will be notified when it has been reviewed.'):format(insertId, ahead + 1) })
end)

-- Applicants who were offline when their application was reviewed are told on their next login.
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local src = Player and Player.PlayerData and Player.PlayerData.source
    local citizenid = Player and Player.PlayerData and Player.PlayerData.citizenid
    if not src or not citizenid then return end

    SetTimeout(10000, function()
        if not QBCore.Functions.GetPlayer(src) then return end
        local ok, rows = pcall(MySQL.query.await,
            'SELECT id, status, review_notes FROM mdt_applications WHERE citizenid = ? AND applicant_notified = 0 ORDER BY id',
            { citizenid })
        if not ok or not rows or #rows == 0 then return end

        for _, row in ipairs(rows) do
            if row.status == 'approved' then
                QBCore.Functions.Notify(src, 'Your LSPD application has been approved. Welcome to the department!', 'success', 10000)
            elseif row.status == 'denied' then
                local msg = 'Your LSPD application was denied.'
                if row.review_notes and row.review_notes ~= '' then msg = msg .. ' Reviewer notes: ' .. row.review_notes end
                QBCore.Functions.Notify(src, msg, 'error', 12000)
            end
        end
        MySQL.update('UPDATE mdt_applications SET applicant_notified = 1 WHERE citizenid = ? AND applicant_notified = 0', { citizenid })
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    submitting[src] = nil
    lastSubmit[src] = nil
end)
