--!strict
-- TrackCheck (#236 correction round 2, F4, ADR 0024 "Playtest hooks" step 3): the AC3 counter
-- BallTrailGrewOnTrack counts only growth the server decided while the ball was on visible track,
-- also with the server's view, its publish interval and replication running behind the client.

local T = require("../../../TestKit")
local BallConfig = require("../../../../src/shared/Config/Ball")
local TrailConfig = require("../../../../src/shared/Config/BallTrail")
local TrackGrid = require("../../../../src/shared/TrackGrid")
local TrailRules = require("../../../../src/places/simulator/client/BallTrailController/TrailRules")
local TrackPath = require("../../../../src/places/simulator/client/BallTrailController/TrackPath")
local TrackCheck = require("../../../../src/places/simulator/client/BallTrailController/TrackCheck")

local rules = TrailRules.new(TrailConfig, BallConfig)
local SETTLE = rules.checkSettleTime()
local DT = BallConfig.SampleInterval

-- Samples `onVisible` from `from` for `seconds`, one per SampleInterval; returns the next time.
local function hold(check: any, from: number, seconds: number, onVisible: boolean): number
	local now = from
	while now < from + seconds - 1e-9 do
		check.sample(now, onVisible)
		now += DT
	end
	return now
end

-- World model for the end-to-end run: the client samples every DT; the server samples the
-- position it received `lag` seconds late, at its own phase, grows on fresh snow like BallStep
-- (GrowthRules: no growth on own track), publishes the rounded size at most every
-- PublishInterval, and the client sees it `lag` seconds after that.
type Event = { at: number, value: number }

local function simulate(lag: number, phase: number, legs: { { number } }): any
	local step = 0.01 -- world clock
	local speed = BallConfig.WalkSpeed
	local path = TrackPath.new(TrackGrid.new(BallConfig :: any), TrailConfig, BallConfig, rules.isJump)
	local server = TrackGrid.new(BallConfig :: any)
	local check = TrackCheck.new(SETTLE)
	local positions: { { number } } = {} -- {time, x, z}
	local x, z, now = 1, 1, 0
	local nextClient, nextServer = 0, phase
	local serverLast: { number }? = nil
	local fraction, lastPublish, published = 0, -math.huge, 0
	local events: { Event } = {}
	check.size(0)
	for _, leg in legs do
		local dx, dz, seconds = leg[1], leg[2], leg[3]
		local stop = now + seconds
		while now < stop do
			now += step
			x += dx * speed * step
			z += dz * speed * step
			table.insert(positions, { now, x, z })
			if now >= nextServer then
				nextServer += DT
				-- The newest position that has reached the server.
				local seen: { number }? = nil
				for index = #positions, 1, -1 do
					if positions[index][1] <= now - lag then
						seen = positions[index]
						break
					end
				end
				if seen then
					local rolled = if serverLast
						then math.sqrt((seen[2] - serverLast[2]) ^ 2 + (seen[3] - serverLast[3]) ^ 2)
						else 0
					local onTrack = server.advance(seen[2], seen[3], now, rolled, true)
					if not onTrack and rolled > BallConfig.MinDistancePerSample then
						fraction += rolled * 0.001
					end
					serverLast = seen
					if now - lastPublish >= BallConfig.PublishInterval then
						lastPublish = now
						local rounded = math.round(fraction * 1000) / 1000
						if rounded ~= published then
							published = rounded
							table.insert(events, { at = now + lag, value = rounded })
						end
					end
				end
			end
			while events[1] and events[1].at <= now do
				check.size(table.remove(events, 1).value)
			end
			if now >= nextClient then
				nextClient += DT
				path.sample({
					x = x,
					y = 0,
					z = z,
					nx = 0,
					ny = 1,
					nz = 0,
					now = now,
					onSnow = true,
					draw = true,
					width = 1,
				})
				check.sample(now, path.onVisibleTrack(now))
			end
		end
	end
	return check.counts()
end

return T.suite("Simulator TrackCheck (#236 F4)", function(test)
	test("the settle time covers two server samples, the publish interval and the lag allowance", function()
		T.near(
			SETTLE,
			BallConfig.SampleInterval * 2 + BallConfig.PublishInterval + TrailConfig.TrackCheckLagAllowance,
			1e-9
		)
		T.isTrue(SETTLE >= 0.5 and SETTLE <= 1, `{SETTLE} s`)
	end)

	test("growth while settled on visible track, and still on it after, counts against AC3", function()
		local check = TrackCheck.new(SETTLE)
		check.size(0.2)
		local now = hold(check, 0, SETTLE + 0.3, true)
		T.isTrue(check.counts().onTrackSamples >= 2, "settled samples counted")
		check.size(0.21)
		check.sample(now, true)
		T.equal(check.counts().grewOnTrack, 1)
		T.equal(check.counts().grewOffTrack, 0)
	end)

	test("growth soon after reaching the track is the server's lag, not a violation", function()
		local check = TrackCheck.new(SETTLE)
		check.size(0.2)
		local now = hold(check, 0, 1, false)
		now = hold(check, now, SETTLE - 0.15, true)
		check.size(0.21)
		check.sample(now, true)
		T.equal(check.counts().grewOnTrack, 0)
		T.equal(check.counts().grewOffTrack, 1)
	end)

	test("growth when the ball has just left the track counts off track", function()
		local check = TrackCheck.new(SETTLE)
		check.size(0.2)
		local now = hold(check, 0, SETTLE + 0.5, true)
		check.size(0.21)
		check.sample(now, false)
		T.equal(check.counts().grewOnTrack, 0)
		T.equal(check.counts().grewOffTrack, 1)
	end)

	test("shrinking, a sale and the first value after a server move are no growth", function()
		local check = TrackCheck.new(SETTLE)
		check.size(0.5)
		local now = hold(check, 0, SETTLE + 0.5, true)
		check.size(0.4) -- a collision
		check.size(0) -- a sale
		check.reset() -- the server moved the ball
		check.size(0.3) -- e.g. a Studio size switch right after
		check.sample(now, true)
		T.equal(check.counts().grewOnTrack + check.counts().grewOffTrack, 0)
		check.size(0.31)
		check.sample(now + DT, true)
		T.equal(check.counts().grewOffTrack, 1, "not settled since the move")
	end)

	test("AC3 end to end: out and back on the same line, with lag, never counts growth on track", function()
		for _, case in { { 0.02, 0 }, { 0.1, 0.05 }, { 0.15, 0.03 } } do
			local lag, phase = case[1], case[2]
			-- 40 studs along -Z (fresh snow), turn, 40 studs back along +Z over the own track.
			local counts = simulate(lag, phase, { { 0, -1, 2.5 }, { 0, 1, 2.5 } })
			T.equal(counts.grewOnTrack, 0, `lag {lag}: growth counted on visible track`)
			T.isTrue(counts.grewOffTrack >= 3, `lag {lag}: growth on the way out ({counts.grewOffTrack})`)
			T.isTrue(counts.onTrackSamples >= 10, `lag {lag}: on track for {counts.onTrackSamples} samples`)
		end
	end)
end)
