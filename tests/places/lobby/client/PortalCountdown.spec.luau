--!strict
-- The portal countdown and the status line (#198, ADR 0024): where the ring stands on every screen,
-- what it does in three seconds, and that nothing runs per frame.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local Layout = require("../../../../src/client/Ui/Layout")
local CountdownPlace = require("../../../../src/places/lobby/client/PortalController/CountdownPlace")
local LobbySignSetup = require("./LobbySignSetup")
local Lobby = require("../../../../src/shared/Config/Lobby") :: any
local PopupUi = require("../../../../src/shared/Config/PopupUi") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any

type Rect = Layout.Rect
type Size = LobbySignSetup.Size

local HEIGHTS = { Ui.Popup.LineHeight, PopupUi.Shape.RarityHeight }
local LOW: Size = { width = 568, height = 262, touch = true }
local SWEEP: { Size } = {}
for _, s in { { 568, 262 }, { 568, 320 }, { 592, 360 }, { 640, 302 }, { 375, 609 }, { 390, 788 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = true })
end
for _, s in { { 800, 540 }, { 1280, 570 }, { 1366, 700 }, { 1920, 1080 }, { 2560, 1440 }, { 3440, 1440 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = false })
end
for width = 640, 1366, 11 do
	for height = 302, math.min(800, math.floor(width * 0.75)), 7 do
		table.insert(SWEEP, { width = width, height = height, touch = true })
	end
end

local function find(s: Size): CountdownPlace.Place
	return CountdownPlace.find(s, Ui, Lobby.Display.Countdown, HEIGHTS, Layout)
end

local function name(s: Size): string
	return `{s.width}x{s.height}`
end

local function start(s: Size, attributes: { [string]: any }?): LobbySignSetup.Setup
	return LobbySignSetup.start(s, attributes)
end

-- The order in which PortalService writes.
local function enter(setup: LobbySignSetup.Setup, state: string, mode: string, seconds: number?)
	setup.set("PortalState", state)
	setup.set("PortalCurrent", mode)
	setup.set("PortalCountdownEnds", if seconds then setup.now() + seconds else 0)
	setup.layout()
end

return T.suite("Portal countdown (#198)", function(test)
	test("the ring meets no HUD part, reserved button, clear zone or pop-up on any screen", function()
		for _, s in SWEEP do
			local place, hud = find(s), Layout.lobbyHud(s, Ui)
			local r = place.rect
			local label = name(s)
			T.isTrue(r.x >= 0 and r.y >= 0 and r.x + r.width <= s.width and r.y + r.height <= s.height, label)
			T.isTrue(r.width >= Layout.px(Lobby.Display.Countdown.MinSize, hud.scale), `{label}: {r.width} px`)
			local others = Layout.zoneList(Layout.zones(s, Ui))
			local avoid: { Rect } = table.clone(hud.taken)
			table.insert(avoid, hud.hint)
			for _, part in avoid do
				table.insert(others, part)
			end
			for _, part in hud.reserved.menuButtons do
				table.insert(others, part)
			end
			for index, part in others do
				T.isTrue(not Layout.overlaps(r, part), `{label} meets part {index}`)
			end
			-- Above the ball zone the pop-ups give way, beside it the ring does.
			if place.abovePlayer then
				table.insert(avoid, r)
			end
			for _, height in HEIGHTS do
				local popup = Layout.popup(s, Ui, avoid, false, height).rect
				T.isTrue(not Layout.overlaps(r, popup), `{label} meets a pop-up of {height}`)
			end
		end
	end)

	test("it stands above the ball zone, or beside it on phones on their side, and is never small", function()
		for _, s in SWEEP do
			T.isTrue(find(s).rect.width >= 80, `{name(s)}: {find(s).rect.width} px`)
		end
		for _, s in { { 568, 262 }, { 592, 360 }, { 640, 302 }, { 667, 317 }, { 740, 360 }, { 844, 390 }, { 932, 430 } } do
			local place = find({ width = s[1], height = s[2], touch = true })
			T.equal(place.abovePlayer, false, `{s[1]}x{s[2]}`)
			T.equal(place.rect.width, Layout.px(Lobby.Display.Countdown.Size, place.scale), "full size")
		end
		for _, s in { LobbySignSetup.DESKTOP, { width = 390, height = 788, touch = true } :: Size } do
			T.equal(find(s).abovePlayer, true, name(s))
		end
	end)

	test("3, 2, 1 with two tweens and three texts, and no work in between", function()
		for _, s in { LobbySignSetup.PHONE, LOW, LobbySignSetup.DESKTOP } do
			local setup = start(s)
			local ring = setup.gui("PortalCountdown").Ring
			T.equal(ring.Visible, false, "hidden at first")
			enter(setup, "Countdown", "Singleplayer", 3)
			T.equal(ring.Visible, true)
			T.equal(ring.Seconds.Text, "3")
			T.equal(ring.Seconds.AutoLocalize, false)
			local tweens = setup.h.tweens()
			T.equal(#tweens, 1, "the left half turns first")
			T.near(tweens[1].Info.Time, 1.5, 1e-9)
			T.equal(tweens[1].Info.EasingStyle, setup.h.Enum.EasingStyle.Linear)
			setup.advance(0.99)
			T.equal(ring.Seconds.Text, "3")
			setup.advance(0.02)
			T.equal(ring.Seconds.Text, "2")
			setup.h.finishTweens()
			tweens = setup.h.tweens()
			T.equal(#tweens, 1, "then the right one")
			T.near(tweens[1].Info.Time, 1.5, 1e-9)
			setup.advance(1)
			T.equal(ring.Seconds.Text, "1")
			setup.advance(1.5)
			T.equal(ring.Seconds.Text, "1", "never 0; the server says what comes next")
			T.isTrue(LobbySignSetup.drawn(setup.h, ring.Seconds) >= 40, "readable number")
			enter(setup, "Travelling", "Singleplayer")
			T.equal(ring.Visible, false)
			for _, tween in setup.h.tweens() do
				T.isTrue(tween.Instance.ClassName ~= "UIGradient", "no ring tween left")
			end
		end
	end)

	test("walking out stops it, and walking in again starts from 3", function()
		local setup = start(LobbySignSetup.PHONE)
		local ring = setup.gui("PortalCountdown").Ring
		enter(setup, "Countdown", "Singleplayer", 3)
		setup.advance(1.2)
		enter(setup, "Idle", "")
		T.equal(ring.Visible, false)
		T.equal(#setup.h.tweens(), 0)
		-- The state arrives before the new end, while the old one is still there.
		setup.set("PortalCountdownEnds", setup.now() - 1)
		setup.set("PortalState", "Countdown")
		T.equal(ring.Visible, false, "an end that is over belongs to the last countdown")
		setup.set("PortalCountdownEnds", setup.now() + 3)
		T.equal(ring.Visible, true)
		T.equal(ring.Seconds.Text, "3")
		setup.advance(0.9)
		T.equal(ring.Seconds.Text, "3", "no timer of the first countdown left")
	end)

	test("late news from the server starts the ring part way, and never at 4", function()
		local setup = start(LobbySignSetup.PHONE)
		local ring = setup.gui("PortalCountdown").Ring
		enter(setup, "Countdown", "Singleplayer", 1.2)
		T.equal(ring.Seconds.Text, "2")
		T.near(setup.h.tweens()[1].Info.Time, 1.2, 1e-9, "only the right half is left")
		enter(setup, "Idle", "")
		enter(setup, "Countdown", "Singleplayer", 3.05)
		T.equal(ring.Seconds.Text, "3", "a clock that is a little off")
	end)

	test("pop-ups keep off the ring while it runs", function()
		for _, s in
			{ LOW, LobbySignSetup.PHONE, LobbySignSetup.DESKTOP, { width = 390, height = 788, touch = true } :: Size }
		do
			local setup = start(s)
			enter(setup, "Countdown", "Singleplayer", 3)
			setup.popup.show("GroupChestOpened", { 500, 100 })
			setup.layout()
			local popup = setup.gui("LobbyHud").Popup
			T.equal(popup.Visible, true, name(s))
			local ringRect = { setup.h.rect(setup.gui("PortalCountdown").Ring) }
			T.isTrue(not LobbySignSetup.overlaps(ringRect, { setup.h.rect(popup) }), name(s))
			local _, during = setup.h.rect(popup)
			enter(setup, "Idle", "")
			setup.layout()
			local _, after = setup.h.rect(popup)
			T.isTrue(after <= during, `{name(s)}: back in its place`)
			T.equal(after < during, find(s).abovePlayer, `{name(s)}: it only moves for a ring above the player`)
		end
	end)

	test("one sentence at a time says that the progress is missing", function()
		local setup = start(LobbySignSetup.PHONE, { DataLoadStatus = "Loading" })
		local hud = setup.gui("LobbyHud")
		enter(setup, "Locked", "Singleplayer")
		for _, status in { "Loading", "Failed", "Loading" } do
			setup.set("DataLoadStatus", status)
			for _ = 1, 3 do
				setup.h.finishTweens()
				T.equal(hud.LoadHint.Visible, status == "Failed", `{status}: hint`)
				T.equal(hud.Popup.Visible, status == "Loading", `{status}: status`)
				setup.advance(10)
			end
		end
	end)

	test("Closed, Locked and Travelling show one pop-up, at 14 px or more and clear of everything", function()
		for _, s in SWEEP do
			-- Each start loads the whole UI, so only some of the sweep.
			if not (s.width <= 592 or s.width > 1366 or not s.touch or (s.width % 121 == 24 and s.height % 5 == 2)) then
				continue
			end
			for state, expected in
				{ Closed = "Coming soon", Locked = Ui.Text.StillLoading, Travelling = Ui.Text.PortalTravelling }
			do
				local setup = start(s, { DataLoadStatus = if state == "Locked" then "Loading" else "Loaded" })
				enter(setup, state, "Singleplayer")
				local label = `{state} {name(s)}`
				local popup = setup.gui("LobbyHud").Popup
				local text = popup.Body:FindFirstChild("Text")
				T.equal(popup.Visible, true, label)
				T.equal(text.Text, expected, label)
				T.equal(setup.gui("PortalCountdown").Ring.Visible, false, label)
				local size = LobbySignSetup.drawn(setup.h, text)
				T.isTrue(size >= 14, `{label}: {size} px`)
				local x, y, width, height = setup.h.rect(popup)
				local rect: Rect = { x = x, y = y, width = width, height = height }
				local hud, zones = Layout.lobbyHud(s, Ui), Layout.zones(s, Ui)
				local others = table.clone(hud.reserved.menuButtons)
				table.insert(others, hud.coins)
				table.insert(others, hud.snowCoins)
				if zones.joystick and zones.jump then
					table.insert(others, zones.joystick)
					table.insert(others, zones.jump)
				end
				for index, other in others do
					T.isTrue(not Layout.overlaps(rect, other), `{label} meets part {index}`)
				end
				enter(setup, "Idle", "")
				setup.h.finishTweens()
				T.equal(popup.Visible, false, `{label} goes away`)
			end
		end
	end)

	test("no status after a failed load, and no second message over another owner's", function()
		local setup = start(LobbySignSetup.PHONE, { DataLoadStatus = "Failed" })
		enter(setup, "Locked", "Singleplayer")
		local popup = setup.gui("LobbyHud").Popup
		T.equal(popup.Visible, false)
		setup.set("DataLoadStatus", "Loading")
		T.equal(popup.Visible, true)

		local travelling = start(LobbySignSetup.PHONE)
		enter(travelling, "Travelling", "Singleplayer")
		travelling.popup.message({ kind = "Failed", text = "Other" })
		enter(travelling, "WaitExit", "Singleplayer")
		travelling.h.finishTweens()
		local other = travelling.gui("LobbyHud").Popup
		T.equal(other.Visible, true, "leaving the state does not close what replaced it")
		T.equal(other.Body:FindFirstChild("Text").Text, "Other")
	end)

	test("no code of the signs runs per frame, and the ring stays small", function()
		for _, folder in { "PortalController", "NewsBoardController" } do
			local dir = `src/places/lobby/client/{folder}`
			for _, file in fs.readDir(dir) do
				local source = fs.readFile(`{dir}/{file}`)
				for _, word in { "RenderStepped", "Heartbeat", "PreRender", "task.wait", "while true" } do
					T.equal(string.find(source, word, 1, true), nil, `{file} uses {word}`)
				end
			end
		end
		local setup = start(LobbySignSetup.PHONE)
		T.equal(#setup.gui("PortalCountdown"):GetDescendants(), 19)
	end)
end)
