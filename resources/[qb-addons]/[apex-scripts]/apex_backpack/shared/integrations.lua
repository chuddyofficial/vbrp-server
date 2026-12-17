-- ====================================================
-- Apex Backpack - Integrations  (OPEN SOURCE)
-- ----------------------------------------------------
-- Thin, overridable wrappers around ox_lib for
-- notifications, text UI and progress bars. The
-- encrypted core only ever calls these functions, so
-- you can re-route them to any notify/target resource
-- without touching protected code.
--
-- To use a different provider, define the matching
-- Integrations.On* hook and return true to short-circuit
-- the default ox_lib behaviour. Example:
--
--   function Integrations.OnNotify(message, ntype, opts)
--     exports['myNotify']:Send(ntype, message)
--     return true  -- skip ox_lib
--   end
-- ====================================================

Integrations = Integrations or {}

-- Normalise notification types to ox_lib's vocabulary.
local function normType(t)
  if t == 'info' then return 'inform' end
  return t or 'inform'
end

if IsDuplicityVersion() then
  -- ============= SERVER =============
  -- Notify a specific player (src). Routed to the client.
  function Integrations.Notify(src, message, ntype, opts)
    if not src then return end
    TriggerClientEvent('apex_backpack:notify', src, message, ntype, opts or {})
  end
else
  -- ============= CLIENT =============

  -- Resolve which notification backend to use.
  -- 'auto' matches the running framework; otherwise honour the config.
  local function notifyProvider()
    local p = (Config.notify and Config.notify.provider) or 'auto'
    if p and p ~= 'auto' then return p end
    if GetResourceState('qb-core') == 'started' then return 'qb' end
    if GetResourceState('es_extended') == 'started' then return 'esx' end
    return 'ox'
  end

  -- QBCore:Notify only knows a few types; map ours onto them.
  local QB_TYPE = { error = 'error', success = 'success', warning = 'warning', info = 'primary', inform = 'primary' }

  -- Notification. Two ways to customise:
  --   1) Config.notify.provider = 'ox' | 'qb' | 'esx' | 'custom'
  --   2) define Integrations.OnNotify(message, ntype, opts) and return true
  --      to fully take over (works with any resource).
  function Integrations.Notify(message, ntype, opts)
    opts = opts or {}

    -- Full manual override always wins.
    if Integrations.OnNotify and Integrations.OnNotify(message, ntype, opts) then return end

    local provider = notifyProvider()
    local duration = opts.duration or (Config.notify and Config.notify.duration) or 5000

    if provider == 'custom' then
      return -- nothing built-in: rely solely on Integrations.OnNotify
    elseif provider == 'qb' then
      return TriggerEvent('QBCore:Notify', message, QB_TYPE[ntype] or 'primary', duration)
    elseif provider == 'esx' then
      return TriggerEvent('esx:showNotification', message, ntype or 'info', duration)
    end

    -- default: ox_lib
    lib.notify({
      title       = opts.title or (Config.notify and Config.notify.title) or 'Backpack',
      description = message,
      type        = normType(ntype),
      duration    = duration,
      position    = opts.position or (Config.notify and Config.notify.position) or 'top-right',
      icon        = opts.icon,
    })
  end

  -- Receive server-pushed notifications.
  RegisterNetEvent('apex_backpack:notify', function(message, ntype, opts)
    Integrations.Notify(message, ntype, opts)
  end)

  -- Persistent text UI. Override Integrations.OnShowTextUI / OnHideTextUI.
  function Integrations.ShowTextUI(text, opts)
    opts = opts or {}
    if Integrations.OnShowTextUI and Integrations.OnShowTextUI(text, opts) then return end
    lib.showTextUI(text, {
      position = opts.position or (Config.textui and Config.textui.position) or 'left-center',
      icon     = opts.icon or (Config.textui and Config.textui.icon),
    })
  end

  function Integrations.HideTextUI()
    if Integrations.OnHideTextUI and Integrations.OnHideTextUI() then return end
    lib.hideTextUI()
  end

  -- Progress bar (returns true if completed, false if cancelled).
  function Integrations.Progress(opts)
    return lib.progressBar(opts)
  end

  -- ---- Back-compat exports for other resources ----
  exports('showNotification', function(ntype, message, duration)
    Integrations.Notify(message, ntype, { duration = duration })
  end)

  exports('showProgressBar', function(label, duration, useWhileDead, canCancel, disable)
    return Integrations.Progress({
      duration     = duration or 2000,
      label        = label or 'Processing...',
      useWhileDead = useWhileDead or false,
      canCancel    = canCancel ~= false,
      disable      = disable or { car = true, move = true, combat = true },
      anim         = { dict = 'mp_common', clip = 'givetake1_a' },
    })
  end)
end
