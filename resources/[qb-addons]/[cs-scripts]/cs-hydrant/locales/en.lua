Locales = Locales or {}

Locales["en"] = {
    -- toggle
    enabled = "Hydrant interactions enabled",
    disabled = "Hydrant interactions disabled",

    -- tools
    needTool = "You don't have a tool that can open this hydrant",
    toolBroke = "Your %s broke",

    -- targeting labels
    target_unscrew = "Unscrew Cap",
    target_drink = "Drink Water",
    target_fillBottle = "Fill Bottle",
    target_closeCap = "Close Cap",
    target_repair = "Repair Hydrant",
    target_lock = "Lock Hydrant",
    target_unlock = "Unlock Hydrant",
    target_inspect = "Inspect Water",
    target_thaw = "Thaw Hydrant",
    target_flush = "Flush Hydrant",

    -- progress bar labels
    unscrewing = "Unscrewing hydrant cap...",
    drinking = "Drinking from hydrant...",
    fillingBottle = "Filling bottle...",
    repairing = "Repairing hydrant...",
    thawing = "Thawing hydrant...",
    flushing = "Flushing hydrant...",

    -- outcomes
    refreshed = "You feel refreshed",
    bottleFilled = "Bottle filled",
    repaired = "Hydrant repaired",
    thawed = "Hydrant thawed",
    flushed = "Hydrant flushed and clean",
    locked = "Hydrant locked",
    unlocked = "Hydrant unlocked",

    -- failures / gating
    tooFar = "You're too far from the hydrant",
    notOpen = "This hydrant hasn't been unscrewed yet",
    alreadyOpen = "This hydrant is already open",
    isLocked = "This hydrant is locked",
    isBurst = "This hydrant is burst and needs repairing first",
    isFrozen = "This hydrant is frozen solid",
    isJammed = "The cap is jammed — try again",
    onCooldown = "You need to wait before drinking again",
    cancelled = "Cancelled",
    needBottle = "You need an empty bottle",
    needPurification = "This water looks contaminated — use purification tablets first",
    noPermission = "You can't do that",
    districtOutage = "This district has no water supply right now",
    lowPressure = "Water pressure is too low here",
    needsFlush = "This hydrant is contaminated and needs to be flushed first",
    nothingToRepair = "This hydrant doesn't need repairing",
    nothingToFlush = "This hydrant's water is fine",
    cannotCarry = "You can't carry that",
    illegalFine = "You were fined $%d for tampering with a hydrant",
    repairPaid = "Repair bonus: $%d",

    -- skill check feedback
    skillCheckMinorFail = "Slipped — that cost you some time",
    skillCheckModerateFail = "The cap jammed up",
    skillCheckCriticalFail = "You lost control of the hydrant!",

    -- quality
    quality_inspect = "Water quality: %s",
    quality_sick = "That water didn't sit right with you...",

    -- burst
    burstDispatchMessage = "Fire hydrant burst at %s",

    -- witness
    witnessDispatchMessage = "Reports of hydrant tampering near %s",

    -- fire/police
    fireOnly = "Only fire department personnel can do that",
    policeOnly = "Only police can do that",

    -- admin
    adminOutageStarted = "Outage triggered for district: %s",
    adminOutageEnded = "Outage ended for district: %s",
    adminHydrantsReset = "All hydrants reset",
}

function Loc(key, ...)
    local str = (Locales[Config.Locale] and Locales[Config.Locale][key]) or Locales["en"][key] or key
    if select('#', ...) > 0 then
        return str:format(...)
    end
    return str
end
