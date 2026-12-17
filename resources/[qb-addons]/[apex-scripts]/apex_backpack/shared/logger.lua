-- ====================================================
-- Apex Backpack - Logging System
-- ====================================================

Logger = {}

Logger.LEVELS = {
  DEBUG = 1,
  INFO = 2,
  WARN = 3,
  ERROR = 4
}

Logger.COLORS = {
  DEBUG = '^7',
  INFO = '^2',
  WARN = '^3',
  ERROR = '^1',
  RESET = '^7'
}

function Logger.getTimestamp()
  -- `os` only exists server-side in FiveM. On the client fall back to the
  -- game clock native so shared logging never crashes.
  if os and os.date then
    return os.date('%Y-%m-%d %H:%M:%S')
  end
  local y, mo, d, h, mi, s = GetLocalTime()
  return ('%04d-%02d-%02d %02d:%02d:%02d'):format(y, mo, d, h, mi, s)
end

function Logger.getLevelNumber(level)
  return Logger.LEVELS[string.upper(level)] or Logger.LEVELS.INFO
end

function Logger.shouldLog(level)
  if not Config.Logging.enabled then return false end
  local configLevel = Logger.getLevelNumber(Config.Logging.level)
  local messageLevel = Logger.getLevelNumber(level)
  return messageLevel >= configLevel
end

function Logger.formatMessage(level, category, message, data)
  local timestamp = Logger.getTimestamp()
  local formattedMessage = string.format('[%s] [Apex_BACKPACK] [%s] [%s] %s',
    timestamp, string.upper(level), string.upper(category), message)

  if data then
    formattedMessage = formattedMessage .. ' | Data: ' .. json.encode(data)
  end

  return formattedMessage
end

function Logger.log(level, category, message, data)
  if not Logger.shouldLog(level) then return end

  local formattedMessage = Logger.formatMessage(level, category, message, data)

  if Config.Logging.logToConsole then
    local color = Logger.COLORS[string.upper(level)] or Logger.COLORS.INFO
    print(color .. formattedMessage .. Logger.COLORS.RESET)
  end

  if IsDuplicityVersion() and Config.Logging.logToFile then
    Logger.writeToFile(formattedMessage)
  end

  if IsDuplicityVersion() and Config.Logging.logToDiscord and Config.Logging.discordWebhook ~= '' then
    Logger.sendToDiscord(level, category, message, data)
  end
end

function Logger.writeToFile(message)
  local file = io.open('logs/Apex_backpack.log', 'a')
  if file then
    file:write(message .. '\n')
    file:close()
  end
end

function Logger.sendToDiscord(level, category, message, data)
  local color = 65280
  if level == 'WARN' then color = 16776960
  elseif level == 'ERROR' then color = 16711680
  end

  local embed = {
    {
      title = 'Apex Backpack - ' .. string.upper(category),
      description = message,
      color = color,
      timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
      fields = {}
    }
  }

  if data then
    table.insert(embed[1].fields, {
      name = 'Additional Data',
      value = '```json\n' .. json.encode(data, { indent = true }) .. '\n```',
      inline = false
    })
  end

  PerformHttpRequest(Config.Logging.discordWebhook, function(err, text, headers) end, 'POST', json.encode({
    embeds = embed
  }), { ['Content-Type'] = 'application/json' })
end

function Logger.debug(category, message, data)
  Logger.log('DEBUG', category, message, data)
end

function Logger.info(category, message, data)
  Logger.log('INFO', category, message, data)
end

function Logger.warn(category, message, data)
  Logger.log('WARN', category, message, data)
end

function Logger.error(category, message, data)
  Logger.log('ERROR', category, message, data)
end

function Logger.logBackpackOpen(playerId, backpackId, backpackType)
  if not Config.Logging.logEvents.backpack_open then return end
  Logger.info('BACKPACK_OPEN', 'Player opened backpack', {
    playerId = playerId,
    backpackId = backpackId,
    backpackType = backpackType,
  })
end

function Logger.logBackpackClose(playerId, backpackId, backpackType)
  if not Config.Logging.logEvents.backpack_close then return end
  Logger.info('BACKPACK_CLOSE', 'Player closed backpack', {
    playerId = playerId,
    backpackId = backpackId,
    backpackType = backpackType,
  })
end

function Logger.logPinSet(playerId, backpackId, success)
  if not Config.Logging.logEvents.pin_set then return end
  local level = success and 'INFO' or 'WARN'
  local message = success and 'PIN set successfully' or 'Failed to set PIN'
  Logger.log(level, 'PIN_SET', message, {
    playerId = playerId,
    backpackId = backpackId,
    success = success,
  })
end

function Logger.logPinChange(playerId, backpackId, success)
  if not Config.Logging.logEvents.pin_change then return end
  local level = success and 'INFO' or 'WARN'
  local message = success and 'PIN changed successfully' or 'Failed to change PIN'
  Logger.log(level, 'PIN_CHANGE', message, {
    playerId = playerId,
    backpackId = backpackId,
    success = success,
  })
end

function Logger.logPinAttempt(playerId, backpackId, success, attempts)
  if not Config.Logging.logEvents.pin_attempt then return end
  local level = success and 'INFO' or 'WARN'
  local message = success and 'Correct PIN entered' or 'Incorrect PIN attempt'
  Logger.log(level, 'PIN_ATTEMPT', message, {
    playerId = playerId,
    backpackId = backpackId,
    success = success,
    attempts = attempts or 1,
  })
end

function Logger.logStorePurchase(playerId, backpackType, price)
  if not Config.Logging.logEvents.store_purchase then return end
  Logger.info('STORE_PURCHASE', 'Player purchased backpack', {
    playerId = playerId,
    backpackType = backpackType,
    price = price,
  })
end

function Logger.logInventoryAction(playerId, action, itemName, quantity, backpackId)
  if not Config.Logging.logEvents.inventory_action then return end
  Logger.info('INVENTORY_ACTION', 'Inventory action performed', {
    playerId = playerId,
    action = action,
    itemName = itemName,
    quantity = quantity,
    backpackId = backpackId,
  })
end

function Logger.logError(category, message, errorData)
  if not Config.Logging.logEvents.errors then return end
  Logger.error(category, message, errorData)
end

function Logger.init()
  if not Config.Logging.enabled then return end

  Logger.info('SYSTEM', 'Apex Backpack logging system initialized', {
    level = Config.Logging.level,
    logToFile = Config.Logging.logToFile,
    logToConsole = Config.Logging.logToConsole,
    logToDiscord = Config.Logging.logToDiscord
  })

  if IsDuplicityVersion() and Config.Logging.logToFile then
    os.execute('mkdir -p logs')
  end
end

-- Auto-initialize
CreateThread(function()
  Logger.init()
end)
