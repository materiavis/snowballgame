--!strict
-- Order and timing of the centre pop-ups (concept 10.2, #90). Pure: the clock is passed in, so
-- tests drive it by hand. A pop-up shows for `duration` seconds or its own time; pop-ups that
-- arrive meanwhile wait in order, at most `maxQueued` of them (the oldest waiting one is dropped
-- first, one marked `keep` last).
-- One message can stay behind them for as long as its owner wants (ADR 0020): it shows whenever no
-- timed pop-up does, so neither hides the other for good.

export type Options = {
	seconds: number?, -- instead of the queue's duration
	keep: boolean?, -- dropped only when nothing else is left to drop
	first: boolean?, -- goes before the waiting ones
}
export type PopupQueue<T> = {
	-- Adds a timed entry. Returns true if it shows at once.
	push: (entry: T, now: number, options: Options?) -> boolean,
	-- The message that stays, or nil to take it away.
	setMessage: (entry: T?) -> (),
	-- Takes one entry away, showing or waiting.
	remove: (entry: T, now: number) -> (),
	removeWhere: (matches: (entry: T) -> boolean, now: number) -> (),
	-- The entry showing at `now` (advancing past expired ones), or nil.
	current: (now: number) -> T?,
	-- Whether an entry shows, waits or is the message.
	has: (entry: T) -> boolean,
	-- When the showing timed entry ends, or nil if none shows.
	endsAt: () -> number?,
	waiting: () -> number,
}

type Item<T> = { entry: T, seconds: number, keep: boolean }

local PopupQueue = {}

function PopupQueue.new<T>(duration: number, maxQueued: number): PopupQueue<T>
	assert(duration > 0, "PopupQueue: duration must be positive")
	assert(maxQueued >= 0 and maxQueued % 1 == 0, "PopupQueue: maxQueued must be a whole number >= 0")

	local showing: Item<T>? = nil
	local showingEnds = 0
	local queue: { Item<T> } = {}
	local message: T? = nil

	local function start(item: Item<T>?, now: number)
		showing = item
		-- The next one gets its full time from when it actually appears.
		showingEnds = if item then now + item.seconds else 0
	end

	local function advance(now: number)
		while showing ~= nil and now >= showingEnds do
			start(table.remove(queue, 1), now)
		end
	end

	-- `first` is the entry that was just put before the others: it goes last of all.
	local function trim(first: Item<T>?)
		while #queue > maxQueued do
			local drop = if first and #queue > 1 then 2 else 1
			for index, item in queue do
				if not item.keep and item ~= first then
					drop = index
					break
				end
			end
			table.remove(queue, drop)
		end
	end

	local popups = {}

	function popups.push(entry: T, now: number, options: Options?): boolean
		advance(now)
		local given: Options = options or {}
		local seconds = given.seconds or duration
		assert(seconds > 0, "PopupQueue: seconds must be positive")
		local item: Item<T> = { entry = entry, seconds = seconds, keep = given.keep == true }
		if showing == nil then
			start(item, now)
			return true
		end
		table.insert(queue, if given.first then 1 else #queue + 1, item)
		trim(if given.first then item else nil)
		return false
	end

	function popups.setMessage(entry: T?)
		message = entry
	end

	function popups.removeWhere(matches: (entry: T) -> boolean, now: number)
		for index = #queue, 1, -1 do
			if matches(queue[index].entry) then
				table.remove(queue, index)
			end
		end
		if showing and matches(showing.entry) then
			start(table.remove(queue, 1), now)
		end
	end

	function popups.remove(entry: T, now: number)
		popups.removeWhere(function(other: T)
			return other == entry
		end, now)
	end

	function popups.current(now: number): T?
		advance(now)
		return if showing then showing.entry else message
	end

	function popups.has(entry: T): boolean
		if entry == message or (showing ~= nil and showing.entry == entry) then
			return true
		end
		for _, item in queue do
			if item.entry == entry then
				return true
			end
		end
		return false
	end

	function popups.endsAt(): number?
		return if showing ~= nil then showingEnds else nil
	end

	function popups.waiting(): number
		return #queue
	end

	return table.freeze(popups) :: any
end

return table.freeze(PopupQueue)
