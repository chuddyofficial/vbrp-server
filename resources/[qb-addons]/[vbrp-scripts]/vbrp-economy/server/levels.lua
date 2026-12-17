-- Pure level math (no natives, no framework): unit-testable with a plain Lua binary.
-- XP needed to REACH level L (cumulative) = floor(LevelBase * L ^ LevelExp); level 1 = 120 xp.
E = E or {}

local needs = {}

local function build()
    needs = {}
    for l = 1, Config.MaxLevel do
        needs[l] = math.floor(Config.LevelBase * (l ^ Config.LevelExp))
    end
end
build()

function E.XpForLevel(level)
    if type(level) ~= 'number' or level ~= level then return 0 end
    level = math.floor(level)
    if level <= 0 then return 0 end
    if level > Config.MaxLevel then level = Config.MaxLevel end
    return needs[level]
end

-- Highest level whose requirement is <= xp (0 when below level 1). Capped at Config.MaxLevel.
function E.LevelForXp(xp)
    if type(xp) ~= 'number' or xp ~= xp or xp < needs[1] then return 0 end
    local lo, hi = 1, Config.MaxLevel
    while lo < hi do
        local mid = (lo + hi + 1) // 2
        if needs[mid] <= xp then lo = mid else hi = mid - 1 end
    end
    return lo
end

function E.RepTier(rep)
    local name, idx = Config.RepTiers[1].name, 1
    for i, t in ipairs(Config.RepTiers) do
        if rep >= t.min then name, idx = t.name, i end
    end
    return name, idx
end

-- { xp, level, levelXp (xp at current level), nextLevelXp (xp for next level; max level => same as max requirement), maxed }
function E.DescribeXp(xp)
    local level = E.LevelForXp(xp)
    local maxed = level >= Config.MaxLevel
    return {
        xp = xp,
        level = level,
        levelXp = E.XpForLevel(level),
        nextLevelXp = maxed and needs[Config.MaxLevel] or needs[level + 1],
        maxed = maxed,
    }
end
