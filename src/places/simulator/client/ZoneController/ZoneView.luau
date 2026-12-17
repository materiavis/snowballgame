--!strict
-- What the zone UI shows (#39, concept 7.6, ADR 0014). Pure: Config.Ui.Text, the formulas and
-- the server-written attributes are passed in, so `lune run tests` checks it.
--
-- Display only. The unlocked zones come from the server's ZonesUnlocked attribute, the coins
-- from Coins, a barrier's zone and whether it can open from the server's BarrierZone and
-- BarrierCanOpen. The price is the same formula the server uses on the same zone. The server
-- decides every unlock and teleport again.

export type Set = { [number]: boolean }

export type WalkInFacts = {
	loaded: boolean, -- DataLoadStatus == "Loaded"
	unlocked: Set?, -- from ZonesUnlocked
	barrierZone: number, -- the zone the barrier ends (BarrierZone)
	canOpen: boolean, -- BarrierCanOpen
	coins: any, -- the Coins attribute
	price: number, -- Formulas.Zones.barrierPrice(barrierZone)
}

export type Row = { zone: number, name: string, here: boolean }
export type TeleportKind = "Loading" | "Error" | "Empty" | "List"
export type SignState = "Locked" | "Affordable" | "ComingSoon"
export type UnlockKind = "Open" | "Ready" | "Poor" | "Unknown"

local ZoneView = {}

-- "{zone}"-style placeholders; unknown names stay as written.
function ZoneView.fill(template: string, values: { [string]: any }): string
	return (
		string.gsub(template, "{(%a+)}", function(name: string): string?
			local value = values[name]
			return if value ~= nil then tostring(value) else nil
		end)
	)
end

function ZoneView.toSet(zones: { number }?): Set?
	if zones == nil then
		return nil
	end
	local set: Set = {}
	for _, zone in zones do
		set[zone] = true
	end
	return set
end

-- Whether this player may buy this barrier now, coins aside: loaded, the barrier can open in
-- this Place, its own zone is unlocked and the next one is not. Decides the prompt.
function ZoneView.canBuy(facts: WalkInFacts): boolean
	local unlocked = facts.unlocked
	if not facts.loaded or unlocked == nil or not facts.canOpen then
		return false
	end
	return unlocked[facts.barrierZone] == true and unlocked[facts.barrierZone + 1] ~= true
end

-- The coins as a number the server can have written, else nil.
function ZoneView.balance(coins: any): number?
	if type(coins) ~= "number" or coins ~= coins or coins < 0 or coins == math.huge then
		return nil
	end
	return coins
end

-- Walking into a barrier (or its prompt): the unlock window with enough coins, the missing
-- amount with too few, nothing for a closed, foreign or already open barrier (#39 AC2, AC7).
function ZoneView.walkIn(facts: WalkInFacts): ("Window" | "NeedMore" | "None", number?)
	if not ZoneView.canBuy(facts) then
		return "None", nil
	end
	local coins = ZoneView.balance(facts.coins)
	if coins == nil then
		return "None", nil
	end
	if coins >= facts.price then
		return "Window", nil
	end
	return "NeedMore", facts.price - coins
end

-- The sign above a barrier, or nil once this player has opened it. Only a barrier this player can
-- buy right now is "Affordable", so the sign never promises more than walking in does.
function ZoneView.barrierSign(facts: WalkInFacts): SignState?
	local unlocked = facts.unlocked
	if unlocked ~= nil and unlocked[facts.barrierZone + 1] then
		return nil
	end
	if not facts.canOpen then
		return "ComingSoon"
	end
	return if ZoneView.walkIn(facts) == "Window" then "Affordable" else "Locked"
end

-- The unlock window for `zone` while it is open: "Open" once the server has unlocked the zone,
-- "Poor" with the missing coins if they dropped, "Unknown" while there is nothing loaded.
function ZoneView.unlockState(
	loaded: boolean,
	unlocked: Set?,
	zone: number,
	coins: any,
	price: number
): (UnlockKind, number?)
	if not loaded or unlocked == nil then
		return "Unknown", nil
	end
	if unlocked[zone] then
		return "Open", nil
	end
	local balance = ZoneView.balance(coins)
	if balance == nil then
		return "Unknown", nil
	end
	if balance < price then
		return "Poor", price - balance
	end
	return "Ready", nil
end

-- The zone teleport window: one row per unlocked zone of this world, ascending (#39 AC4), or why
-- there is none. `failed` is true when the profile could not be loaded. `currentZone` is the
-- server's zone of the player.
function ZoneView.teleport(
	status: any,
	failed: boolean,
	unlockedValue: any,
	currentZone: any,
	decode: (value: any) -> { number }?,
	worldOf: (zone: number) -> number,
	worldIndex: number,
	names: { string },
	text: any
): (TeleportKind, { Row })
	if failed then
		return "Error", {}
	end
	if status ~= "Loaded" or unlockedValue == nil then
		return "Loading", {}
	end
	local rows: { Row } = {}
	for _, zone in decode(unlockedValue) or {} do
		if worldOf(zone) == worldIndex then
			table.insert(rows, {
				zone = zone,
				name = names[zone] or text.ZoneNamePlaceholder,
				here = zone == currentZone,
			})
		end
	end
	return if #rows > 0 then "List" else "Empty", rows
end

return table.freeze(ZoneView)
