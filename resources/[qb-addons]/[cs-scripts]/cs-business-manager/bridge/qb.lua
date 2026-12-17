-- ═══════════════════════════════════════════
--  QBCORE BRIDGE
-- ═══════════════════════════════════════════
if Framework.Name ~= "qb" then return end

local QBCore = exports['qb-core']:GetCoreObject()
local funcs = {}

if IsDuplicityVersion() then
    -- ── SERVER ──────────────────────────────

    function funcs.GetPlayer(source)
        return QBCore.Functions.GetPlayer(source)
    end

    function funcs.GetPlayerByIdentifier(identifier)
        return QBCore.Functions.GetPlayerByCitizenId(identifier)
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
        return player.Functions.SetJob(jobName, grade)
    end

    function funcs.SetDuty(player, onDuty)
        player.Functions.SetJobDuty(onDuty)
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
        local qbPlayers = QBCore.Functions.GetQBPlayers()
        for _, p in pairs(qbPlayers) do
            if p.PlayerData.job.name == jobName and p.PlayerData.job.onduty then
                players[#players + 1] = p
            end
        end
        return players
    end

    function funcs.GetJobGrades(jobName)
        local job = QBCore.Shared.Jobs[jobName]
        if not job then return nil end
        return job.grades
    end

    function funcs.DoesJobExist(jobName)
        return QBCore.Shared.Jobs[jobName] ~= nil
    end

    function funcs.Notify(source, message, type)
        TriggerClientEvent('QBCore:Notify', source, message, type or "primary")
    end
else
    -- ── CLIENT ──────────────────────────────

    function funcs.GetPlayerData()
        return QBCore.Functions.GetPlayerData()
    end

    function funcs.GetJob()
        local job = QBCore.Functions.GetPlayerData().job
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
        QBCore.Functions.Notify(message, type or "primary")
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

RegisterBridge("qb", funcs)
