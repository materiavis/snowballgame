--!strict
-- Per-server event schedule (concept 7.11, ADR 0019). Pure: times are passed in, so tests drive
-- it with a fake clock. Every kind runs on its own fixed cadence from the server's start: the
-- first start is one interval after `startedAt` of `new`, then every interval. A start while the same
-- kind is running extends it to the later end. Extra starts (the purchased Fresh Snow, 9.3)
-- never move the regular cadence.
--
-- `scale` (Studio only, EventTimeScale) multiplies every interval, duration and announce lead.

export type Spec = {
	interval: number, -- seconds between regular starts
	duration: number, -- seconds an event runs
	announce: number, -- seconds before a regular start the announcement goes out (0: none)
}

export type Event = {
	kind: string,
	what: "Announce" | "Started" | "Extended" | "Ended",
	at: number,
	endsAt: number?,
	nextAt: number?,
	-- Announce: seconds until the start; Started/Extended: the buyer of an extra start, if any.
	seconds: number?,
	buyer: string?,
	extra: boolean?,
}

export type TrackState = {
	nextAt: number,
	endsAt: number, -- 0 while not running
	buyer: string?, -- display name of the buyer of the running extra start
	starts: number,
	lastStartedAt: number?,
	lastEndedAt: number?,
}

export type Schedule = {
	step: (now: number) -> { Event },
	startExtra: (kind: string, now: number, buyer: string?) -> Event?,
	startIn: (kind: string, now: number, seconds: number) -> boolean,
	endNow: (kind: string, now: number) -> Event?,
	setScale: (now: number, scale: number) -> (),
	scale: () -> number,
	isActive: (kind: string, now: number) -> boolean,
	track: (kind: string) -> TrackState?,
	nextEvent: () -> (string, number),
	kinds: () -> { string },
	scaledInterval: (kind: string) -> number?,
}

type Track = TrackState & {
	spec: Spec,
	announcedFor: number?,
}

local EventSchedule = {}

-- `kinds` is the display order; `specs` has one Spec per kind.
function EventSchedule.new(kinds: { string }, specs: { [string]: Spec }, startedAt: number): Schedule
	local tracks: { [string]: Track } = {}
	local timeScale = 1
	for _, kind in kinds do
		local spec = specs[kind]
		assert(spec ~= nil, `EventSchedule: no spec for {kind}`)
		assert(spec.interval > 0 and spec.duration > 0 and spec.announce >= 0, `EventSchedule: bad spec for {kind}`)
		tracks[kind] = {
			spec = spec,
			nextAt = startedAt + spec.interval,
			endsAt = 0,
			buyer = nil,
			starts = 0,
			lastStartedAt = nil,
			lastEndedAt = nil,
			announcedFor = nil,
		}
	end

	local function start(kind: string, track: Track, now: number, buyer: string?, extra: boolean): Event
		local endsAt = now + track.spec.duration * timeScale
		local running = track.endsAt > now
		track.starts += 1
		track.lastStartedAt = now
		if buyer ~= nil then
			track.buyer = buyer
		end
		if running then
			track.endsAt = math.max(track.endsAt, endsAt)
		else
			track.endsAt = endsAt
		end
		return {
			kind = kind,
			what = if running then "Extended" else "Started",
			at = now,
			endsAt = track.endsAt,
			nextAt = track.nextAt,
			buyer = buyer,
			extra = extra,
		}
	end

	local function step(now: number): { Event }
		local events: { Event } = {}
		for _, kind in kinds do
			local track = tracks[kind]
			-- Ending first, so an event that ends exactly at the next start starts again.
			if track.endsAt > 0 and now >= track.endsAt then
				table.insert(events, { kind = kind, what = "Ended", at = now, endsAt = track.endsAt })
				track.lastEndedAt = track.endsAt
				track.endsAt = 0
				track.buyer = nil
			end
			local lead = track.spec.announce * timeScale
			if
				lead > 0
				and track.announcedFor ~= track.nextAt
				and now < track.nextAt
				and now >= track.nextAt - lead
			then
				track.announcedFor = track.nextAt
				table.insert(events, {
					kind = kind,
					what = "Announce",
					at = now,
					nextAt = track.nextAt,
					seconds = math.ceil(track.nextAt - now),
				})
			end
			if now >= track.nextAt then
				-- A server that stalled past several starts runs one event, then keeps the cadence.
				local interval = track.spec.interval * timeScale
				while track.nextAt <= now do
					track.nextAt += interval
				end
				table.insert(events, start(kind, track, now, nil, false))
			end
		end
		return events
	end

	local function startExtra(kind: string, now: number, buyer: string?): Event?
		local track = tracks[kind]
		if track == nil then
			return nil
		end
		return start(kind, track, now, buyer, true)
	end

	-- Studio: moves the next regular start of `kind` to now + seconds; the cadence continues
	-- from there.
	local function startIn(kind: string, now: number, seconds: number): boolean
		local track = tracks[kind]
		if track == nil or seconds ~= seconds or seconds < 0 or seconds == math.huge then
			return false
		end
		track.nextAt = now + seconds
		track.announcedFor = nil
		return true
	end

	-- Studio: ends a running event now (the next step reports Ended).
	local function endNow(kind: string, now: number): Event?
		local track = tracks[kind]
		if track == nil or track.endsAt <= now then
			return nil
		end
		track.endsAt = now
		return { kind = kind, what = "Ended", at = now, endsAt = now }
	end

	-- Studio: a new scale re-plans every next start from now; running events keep their end.
	local function setScale(now: number, scale: number)
		timeScale = scale
		for _, track in tracks do
			track.nextAt = now + track.spec.interval * scale
			track.announcedFor = nil
		end
	end

	local function nextEvent(): (string, number)
		local bestKind, bestAt = kinds[1], math.huge
		for _, kind in kinds do
			local at = tracks[kind].nextAt
			if at < bestAt then
				bestKind, bestAt = kind, at
			end
		end
		return bestKind, bestAt
	end

	return table.freeze({
		step = step,
		startExtra = startExtra,
		startIn = startIn,
		endNow = endNow,
		setScale = setScale,
		scale = function(): number
			return timeScale
		end,
		isActive = function(kind: string, now: number): boolean
			local track = tracks[kind]
			return track ~= nil and track.endsAt > now
		end,
		track = function(kind: string): TrackState?
			return tracks[kind]
		end,
		nextEvent = nextEvent,
		kinds = function(): { string }
			return kinds
		end,
		scaledInterval = function(kind: string): number?
			local track = tracks[kind]
			return if track then track.spec.interval * timeScale else nil
		end,
	})
end

return table.freeze(EventSchedule)
