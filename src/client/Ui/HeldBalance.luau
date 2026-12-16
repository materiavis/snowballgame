--!strict
-- Which balance a currency shows while amounts are still flying to it (concept 7.5, ADR 0020
-- "Pop-ups"). Pure. The server's balance already contains an amount that the player still sees in
-- the air, so exactly that amount is held back, and nothing else: a purchase or another gain shows
-- at once. The balance and the news of the amount may arrive in either order.

export type HeldBalance = {
	-- The server's balance, or nil. Returns what to show.
	set: (balance: number?) -> number?,
	-- Holds `amount` back until the returned function runs. `mayTakeBack(shown)` is asked before a
	-- gain that came just before the amount is taken back off the display.
	hold: (amount: number, mayTakeBack: (shown: number) -> boolean) -> () -> (),
	-- The last gain has finished counting up: it belongs to no amount that comes later.
	settle: () -> (),
	shown: () -> number?,
}

type Flight = { amount: number, credited: number }

local HeldBalance = {}

function HeldBalance.new(): HeldBalance
	local balance: number? = nil
	local recent = 0 -- a gain that came without an amount in the air
	local flights: { Flight } = {}

	local function heldBack(): number
		local sum = 0
		for _, flight in flights do
			sum += flight.credited
		end
		return sum
	end

	local function shown(): number?
		return if balance then balance - heldBack() else nil
	end

	-- What is in the air was spent or is gone: hide nothing of the rest.
	local function giveUp()
		for _, flight in flights do
			if flight.credited > 0 or balance == nil then
				flight.amount, flight.credited = 0, 0
			end
		end
	end

	local held: any = {}

	function held.set(nextBalance: number?): number?
		local previous = balance
		balance = nextBalance
		if nextBalance == nil then
			recent = 0
			giveUp()
		elseif previous and nextBalance > previous then
			local gain = nextBalance - previous
			for _, flight in flights do
				local part = math.min(gain, flight.amount - flight.credited)
				flight.credited += part
				gain -= part
			end
			recent += gain
		else
			recent = 0
			if nextBalance < heldBack() then
				giveUp()
			end
		end
		return shown()
	end

	function held.hold(amount: number, mayTakeBack: (shown: number) -> boolean): () -> ()
		local flight: Flight = { amount = amount, credited = 0 }
		table.insert(flights, flight)
		local back = math.min(amount, recent)
		local now = shown()
		if now and back > 0 and now - back >= 0 and mayTakeBack(now - back) then
			flight.credited = back
			recent -= back
		end
		return function()
			local index = table.find(flights, flight)
			if index then
				table.remove(flights, index)
			end
		end
	end

	function held.settle()
		recent = 0
	end

	held.shown = shown
	return table.freeze(held)
end

return table.freeze(HeldBalance)
