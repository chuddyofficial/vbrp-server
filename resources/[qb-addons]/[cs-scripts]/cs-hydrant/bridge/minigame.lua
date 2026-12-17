-- ═══════════════════════════════════════════
--  MINIGAME BRIDGE (client-only)
-- ═══════════════════════════════════════════
-- Config.Minigame: "auto" (vbrp-lockpick if started, else ox_lib) | "vbrp-lockpick" | "ox_lib" | "none".
-- "none" skips the skill check and the unscrew becomes a plain progress bar.
-- vbrp-lockpick (exports['vbrp-lockpick']:StartAsync(tier)) is verified by its own server, so it is the
-- trustworthy option; if it errors or is busy we fall back to the old ox_lib skill check.
if IsDuplicityVersion() then return end

Minigame = {}

local TIER_BY_DIFFICULTY = { easy = 'easy', medium = 'medium', hard = 'hard' }

-- reasons that mean "the minigame could not run", not "the player failed it"
local UNAVAILABLE_REASONS = { busy = true, no_token = true }

-- the hardest configured stage decides the tier and how bad a failure is
local function hardestStage(difficulty)
    return difficulty[#difficulty] or "easy"
end

local function gradeFail(difficulty)
    -- neither minigame reports which stage failed, so grade by how hard the check was
    local stage = hardestStage(difficulty)
    if stage == "hard" then return "critical" end
    if stage == "medium" then return "moderate" end
    return "minor"
end

local function resolveMinigame()
    local wanted = Config.Minigame
    if wanted == "none" then return "none" end
    if (wanted == "auto" or wanted == "vbrp-lockpick") and GetResourceState("vbrp-lockpick") == "started" then
        return "vbrp-lockpick"
    end
    if wanted == "vbrp-lockpick" or wanted == "auto" or wanted == "ox_lib" then
        if GetResourceState("ox_lib") == "started" and lib then return "ox_lib" end
    end
    return "none"
end

-- Returns "success" | "unavailable" | nil(failed, caller grades it)
local function runLockpick(difficulty)
    local tier = TIER_BY_DIFFICULTY[hardestStage(difficulty)] or 'medium'
    local ok, success, reason = pcall(function()
        return exports['vbrp-lockpick']:StartAsync(tier)
    end)
    if not ok then return "unavailable" end
    if success == true then return "success" end
    if UNAVAILABLE_REASONS[reason] then return "unavailable" end
    return nil
end

local function runOxSkillCheck(difficulty)
    if GetResourceState("ox_lib") ~= "started" or not lib then return "success" end
    local success = lib.skillCheck(difficulty, { 'w', 'a', 's', 'd' })
    if success then return "success" end
    return nil
end

-- difficulty: array like { "easy", "easy", "medium" } (one skill check stage per entry)
-- returns: "success" | "minor" | "moderate" | "critical"
-- Blocking: call from a thread / event handler.
function Minigame.RunSkillCheck(difficulty)
    difficulty = (type(difficulty) == "table" and #difficulty > 0) and difficulty or { "easy" }

    local system = resolveMinigame()
    if system == "none" then return "success" end

    if system == "vbrp-lockpick" then
        local result = runLockpick(difficulty)
        if result == "success" then return "success" end
        if result == nil then return gradeFail(difficulty) end
        -- unavailable: fall through to the old ox_lib method
    end

    if runOxSkillCheck(difficulty) == "success" then return "success" end
    return gradeFail(difficulty)
end
