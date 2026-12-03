--!strict
-- Per-server event schedule (#46, concept 7.11, ADR 0019): Fresh Snow every 15 minutes for 2
-- minutes, announced 10 s ahead; Golden Snow every hour for 1 minute; overlap; the purchased
-- extra Fresh Snow; the Studio time scale and switches. Values from the real Config.Events.

local T = require("../../../TestKit")
local Events = require("../../../../src/shared/Config/Events")
local EventSchedule = require("../../../../src/places/simulator/server/EventService/EventSchedule")
local EventSwitches = require("../../../../src/places/simulator/server/EventService/EventSwitches")

local START = 1000

local function specs(): { [string]: EventSchedule.Spec }
	return {
		FreshSnow = {
			interval = Events.FreshSnowInterval,
			duration = Events.FreshSnowDuration,
			announce = Events.FreshSnowAnnounce,
		},
		GoldenSnow = { interval = Events.GoldenSnowInterval, duration = Events.GoldenSnowDuration, announce = 0 },
	}
end

local function new(): EventSchedule.Schedule
	return EventSchedule.new(Events.Kinds, specs(), START)
end

-- Steps from `from` to `to` every `dt` seconds and returns every event.
local function run(schedule: EventSchedule.Schedule, from: number, to: number, dt: number): { EventSchedule.Event }
	local all = {}
	local at = from
	while at <= to + 1e-9 do
		for _, event in schedule.step(at) do
			table.insert(all, event)
		end
		at += dt
	end
	return all
end

local function only(events: { EventSchedule.Event }, kind: string, what: string): { EventSchedule.Event }
	local list = {}
	for _, event in events do
		if event.kind == kind and event.what == what then
			table.insert(list, event)
		end
	end
	return list
end

return T.suite("EventService.EventSchedule (#46, ADR 0019)", function(test)
	test("Config: the 7.11 start values are unchanged", function()
		T.equal(Events.FreshSnowInterval, 900)
		T.equal(Events.FreshSnowDuration, 120)
		T.equal(Events.FreshSnowAnnounce, 10)
		T.equal(Events.FreshSnowGrowthMultiplier, 2)
		T.equal(Events.GoldenSnowInterval, 3600)
		T.equal(Events.GoldenSnowDuration, 60)
	end)

	test("AC1: Fresh Snow starts every 15 minutes and lasts 2 minutes", function()
		local schedule = new()
		local events = run(schedule, START, START + 4 * 900 + 200, 0.25)
		local starts = only(events, "FreshSnow", "Started")
		local ends = only(events, "FreshSnow", "Ended")
		T.equal(#starts, 4)
		T.equal(#ends, 4)
		for index, event in starts do
			T.near(event.at, START + index * 900, 0.25 + 1e-9, `start {index}`)
			T.near(ends[index].at - event.at, 120, 0.25 + 1e-9, `duration {index}`)
		end
	end)

	test("AC1: active exactly between start and end", function()
		local schedule = new()
		schedule.step(START + 899)
		T.equal(schedule.isActive("FreshSnow", START + 899), false)
		schedule.step(START + 900)
		T.equal(schedule.isActive("FreshSnow", START + 900), true)
		T.equal(schedule.isActive("FreshSnow", START + 1019.9), true)
		-- No step needed: the end time decides, so the effect stops exactly at 2 minutes.
		T.equal(schedule.isActive("FreshSnow", START + 1020), false)
	end)

	test("Fresh Snow is announced once, 10 s ahead; Golden Snow is not announced", function()
		local schedule = new()
		local events = run(schedule, START, START + 3700, 0.25)
		local announces = only(events, "FreshSnow", "Announce")
		T.equal(#announces, 4)
		for index, event in announces do
			T.near(event.at, START + index * 900 - 10, 1e-9)
			T.equal(event.seconds, 10)
		end
		T.equal(#only(events, "GoldenSnow", "Announce"), 0)
	end)

	test("Golden Snow: once per hour for 1 minute", function()
		local schedule = new()
		local events = run(schedule, START, START + 2 * 3600 + 100, 0.5)
		local starts = only(events, "GoldenSnow", "Started")
		T.equal(#starts, 2)
		T.near(starts[1].at, START + 3600, 0.5 + 1e-9)
		T.near(starts[2].at, START + 7200, 0.5 + 1e-9)
		local ends = only(events, "GoldenSnow", "Ended")
		T.near(ends[1].at - starts[1].at, 60, 0.5 + 1e-9)
	end)

	test("overlap: at the hour both run, each with its own end", function()
		local schedule = new()
		run(schedule, START, START + 3600, 0.25)
		T.equal(schedule.isActive("FreshSnow", START + 3630), true)
		T.equal(schedule.isActive("GoldenSnow", START + 3630), true)
		T.equal(schedule.isActive("GoldenSnow", START + 3660), false)
		T.equal(schedule.isActive("FreshSnow", START + 3719), true)
	end)

	test("extra Fresh Snow: starts now, names the buyer, never moves the cadence", function()
		local schedule = new()
		schedule.step(START + 100)
		local event = schedule.startExtra("FreshSnow", START + 100, "Buyer") :: EventSchedule.Event
		T.equal(event.what, "Started")
		T.equal(event.extra, true)
		T.equal(schedule.isActive("FreshSnow", START + 219), true)
		T.equal((schedule.track("FreshSnow") :: EventSchedule.TrackState).buyer, "Buyer")
		T.equal((schedule.track("FreshSnow") :: EventSchedule.TrackState).nextAt, START + 900)
		local events = run(schedule, START + 100, START + 1000, 0.25)
		T.equal(#only(events, "FreshSnow", "Ended"), 1)
		T.equal((schedule.track("FreshSnow") :: EventSchedule.TrackState).buyer, nil)
		local starts = only(events, "FreshSnow", "Started")
		T.equal(#starts, 1)
		T.near(starts[1].at, START + 900, 0.25 + 1e-9)
	end)

	test("extra during a running Fresh Snow extends to the later end", function()
		local schedule = new()
		schedule.step(START + 900)
		local event = schedule.startExtra("FreshSnow", START + 960, "Buyer") :: EventSchedule.Event
		T.equal(event.what, "Extended")
		T.equal(event.endsAt, START + 960 + 120)
		-- A regular start during an extra one also extends, never shortens.
		local s2 = new()
		s2.startExtra("FreshSnow", START + 850, "Buyer")
		s2.step(START + 900)
		T.equal((s2.track("FreshSnow") :: EventSchedule.TrackState).endsAt, START + 1020)
		T.equal((s2.track("FreshSnow") :: EventSchedule.TrackState).nextAt, START + 1800)
	end)

	test("a stalled server runs one event and keeps the cadence", function()
		local schedule = new()
		local events = schedule.step(START + 2750)
		T.equal(#only(events, "FreshSnow", "Started"), 1)
		T.equal((schedule.track("FreshSnow") :: EventSchedule.TrackState).nextAt, START + 3600)
	end)

	test("nextEvent: the earliest next start, Fresh Snow first on a tie", function()
		local schedule = new()
		local kind, at = schedule.nextEvent()
		T.equal(kind, "FreshSnow")
		T.equal(at, START + 900)
		run(schedule, START, START + 2700, 1)
		kind, at = schedule.nextEvent()
		T.equal(kind, "FreshSnow")
		T.equal(at, START + 3600)
	end)

	test("Studio: time scale re-plans from now; startIn and endNow", function()
		local schedule = new()
		schedule.setScale(START, 0.1)
		T.equal((schedule.track("FreshSnow") :: EventSchedule.TrackState).nextAt, START + 90)
		local events = run(schedule, START, START + 200, 0.25)
		local starts = only(events, "FreshSnow", "Started")
		T.equal(#starts, 2)
		T.near(only(events, "FreshSnow", "Ended")[1].at - starts[1].at, 12, 0.25 + 1e-9)
		T.near(only(events, "FreshSnow", "Announce")[1].at, START + 89, 1e-9)

		local s2 = new()
		T.equal(s2.startIn("GoldenSnow", START, 5), true)
		T.equal(s2.startIn("GoldenSnow", START, 0 / 0), false)
		T.equal(#only(s2.step(START + 5), "GoldenSnow", "Started"), 1)
		T.equal((s2.track("GoldenSnow") :: EventSchedule.TrackState).nextAt, START + 3605)
		T.equal(s2.endNow("GoldenSnow", START + 10) ~= nil, true)
		T.equal(s2.isActive("GoldenSnow", START + 10), false)
		T.equal(#only(s2.step(START + 10.25), "GoldenSnow", "Ended"), 1)
		T.equal(s2.endNow("GoldenSnow", START + 11), nil)
	end)

	test("switch parsers refuse bad text", function()
		local kind, seconds = EventSwitches.parseStartIn("FreshSnow 12", Events.Kinds, 3600)
		T.equal(kind, "FreshSnow")
		T.equal(seconds, 12)
		for _, bad in { "", "FreshSnow", "Rain 3", "FreshSnow -1", "FreshSnow nan", "FreshSnow 9999", 5 } do
			local k = EventSwitches.parseStartIn(bad, Events.Kinds, 3600)
			T.equal(k, nil, tostring(bad))
		end
		T.equal(EventSwitches.parseKind(" GoldenSnow ", Events.Kinds), "GoldenSnow")
		T.equal(EventSwitches.parseKind("Gold", Events.Kinds), nil)
		T.equal(EventSwitches.parseScale(0.1, 0.01, 1), 0.1)
		T.equal(EventSwitches.parseScale(0, 0.01, 1), nil)
		T.equal(EventSwitches.parseScale(2, 0.01, 1), nil)
		T.equal(EventSwitches.parseScale(0 / 0, 0.01, 1), nil)
	end)
end)
