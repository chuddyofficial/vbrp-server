Finance = {}

local function round(n)
    return math.floor(n + 0.5)
end

--- Whether a down payment percentage is one of the configured options.
---@param percent number
---@return boolean
function Finance.IsDownAllowed(percent)
    for _, option in ipairs(Config.Finance.DownPaymentOptions) do
        if option == percent then return true end
    end
    return false
end

--- Works out what a financed purchase costs. The client uses this to show the quote and the server uses the same
--- function to charge, so what the player confirms is what is billed.
---@param price number whole dollars
---@param termIndex number index into Config.Finance.Terms
---@param downPercent number one of Config.Finance.DownPaymentOptions
---@return table|nil quote
function Finance.Quote(price, termIndex, downPercent)
    local term = Config.Finance.Terms[termIndex]
    if not term or type(price) ~= 'number' or price <= 0 then return nil end
    if not Finance.IsDownAllowed(downPercent) then return nil end

    local down = math.ceil(price * downPercent / 100)
    local principal = price - down
    local interest = round(principal * term.interest)
    local totalOwed = principal + interest
    local payment = math.ceil(totalOwed / term.payments)

    return {
        price = price,
        down = down,
        principal = principal,
        interest = interest,
        rate = term.interest,
        payments = term.payments,
        payment = payment,
        totalOwed = totalOwed,
        totalCost = down + totalOwed,
        intervalHours = Config.Finance.PaymentIntervalHours,
    }
end
