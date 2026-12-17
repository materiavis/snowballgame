--!strict
-- Lobby client display rules (issue #37; ADR 0015): the portal boards and the countdown
-- (PortalText), the news board (NewsText) and the ground arrow path (ArrowPath).

local T = require("../../../TestKit")
local Economy = require("../../../helpers/Economy")
local Ui = require("../../../../src/shared/Config/Ui")
local LobbyConfig = require("../../../../src/shared/Config/Lobby") :: any
local ArrowPath = require("../../../../src/places/lobby/client/GuideArrowController/ArrowPath")
local NewsText = require("../../../../src/places/lobby/client/NewsBoardController/NewsText")
local PortalText = require("../../../../src/places/lobby/client/PortalController/PortalText")

local formatNumber = Economy.NumberFormat.number

return T.suite("Lobby display (7.1)", function(test)
	test("portal boards: mode name, state and the server's count", function()
		local function board(mode: string, count: any, at: any, closed: boolean, loaded: boolean): PortalText.Board
			return PortalText.board(mode, count, at, closed, loaded, Ui.Text, formatNumber)
		end
		local open = board("Singleplayer", 12, 1000, false, true)
		T.equal(open.title, "Singleplayer")
		T.equal(open.state, "Open")
		T.equal(open.count, "12")
		T.equal(board("Singleplayer", 1500, 1000, false, true).count, "1.5K")
		T.equal(board("Singleplayer", 0, 1000, false, true).count, "0", "a real 0")
		T.equal(board("Multiplayer", 0, 1000, true, true).state, "Closed")
		T.equal(board("Multiplayer", 0, 1000, true, false).state, "Closed", "closed for everybody wins")
		T.equal(board("Singleplayer", 12, 1000, false, false).state, "Locked")
		local early = board("Singleplayer", 0, 0, false, true)
		T.equal(early.state, "Loading", "the server writes 0 and 0 when it binds")
		T.equal(early.count, "–")
		for _, bad in { -1, 0.5, 0 / 0, math.huge, "7" } :: { any } do
			T.equal(board("Singleplayer", bad, 1000, false, true).count, "–", tostring(bad))
		end
		T.equal(board("Singleplayer", nil, nil, false, true).count, "–")
	end)

	test("countdown shows 3, 2, 1 and never 0 while it runs", function()
		T.equal(PortalText.secondsShown(103, 100), 3)
		T.equal(PortalText.secondsShown(103, 100.01), 3)
		T.equal(PortalText.secondsShown(103, 101), 2)
		T.equal(PortalText.secondsShown(103, 102.5), 1)
		T.equal(PortalText.secondsShown(103, 102.999), 1)
		T.equal(PortalText.secondsShown(103, 103), 0)
	end)

	test("status lines for Closed, Locked and Travelling only", function()
		local function text(state: any, load: string?): string?
			local status = PortalText.status(state, load or "Loaded", Ui.Text)
			return if status then status.text else nil
		end
		T.equal(text("Closed"), "Coming soon")
		T.equal(text("Locked", "Loading"), Ui.Text.StillLoading, "the one sentence for it")
		T.equal(text("Travelling"), Ui.Text.PortalTravelling)
		T.equal(text("Locked", "Failed"), nil, "the load hint says it already")
		for _, state in { "Idle", "Countdown", "WaitExit", "Busy", "Nonsense", 5, nil } :: { any } do
			T.equal(text(state), nil, tostring(state))
		end
	end)

	test("news board: latest update and a countdown to the next", function()
		T.equal(NewsText.countdown(0), "00:00:00")
		T.equal(NewsText.countdown(0.2), "00:00:01")
		T.equal(NewsText.countdown(3661), "01:01:01")
		T.equal(NewsText.countdown(2 * 86400 + 5), "2d 00:00:05")
		local function lines(at: any, now: number): NewsText.Lines
			return NewsText.lines("First Snow", at, now, "Coming soon", "–")
		end
		local counting = lines(1090, 1000)
		T.equal(counting.state, "Countdown")
		T.equal(counting.last, "First Snow")
		T.equal(counting.next, "00:01:30")
		T.near(counting.changesIn :: number, 1, 1e-9)
		T.near(lines(1090, 1000.25).changesIn :: number, 0.75, 1e-9, "at the next whole second")
		for _, at in { 0, 999, 1000 } do
			T.equal(lines(at, 1000).next, "Coming soon", "no date yet, or it is over")
			T.equal(lines(at, 1000).changesIn, nil, "nothing to count")
		end
		T.equal(lines(nil, 1000).state, "Loading")
		T.equal(lines(nil, 1000).next, "–")
	end)

	test("news: the public name of the latest update", function()
		T.equal(LobbyConfig.News.LastUpdate, "First Snow")
	end)

	test("arrow: chevrons between spawn and portal, facing the portal", function()
		local chevrons = ArrowPath.chevrons(0, 0, 0, -45, 6, 5)
		T.isTrue(#chevrons >= 5, `got {#chevrons}`)
		T.near(chevrons[1].z, -5, 1e-9, "starts after the gap")
		T.isTrue(chevrons[#chevrons].z >= -40 - 1e-9, "stops before the portal")
		for _, chevron in chevrons do
			-- CFrame.Angles(0, yaw, 0).LookVector = (-sin yaw, 0, -cos yaw) must point at -z.
			T.near(-math.sin(chevron.yaw), 0, 1e-9)
			T.near(-math.cos(chevron.yaw), -1, 1e-9)
		end
		local left = ArrowPath.chevrons(0, 0, -14, -45, 6, 5)[1]
		local length = math.sqrt(14 * 14 + 45 * 45)
		T.near(-math.sin(left.yaw), -14 / length, 1e-9, "turned towards the left portal")
		T.equal(#ArrowPath.chevrons(0, 0, 0, -8, 6, 5), 0, "too short for the gaps")
		T.equal(#ArrowPath.chevrons(0, 0, 0, -45, 0, 5), 0, "bad spacing")
	end)

	test("every Lobby text key exists", function()
		for _, key in
			{
				"PortalSingleplayer",
				"PortalMultiplayer",
				"PortalClosed",
				"StillLoading",
				"Missing",
				"PortalTravelling",
				"GroupChestAction",
				"GroupChestObject",
				"NewsTitle",
				"VipCornerSign",
			}
		do
			T.equal(type((Ui.Text :: any)[key]), "string", key)
		end
	end)
end)
