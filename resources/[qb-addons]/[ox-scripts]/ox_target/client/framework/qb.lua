-- QBCore (qb-core) support for option `groups`: job and gang, with grade.
-- Upstream only ships ox / esx / qbx / nd, so on plain qb-core the stub in
-- client/utils.lua showed every group-restricted option to everyone.
local QBCore = exports['qb-core']:GetCoreObject()
local utils = require 'client.utils'

local playerJob, playerGang

---@param data table?
local function setPlayerData(data)
    playerJob = data and data.job or nil
    playerGang = data and data.gang or nil
end

-- ox_target (re)started while the character is already loaded.
if LocalPlayer.state.isLoggedIn then
    setPlayerData(QBCore.Functions.GetPlayerData())
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    setPlayerData(QBCore.Functions.GetPlayerData())
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    setPlayerData(nil)
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    setPlayerData(data)
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    playerJob = job
end)

RegisterNetEvent('QBCore:Client:OnGangUpdate', function(gang)
    playerGang = gang
end)

---Job and gang as one flat table: name -> grade level.
---@return table<string, number>
local function getGroups()
    local groups = {}

    if playerJob and playerJob.name then
        groups[playerJob.name] = tonumber(playerJob.grade and playerJob.grade.level) or 0
    end

    -- 'none' is qb-core's "no gang" placeholder, not a real group.
    if playerGang and playerGang.name and playerGang.name ~= 'none' then
        groups[playerGang.name] = tonumber(playerGang.grade and playerGang.grade.level) or 0
    end

    return groups
end

---@diagnostic disable-next-line: duplicate-set-field
function utils.hasPlayerGotGroup(filter)
    local groups = getGroups()
    local _type = type(filter)

    if _type == 'string' then
        return groups[filter] ~= nil
    elseif _type == 'table' then
        local tabletype = table.type(filter)

        if tabletype == 'hash' then
            for name, grade in pairs(filter) do
                local playerGrade = groups[name]

                if playerGrade and (tonumber(grade) or 0) <= playerGrade then
                    return true
                end
            end
        elseif tabletype == 'array' then
            for i = 1, #filter do
                if groups[filter[i]] then
                    return true
                end
            end
        end
    end

    return false
end
