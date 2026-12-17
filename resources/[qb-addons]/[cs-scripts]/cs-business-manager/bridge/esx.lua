-- ═══════════════════════════════════════════
--  ESX BRIDGE
-- ═══════════════════════════════════════════
if Framework.Name ~= "esx" then return end

local funcs = {}

-- ESX account name mapping: our code uses "cash" / "bank" like QB does,
-- ESX historically calls these "money" / "bank".
local ACCOUNT_MAP = {
    cash = "money",
    bank = "bank",
}

if IsDuplicityVersion() then
    -- ── SERVER ──────────────────────────────
    local ESX = exports['es_extended']:getSharedObject()

    function funcs.GetPlayer(source)
        return ESX.GetPlayerFromId(source)
    end

    function funcs.GetPlayerByIdentifier(identifier)
        return ESX.GetPlayerFromIdentifier(identifier)
    end

    function funcs.GetIdentifier(player)
        return player.identifier
    end

    function funcs.GetName(player)
        return player.getName()
    end

    function funcs.GetJob(player)
        local job = player.getJob()
        return {
            name = job.name,
            label = job.label,
            grade = job.grade,
            gradeLabel = job.grade_label,
            onDuty = true, -- ESX has no native duty concept; treat employed as on-duty
            isBoss = job.grade_name == "boss" or job.grade == job.grade_max,
        }
    end

    function funcs.SetJob(player, jobName, grade)
        player.setJob(jobName, grade)
    end

    function funcs.SetDuty(player, onDuty)
        -- no-op: ESX has no native duty system
    end

    function funcs.GetMoney(player, account)
        local accName = ACCOUNT_MAP[account] or account
        if accName == "money" then
            return player.getMoney()
        end
        local acc = player.getAccount(accName)
        return acc and acc.money or 0
    end

    function funcs.AddMoney(player, account, amount, reason)
        local accName = ACCOUNT_MAP[account] or account
        if accName == "money" then
            player.addMoney(amount)
        else
            player.addAccountMoney(accName, amount)
        end
    end

    function funcs.RemoveMoney(player, account, amount, reason)
        local accName = ACCOUNT_MAP[account] or account
        if accName == "money" then
            player.removeMoney(amount)
        else
            player.removeAccountMoney(accName, amount)
        end
    end

    function funcs.GetOnDutyPlayers(jobName)
        local players = {}
        local xPlayers = ESX.GetExtendedPlayers('job', jobName)
        for _, p in pairs(xPlayers) do
            players[#players + 1] = p
        end
        return players
    end

    function funcs.GetJobGrades(jobName)
        local result = MySQL.query.await('SELECT * FROM job_grades WHERE job_name = ?', { jobName })
        return result
    end

    function funcs.DoesJobExist(jobName)
        local result = MySQL.scalar.await('SELECT 1 FROM jobs WHERE name = ?', { jobName })
        return result ~= nil
    end

    function funcs.Notify(source, message, type)
        TriggerClientEvent('esx:showNotification', source, message, type)
    end
else
    -- ── CLIENT ──────────────────────────────
    local ESX = exports['es_extended']:getSharedObject()

    function funcs.GetPlayerData()
        return ESX.GetPlayerData()
    end

    function funcs.GetJob()
        local job = ESX.GetPlayerData().job
        return {
            name = job.name,
            label = job.label,
            grade = job.grade,
            gradeLabel = job.grade_label,
            onDuty = true,
            isBoss = job.grade_name == "boss" or job.grade == job.grade_max,
        }
    end

    function funcs.NotifyClient(message, type)
        ESX.ShowNotification(message)
    end

    function funcs.OnPlayerLoaded(cb)
        RegisterNetEvent('esx:playerLoaded', function(xPlayer)
            cb(xPlayer)
        end)
    end

    function funcs.OnJobUpdate(cb)
        RegisterNetEvent('esx:setJob', function(job)
            cb({
                name = job.name,
                label = job.label,
                grade = job.grade,
                gradeLabel = job.grade_label,
                onDuty = true,
                isBoss = job.grade_name == "boss" or job.grade == job.grade_max,
            })
        end)
    end
end

RegisterBridge("esx", funcs)
