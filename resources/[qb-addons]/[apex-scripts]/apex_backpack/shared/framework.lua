-- ====================================================
-- Apex Backpack - Framework Auto-Detection
-- ====================================================

-- This module detects ESX or QBCore automatically and provides
-- a unified API for framework-specific operations.

Apex = Apex or {}
Apex.Framework = nil
Apex.FrameworkObj = nil

function Apex.DetectFramework()
  if Config.Framework ~= 'auto' then
    if Config.Framework == 'esx' then
      Apex.Framework = 'esx'
      return 'esx'
    elseif Config.Framework == 'qbcore' then
      Apex.Framework = 'qbcore'
      return 'qbcore'
    end
  end

  -- Auto-detection
  if GetResourceState('es_extended') == 'started' then
    Apex.Framework = 'esx'
    return 'esx'
  elseif GetResourceState('qb-core') == 'started' then
    Apex.Framework = 'qbcore'
    return 'qbcore'
  end

  -- Fallback: ox_inventory works standalone, framework is optional
  Apex.Framework = 'standalone'
  return 'standalone'
end

-- Get the framework object (server-side or client-side)
function Apex.GetFrameworkObject()
  if Apex.FrameworkObj then
    return Apex.FrameworkObj
  end

  local fw = Apex.DetectFramework()

  if fw == 'esx' then
    Apex.FrameworkObj = exports['es_extended']:getSharedObject()
  elseif fw == 'qbcore' then
    Apex.FrameworkObj = exports['qb-core']:GetCoreObject()
  end

  return Apex.FrameworkObj
end

-- Get player identifier (server-side)
function Apex.GetPlayerIdentifier(source)
  local fw = Apex.DetectFramework()

  if fw == 'esx' then
    local ESX = Apex.GetFrameworkObject()
    if ESX then
      local xPlayer = ESX.GetPlayerFromId(source)
      if xPlayer then
        return xPlayer.identifier
      end
    end
  elseif fw == 'qbcore' then
    local QBCore = Apex.GetFrameworkObject()
    if QBCore then
      local Player = QBCore.Functions.GetPlayer(source)
      if Player then
        return Player.PlayerData.citizenid
      end
    end
  end

  -- Fallback: use license
  for _, id in ipairs(GetPlayerIdentifiers(source)) do
    if string.find(id, 'license:') then
      return id
    end
  end

  return tostring(source)
end

-- Get player name (server-side)
function Apex.GetPlayerName(source)
  local fw = Apex.DetectFramework()

  if fw == 'esx' then
    local ESX = Apex.GetFrameworkObject()
    if ESX then
      local xPlayer = ESX.GetPlayerFromId(source)
      if xPlayer then
        return xPlayer.getName()
      end
    end
  elseif fw == 'qbcore' then
    local QBCore = Apex.GetFrameworkObject()
    if QBCore then
      local Player = QBCore.Functions.GetPlayer(source)
      if Player then
        local charinfo = Player.PlayerData.charinfo
        return charinfo.firstname .. ' ' .. charinfo.lastname
      end
    end
  end

  return GetPlayerName(source) or 'Unknown'
end

-- Register a usable item with the framework (server-side). Inventories other
-- than ox_inventory (qb, qs, origen, ...) dispatch item use through this
-- registry. cb(source, itemData) — itemData is the used slot when the
-- framework passes one, nil otherwise. Returns true when registered.
function Apex.RegisterUsableItem(itemName, cb)
  local fw = Apex.DetectFramework()
  local obj = Apex.GetFrameworkObject()
  if not obj then return false end

  if fw == 'esx' then
    obj.RegisterUsableItem(itemName, function(source, _, item)
      cb(source, type(item) == 'table' and item or nil)
    end)
    return true
  elseif fw == 'qbcore' then
    obj.Functions.CreateUseableItem(itemName, function(source, item)
      cb(source, type(item) == 'table' and item or nil)
    end)
    return true
  end
  return false
end

-- ESX calls cash 'money'; everything else uses the QBCore names.
local ESX_ACCOUNT = { cash = 'money' }

-- Take `amount` from the first account in `accounts` that can cover it
-- (server-side). Returns the account it came from, or nil.
function Apex.RemoveMoney(source, amount, accounts)
  local fw = Apex.DetectFramework()
  local obj = Apex.GetFrameworkObject()
  if not obj then return nil end

  for _, account in ipairs(accounts or { 'cash', 'bank' }) do
    if fw == 'esx' then
      local xPlayer = obj.GetPlayerFromId(source)
      if not xPlayer then return nil end
      local name = ESX_ACCOUNT[account] or account
      local acc = xPlayer.getAccount(name)
      if acc and (acc.money or 0) >= amount then
        xPlayer.removeAccountMoney(name, amount, 'apex_backpack shop')
        return account
      end
    elseif fw == 'qbcore' then
      local Player = obj.Functions.GetPlayer(source)
      if not Player then return nil end
      if (Player.Functions.GetMoney(account) or 0) >= amount
         and Player.Functions.RemoveMoney(account, amount, 'apex_backpack shop') then
        return account
      end
    end
  end
  return nil
end

-- Give money back to an account (refund of a purchase that could not finish).
function Apex.AddMoney(source, amount, account)
  local fw = Apex.DetectFramework()
  local obj = Apex.GetFrameworkObject()
  if not obj then return end

  if fw == 'esx' then
    local xPlayer = obj.GetPlayerFromId(source)
    if xPlayer then xPlayer.addAccountMoney(ESX_ACCOUNT[account] or account, amount, 'apex_backpack refund') end
  elseif fw == 'qbcore' then
    local Player = obj.Functions.GetPlayer(source)
    if Player then Player.Functions.AddMoney(account, amount, 'apex_backpack refund') end
  end
end

-- Initialize framework detection
CreateThread(function()
  local fw = Apex.DetectFramework()
  print('^2[Apex Backpack]^7 Framework detected: ^3' .. fw .. '^7')
end)
