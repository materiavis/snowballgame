--!strict
-- Small display rules of the components (ADR 0020). Pure.

local DisplayMath = {}

local function isValue(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- The first value after loading appears at once; only real changes count up or down.
function DisplayMath.shouldCount(from: number?, to: number?): boolean
	return isValue(from) and isValue(to) and from ~= to
end

-- What a currency gained, or nil when it did not grow ("+X" is never shown for a first value).
function DisplayMath.gain(from: number?, to: number?): number?
	if DisplayMath.shouldCount(from, to) and (to :: number) > (from :: number) then
		return (to :: number) - (from :: number)
	end
	return nil
end

-- Whole numbers between two whole balances, never past the target.
function DisplayMath.counted(current: number, from: number, to: number): number
	local low, high = math.min(from, to), math.max(from, to)
	return math.clamp(math.floor(current), low, high)
end

-- nil or 0 hides the badge, true is a dot, numbers above `max` read "99+".
function DisplayMath.badge(value: (number | boolean)?, max: number): (boolean, string)
	if value == true then
		return true, ""
	end
	if type(value) ~= "number" or not isValue(value) or value < 1 then
		return false, ""
	end
	return true, if value > max then `{max}+` else string.format("%.0f", math.floor(value))
end

return table.freeze(DisplayMath)
