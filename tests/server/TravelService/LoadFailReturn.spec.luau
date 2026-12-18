--!strict
-- Load failure outside the Lobby (ADR 0003, ADR 0011, ADR 0029, issue #262): with a published
-- Lobby and in the Studio stub the player is sent back to the Lobby as before; on a live server
-- without a published Lobby (World 1 is the start place) no message names the Lobby, no
-- teleport is attempted and DataService keeps retrying the load.

local T = require("../../TestKit")
local TH = require("./TravelHarness")

local USER = TH.USER
local Config = TH.Config

-- Feeds every DataCore status change to LoadFailReturn, like TravelService does live. After
-- `failLoads` failed loads the store works again, so DataCore's next retry (after its own
-- LoadRetryInterval wait) loads the profile.
local function wire(h: any, failLoads: number): () -> number
	local failed = 0
	h.server.core.subscribe(function(event)
		if event.kind == "Status" then
			if event.status == "Failed" then
				failed += 1
				if failed >= failLoads then
					h.failLoad = false
				end
			end
			h.loadFail.onLoadStatus(event.userId, event.status)
		end
	end)
	return function()
		return failed
	end
end

local function noLobbyText(h: any)
	for _, key in TH.noticeKeys(h) do
		local text = Config.Messages[key]
		T.equal(type(text), "string", `Messages.{key}`)
		T.isTrue(string.find(text, "Lobby", 1, true) == nil, `{key} does not mention the Lobby: {text}`)
	end
end

local function stubLines(h: any): { string }
	local out = {}
	for _, line in h.printed do
		if string.find(line, "STUB teleport", 1, true) then
			table.insert(out, line)
		end
	end
	return out
end

return T.suite("TravelService load failure return (#262)", function(test)
	test("AC2 live, Lobby unpublished: retry message once per round, no teleport, the load keeps going", function()
		local h = TH.new({ role = "Simulator", worldIndex = 1, noLoad = true, loadFault = true }) -- Places: all 0
		T.equal(h.destinations.resolve("LoadFailReturn", nil).placeId, 0, "Config.Places.Lobby is unpublished")
		local rounds = 3
		local failed = wire(h, rounds * Config.LoadFailuresBeforeLobby)

		T.equal(h.server.core.load(USER), "Loaded", "DataService kept retrying until the load worked")
		T.equal(failed(), rounds * Config.LoadFailuresBeforeLobby)
		T.equal(#h.calls, 0, "no teleport attempted")
		local keys = TH.noticeKeys(h)
		T.equal(TH.count(keys, "LoadFailedReturn"), 0, "never promises the Lobby")
		T.equal(TH.count(keys, "LoadFailedRetry"), rounds, "once per round, not on every failure")
		T.equal(#keys, rounds, "no other message")
		noLobbyText(h)
		T.equal(TH.count(h.waits, Config.LoadFailReturnDelay), 0, "no return countdown")
		T.isTrue(TH.logged(h.logs, "LoadFailReturn for P1001 skipped: Lobby is not published"))
		local refused = 0
		for _, event in h.events do
			T.isTrue(event.state ~= "Returning", "never Returning")
			if event.intent == "LoadFailReturn" and event.state == "Refused" then
				refused += 1
			end
		end
		T.equal(refused, rounds)
		T.isTrue(not h.travel.isBusy(USER), "the busy flag is released")
		T.equal(TH.stored(h).lockServer, "A", "the player plays on with the loaded profile")
	end)

	test("AC2 live Arena, Lobby unpublished: same retry message, no teleport", function()
		local h = TH.new({ role = "Arena", noLoad = true })
		for _ = 1, Config.LoadFailuresBeforeLobby * 2 + 1 do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		T.equal(#h.calls, 0)
		T.equal(TH.count(TH.noticeKeys(h), "LoadFailedRetry"), 2)
		T.equal(#h.notices, 2)
		noLobbyText(h)
	end)

	test("AC2 a loaded status starts the count over", function()
		local h = TH.new({ role = "Simulator", worldIndex = 1, noLoad = true })
		for _ = 1, Config.LoadFailuresBeforeLobby - 1 do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		h.loadFail.onLoadStatus(USER, "Loaded")
		for _ = 1, Config.LoadFailuresBeforeLobby - 1 do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		T.equal(#h.notices, 0)
		h.loadFail.onLoadStatus(USER, "Failed")
		T.equal(TH.noticeKeys(h)[1], "LoadFailedRetry")
	end)

	test("AC3 live, Lobby published: message, delay, then the teleport to the Lobby as before", function()
		local h = TH.new({ role = "Simulator", worldIndex = 1, places = TH.PUBLISHED, noLoad = true })
		local order: { string } = {}
		h.onWait = function(seconds)
			if seconds == Config.LoadFailReturnDelay then
				table.insert(order, `wait:{#h.notices}`)
			end
		end
		h.onTeleport = function()
			table.insert(order, "teleport")
		end
		for _ = 1, Config.LoadFailuresBeforeLobby do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		T.equal(TH.noticeKeys(h)[1], "LoadFailedReturn")
		T.equal(TH.count(TH.noticeKeys(h), "LoadFailedRetry"), 0)
		T.equal(#h.calls, 1)
		T.equal(h.calls[1].dest.role, "Lobby")
		T.equal(h.calls[1].dest.placeId, TH.PUBLISHED.Lobby)
		T.equal(h.calls[1].info.intent, "LoadFailReturn")
		T.equal(h.calls[1].target.server, "Public")
		T.equal(table.concat(order, ","), "wait:1,teleport", "message, delay, then the teleport")
		local states: { string } = {}
		for _, event in h.events do
			table.insert(states, event.state)
		end
		T.equal(table.concat(states, ","), "Returning,Done")
	end)

	test("AC3 Studio stub (PlaceId 0 allowed): Lobby message and stub teleport as before", function()
		local h = TH.new({ role = "Simulator", worldIndex = 1, stub = true, noLoad = true })
		for _ = 1, Config.LoadFailuresBeforeLobby do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		T.equal(TH.noticeKeys(h)[1], "LoadFailedReturn")
		T.equal(#h.notices, 1)
		T.equal(TH.count(h.waits, Config.LoadFailReturnDelay), 1)
		local lines = stubLines(h)
		T.equal(#lines, 1)
		for _, needle in { "intent=LoadFailReturn", "from=Simulator", "to=Lobby", "placeId=0", "-> ok" } do
			T.isTrue(string.find(lines[1], needle, 1, true) ~= nil, `"{needle}" in: {lines[1]}`)
		end
		-- After a stub "success" the player is still here: wait for a load or a rejoin, as before.
		for _ = 1, Config.LoadFailuresBeforeLobby do
			h.loadFail.onLoadStatus(USER, "Failed")
		end
		T.equal(#h.notices, 1)
		T.equal(#stubLines(h), 1)
	end)
end)
