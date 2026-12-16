--!strict
-- What the news board shows (concept 7.1: latest update and a countdown to the next; ADR 0015,
-- 0024). Pure: texts from Config.Lobby.Display.NewsBoard, the title from Config.Lobby.News, times
-- passed in.

-- Loading: the server's date has not arrived. Soon: there is no date, or it is over.
export type State = "Loading" | "Soon" | "Countdown"
export type Lines = {
	state: State,
	last: string,
	next: string,
	-- Seconds until `next` reads differently, nil while it stays as it is.
	changesIn: number?,
}

local NewsText = {}

local ROUNDING = 1e-6

-- "2d 04:05:06", or "04:05:06" under a day. Whole seconds, rounded up so it reads 00:00:01 in
-- the last second and never shows 00:00:00 before the time is reached.
function NewsText.countdown(seconds: number): string
	local left = math.max(0, math.ceil(seconds - ROUNDING))
	local days = left // 86400
	local hours = (left % 86400) // 3600
	local minutes = (left % 3600) // 60
	local secs = left % 60
	local clock = string.format("%02d:%02d:%02d", hours, minutes, secs)
	return if days > 0 then `{days}d {clock}` else clock
end

-- `nextAt` is the Unix time of the next update as the server published it (0: no date yet).
function NewsText.lines(lastUpdate: string, nextAt: any, now: number, comingSoon: string, missing: string): Lines
	if type(nextAt) ~= "number" or nextAt ~= nextAt then
		return { state = "Loading", last = lastUpdate, next = missing }
	end
	local left = nextAt - now
	if left <= 0 or left == math.huge then
		return { state = "Soon", last = lastUpdate, next = comingSoon }
	end
	return {
		state = "Countdown",
		last = lastUpdate,
		next = NewsText.countdown(left),
		changesIn = left - (math.ceil(left - ROUNDING) - 1),
	}
end

return table.freeze(NewsText)
