--!strict
-- The AC3 check of the visible track (#236 correction round 2, ADR 0024 "Playtest hooks"):
-- "where the track is visible, the ball does not grow", measured on the client only, so it needs
-- no remote (AC8). Pure, so `lune run tests` loads it. Used only for the Studio diagnostics.
--
-- The server decides growth from its own, slightly older view of the ball, then publishes the
-- size at most every PublishInterval, and the value replicates. So a SizeFraction increase the
-- client sees now was decided up to `settle` seconds earlier. It counts against AC3 only when the
-- own ball was on visible track at every sample of the `settle` seconds before it AND still is
-- at the next sample after it; every other increase counts as growth off the track.

export type Counts = {
	onTrackSamples: number, -- samples taken while settled on visible track
	grewOnTrack: number, -- increases seen while settled on visible track: AC3 wants 0
	grewOffTrack: number, -- every other increase: shows that growth was on during the run
}

export type TrackCheck = {
	-- Every client sample: whether the own ball is on visible track now.
	sample: (now: number, onVisible: boolean) -> (),
	-- The replicated SizeFraction of the own ball now (any attribute value); an increase over the
	-- last value is a growth. The first value after `new` or `reset` is only remembered.
	size: (value: any) -> (),
	-- The own ball was moved by the server (respawn, recovery, new part): start over.
	reset: () -> (),
	counts: () -> Counts,
}

local TrackCheckModule = {}

function TrackCheckModule.new(settle: number): TrackCheck
	local counts: Counts = { onTrackSamples = 0, grewOnTrack = 0, grewOffTrack = 0 }
	local visibleSince: number? = nil -- first sample of the current run on visible track
	local settled = false
	local pending = 0 -- increases seen since the last sample
	local pendingSettled = true -- every one of them arrived while settled
	local lastSize: number? = nil

	local function sample(now: number, onVisible: boolean)
		if pending > 0 then
			if pendingSettled and onVisible then
				counts.grewOnTrack += pending
			else
				counts.grewOffTrack += pending
			end
			pending, pendingSettled = 0, true
		end
		if onVisible then
			visibleSince = visibleSince or now
		else
			visibleSince = nil
		end
		local since = visibleSince
		settled = since ~= nil and now - since >= settle
		if settled then
			counts.onTrackSamples += 1
		end
	end

	local function size(value: any)
		local last = lastSize
		lastSize = if type(value) == "number" then value else nil
		if last ~= nil and type(value) == "number" and value > last then
			pending += 1
			pendingSettled = pendingSettled and settled
		end
	end

	local function reset()
		visibleSince = nil
		settled = false
		lastSize = nil
		if pending > 0 then
			pendingSettled = false
		end
	end

	return table.freeze({
		sample = sample,
		size = size,
		reset = reset,
		counts = function(): Counts
			return counts
		end,
	})
end

return table.freeze(TrackCheckModule)
