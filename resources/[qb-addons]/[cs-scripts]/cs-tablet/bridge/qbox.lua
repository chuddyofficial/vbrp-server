-- ═══════════════════════════════════════════
--  QBOX BRIDGE
-- ═══════════════════════════════════════════
if Framework.Name ~= "qbox" then return end

local funcs = {}

if IsDuplicityVersion() then
    -- ── SERVER ──────────────────────────────
    local QBX = exports.qbx_core

    function funcs.GetPlayer(source)
        return QBX:GetPlayer(source)
    end

    function funcs.GetPlayerByIdentifier(identifier)
        return QBX:GetPlayerByCitizenId(identifier)
    end

    function funcs.GetIdentifier(player)
        return player.PlayerData.citizenid
    end

    function funcs.GetName(player)
        local d = player.PlayerData.charinfo
        return ("%s %s"):format(d.firstname, d.lastname)
    end

    function funcs.GetJob(player)
        local job = player.PlayerData.job
        return {
            name = job.name,
            label = job.label,
            grade = job.grade.level,
            gradeLabel = job.grade.name,
            onDuty = job.onduty,
            isBoss = job.isboss,
        }
    end

    function funcs.SetJob(player, jobName, grade)
        return exports.qbx_core:SetJob(player.PlayerData.source, jobName, grade)
    end

    function funcs.SetDuty(player, onDuty)
        exports.qbx_core:SetJobDuty(player.PlayerData.source, onDuty)
    end

    function funcs.GetMoney(player, account)
        return player.PlayerData.money[account] or 0
    end

    function funcs.AddMoney(player, account, amount, reason)
        return player.Functions.AddMoney(account, amount, reason or "business-manager")
    end

    function funcs.RemoveMoney(player, account, amount, reason)
        return player.Functions.RemoveMoney(account, amount, reason or "business-manager")
    end

    function funcs.GetOnDutyPlayers(jobName)
        local players = {}
        local all = QBX:GetQBPlayers()
        for _, p in pairs(all) do
            if p.PlayerData.job.name == jobName and p.PlayerData.job.onduty then
                players[#players + 1] = p
            end
        end
        return players
    end

    function funcs.GetJobGrades(jobName)
        local job = exports.qbx_core:GetJob(jobName)
        if not job then return nil end
        return job.grades
    end

    function funcs.DoesJobExist(jobName)
        return exports.qbx_core:GetJob(jobName) ~= nil
    end

    function funcs.Notify(source, message, type)
        TriggerClientEvent('ox_lib:notify', source, { description = message, type = type or "inform" })
    end
else
    -- ── CLIENT ──────────────────────────────

    function funcs.GetPlayerData()
        return exports.qbx_core:GetPlayerData()
    end

    function funcs.GetJob()
        local job = exports.qbx_core:GetPlayerData().job
        return {
            name = job.name,
            label = job.label,
            grade = job.grade.level,
            gradeLabel = job.grade.name,
            onDuty = job.onduty,
            isBoss = job.isboss,
        }
    end

    function funcs.NotifyClient(message, type)
        lib.notify({ description = message, type = type or "inform" })
    end

    function funcs.OnPlayerLoaded(cb)
        RegisterNetEvent('QBCore:Client:OnPlayerLoaded', cb)
    end

    function funcs.OnJobUpdate(cb)
        RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
            cb({
                name = job.name,
                label = job.label,
                grade = job.grade.level,
                gradeLabel = job.grade.name,
                onDuty = job.onduty,
                isBoss = job.isboss,
            })
        end)
    end
end

RegisterBridge("qbox", funcs)
