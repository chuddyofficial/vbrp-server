Utils = {}

function Utils.GetBusinessById(id)
    for _, biz in ipairs(Config.Businesses) do
        if biz.id == id then return biz end
    end
    return nil
end

function Utils.GetBusinessByJob(jobName)
    for _, biz in ipairs(Config.Businesses) do
        if biz.job == jobName then return biz end
    end
    return nil
end

function Utils.GetGrades(business)
    return business.grades or Config.DefaultGrades
end

function Utils.HasPermission(gradeLevel, business, permission)
    local grades = Utils.GetGrades(business)
    local grade = grades[gradeLevel]
    if not grade then return false end
    if grade.isBoss then return true end
    for _, perm in ipairs(grade.permissions or {}) do
        if perm == permission then return true end
    end
    return false
end

function Utils.FormatMoney(amount)
    local formatted = tostring(math.floor(amount))
    local k
    while true do
        formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", '%1,%2')
        if k == 0 then break end
    end
    return "$" .. formatted
end
