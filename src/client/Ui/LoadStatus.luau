--!strict
-- What the HUD shows for a player's DataLoadStatus (ADR 0006, owner decision on #35).
-- Pure: the status comes only from the server's player attribute and this module never
-- guesses one. Balances show only while the status is "Loaded", otherwise Text.Missing
-- ("–"): never a stale value and never 0.

local LoadStatus = {}

function LoadStatus.isLoaded(status: any): boolean
	return status == "Loaded"
end

-- The balance as a number, or nil while there is none to show (Components.CurrencyDisplay). An
-- invalid one counts as none: NumberFormat raises an error for NaN and infinity.
function LoadStatus.balance(status: any, value: any): number?
	if not LoadStatus.isLoaded(status) or type(value) ~= "number" then
		return nil
	end
	return if value == value and math.abs(value) < math.huge then value else nil
end

-- The hint text for a status, or nil for none. Unknown and missing statuses show no hint.
function LoadStatus.hint(status: any, ui: any): string?
	if type(status) ~= "string" then
		return nil
	end
	local key = ui.LoadHints[status]
	if key == nil then
		return nil
	end
	return ui.Text[key]
end

return table.freeze(LoadStatus)
