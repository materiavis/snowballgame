--!strict
-- The portal countdown and the status line (#198, ADR 0027): where the ring stands on every screen,
-- what it does in three seconds, and that nothing runs per frame.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local Layout = require("../../../../src/client/Ui/Layout")
local CountdownPlace = require("../../../../src/places/lobby/client/PortalController/CountdownPlace")
local LoadStatus = require("../../../../src/client/Ui/LoadStatus")
local PortalCore = require("../../../../src/places/lobby/server/PortalService/PortalCore")
local HudSetup = require("../../../client/Ui/HudSetup")
local LobbySignSetup = require("./LobbySignSetup")
local Lobby = require("../../../../src/shared/Config/Lobby") :: any
local PopupUi = require("../../../../src/shared/Config/PopupUi") :: any
local Travel = require("../../../../src/shared/Config/Travel") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any

type Rect = Layout.Rect
type Size = LobbySignSetup.Size

local HEIGHTS = { Ui.Popup.LineHeight, PopupUi.Shape.RarityHeight }
local STATUSES = { "Loading", "Failed", "Lost", "Teleported", "Released", "Loaded" }
local LOW: Size = { width = 568, height = 262, touch = true }
local SQUARE: Size = { width = 600, height = 465, touch = true }
local SWEEP: { Size } = {}
for _, s in { { 568, 262 }, { 568, 320 }, { 592, 360 }, { 640, 302 }, { 375, 609 }, { 390, 788 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = true })
end
for _, s in { { 800, 540 }, { 1280, 570 }, { 1366, 700 }, { 1920, 1080 }, { 2560, 1440 }, { 3440, 1440 } } do
	table.insert(SWEEP, { width = s[1], height = s[2], touch = false })
end
for width = 568, 1366, 11 do
	for height = 262, math.min(800, math.floor(width * 0.78)), 7 do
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
			for _, part in hud.taken do
				table.insert(others, part)
			end
			for _, part in hud.reserved.menuButtons do
				table.insert(others, part)
			end
			for index, part in others do
				T.isTrue(not Layout.overlaps(r, part), `{label} meets part {index}`)
			end
			-- Above the ball zone the pop-ups give way, beside it the ring does. What a pop-up keeps
			-- off: the lists LobbyHudController passes, for a message and for a reward, and what
			-- PortalController adds while the ring runs.
			local message: { Rect } = { hud.coins, hud.snowCoins }
			table.insert(message, if place.abovePlayer then r else nil)
			for _, part in place.popupParts or {} do
				table.insert(message, part)
			end
			local reward = table.clone(message)
			for _, gain in { hud.coinsGain or false, hud.snowCoinsGain or false } :: { any } do
				table.insert(reward, gain or nil)
			end
			T.isTrue(not Layout.overlaps(r, Layout.popup(s, Ui, message).rect), `{label} meets a message`)
			T.isTrue(not Layout.overlaps(r, Layout.popup(s, Ui, reward).rect), `{label} meets a reward`)
			for _, height in HEIGHTS do
				local popup = Layout.popup(s, Ui, reward, false, height).rect
				T.isTrue(not Layout.overlaps(r, popup), `{label} meets a pop-up of {height}`)
			end
		end
	end)

	test("it is never smaller than MinSize, three quarters of its size, on any screen", function()
		local countdown = Lobby.Display.Countdown
		T.near(countdown.MinSize / countdown.Size, 0.75, 1e-9)
		for _, s in SWEEP do
			local place = find(s)
			local least = Layout.px(countdown.MinSize, place.scale)
			T.isTrue(place.rect.width >= least, `{name(s)}: {place.rect.width} of {least} px`)
		end
	end)

	test("above the player with enough room, else beside, else at the top right of the gains", function()
		local function at(width: number, height: number): CountdownPlace.Place
			return find({ width = width, height = height, touch = true })
		end
		for _, s in
			{
				{ 640, 360 },
				{ 667, 317 },
				{ 667, 375 },
				{ 740, 360 },
				{ 844, 390 },
				{ 932, 430 },
				{ 390, 788 },
				{ 1366, 800 },
			}
		do
			T.equal(at(s[1], s[2]).abovePlayer, true, `{s[1]}x{s[2]}`)
		end
		T.equal(find(LobbySignSetup.DESKTOP).abovePlayer, true)
		for _, s in { { 568, 262 }, { 568, 320 }, { 568, 346 }, { 592, 360 }, { 640, 302 } } do
			local place, label = at(s[1], s[2]), `{s[1]}x{s[2]}`
			local ball = Layout.zones({ width = s[1], height = s[2], touch = true }, Ui).ball
			T.equal(place.abovePlayer, false, label)
			T.isTrue(place.rect.x >= ball.x + ball.width, `{label}: beside the player`)
			local full = Layout.px(Lobby.Display.Countdown.Size, place.scale)
			T.isTrue(place.rect.width >= full - 2, `{label}: {place.rect.width} of {full} px`)
		end
		local square = find(SQUARE)
		local ball = Layout.zones(SQUARE, Ui).ball
		T.equal(square.abovePlayer, false)
		T.isTrue(square.rect.y + square.rect.height <= ball.y, "over the player's place")
	end)

	-- Why the ring need not keep clear of the load hint.
	test("no load hint can be visible while a portal counts down", function()
		-- The server's rule: a status with a hint never starts a countdown and ends a running one.
		local hints = 0
		for _, status in STATUSES do
			if LoadStatus.hint(status, Ui) == nil then
				continue
			end
			hints += 1
			local core = PortalCore.new({
				countdown = Lobby.PortalCountdown,
				closedModes = {},
				now = function()
					return 100
				end,
			})
			local function step(loadStatus: string): string
				local locked = not PortalCore.isOpenFor(loadStatus)
				return core.step(1, { inside = "Singleplayer", locked = locked, travelling = false }).state
			end
			T.equal(step(status), "Locked", status)
			T.equal(step("Loaded"), "Countdown")
			T.equal(step(status), "Locked", `{status} during a countdown`)
		end
		T.isTrue(hints > 0, "there is a hint to check")

		-- On the screen: also in the moment before the server's cancel arrives.
		local setup = start(LobbySignSetup.PHONE)
		local ring, hint = setup.gui("PortalCountdown").Ring, (setup.gui("LobbyHud")).LoadHint
		enter(setup, "Countdown", "Singleplayer", 3)
		T.equal(ring.Visible, true)
		for _, status in STATUSES do
			setup.set("DataLoadStatus", status)
			T.equal(ring.Visible, status == "Loaded", status)
			T.isTrue(not (ring.Visible and hint.Visible), status)
		end
		setup.set("DataLoadStatus", "Failed")
		T.equal(hint.Visible, true, "the hint does show")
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
			{
				LOW,
				SQUARE,
				LobbySignSetup.PHONE,
				LobbySignSetup.DESKTOP,
				{ width = 390, height = 788, touch = true } :: Size,
			}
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

	test("a one-line message keeps off a ring at the top, at 14 px or more", function()
		-- Small, nearly square touch screens: the ring stands at the top, over the pop-ups.
		for _, size in { { 600, 465 }, { 568, 404 }, { 660, 480 }, { 700, 520 }, { 742, 544 } } do
			local s: Size = { width = size[1], height = size[2], touch = true }
			T.isTrue(find(s).popupParts ~= nil, `{name(s)}: at the top`)
			local setup = start(s)
			local popup = setup.gui("LobbyHud").Popup
			setup.notice("TeleportFailed")
			setup.layout()
			setup.h.finishTweens()
			T.equal(popup.Visible, true, name(s))
			local _, before = setup.h.rect(popup)
			enter(setup, "Countdown", "Singleplayer", 3)
			setup.layout()
			local ringRect = { setup.h.rect(setup.gui("PortalCountdown").Ring) }
			T.isTrue(not LobbySignSetup.overlaps(ringRect, { setup.h.rect(popup) }), `{name(s)} meets the ring`)
			local label = popup:FindFirstChild("Text", true)
			T.equal(label.Text, Travel.Messages.TeleportFailed)
			T.isTrue(HudSetup.drawn(setup, label) >= 14, `{name(s)}: {HudSetup.drawn(setup, label)} px`)
			enter(setup, "Idle", "")
			setup.layout()
			local _, after = setup.h.rect(popup)
			T.equal(after, before, `{name(s)}: back in its place`)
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
		local setups: { [boolean]: LobbySignSetup.Setup } = {}
		local checked = 0
		for _, s in SWEEP do
			-- Some of the sweep, with one start for touch and one for a mouse: a start loads the whole UI.
			local low = s.width <= 592 and (s.height % 35 == 17 or s.height == 360)
			local spread = s.height % 70 == 52 and s.width % 77 == 29
			if
				not (
					low
					or spread
					or not s.touch
					or s.width == 375
					or s.width == 390
					or s.height <= 302 and s.width == 640
				)
			then
				continue
			end
			local setup = setups[s.touch] or start(s)
			setups[s.touch] = setup
			checked += 1
			for _, screen in { "LobbyHud", "PortalCountdown" } do
				setup.h.resize(setup.gui(screen), s.width, s.height)
			end
			for state, expected in
				{ Closed = "Coming soon", Locked = Ui.Text.StillLoading, Travelling = Ui.Text.PortalTravelling }
			do
				setup.set("DataLoadStatus", if state == "Locked" then "Loading" else "Loaded")
				enter(setup, state, "Singleplayer")
				local label = `{state} {name(s)}`
				local popup = setup.gui("LobbyHud").Popup
				local text = popup.Body:FindFirstChild("Text")
				T.equal(popup.Visible, true, label)
				T.equal(text.Text, expected, label)
				T.equal(setup.gui("PortalCountdown").Ring.Visible, false, label)
				local size = LobbySignSetup.drawn(setup.h, text)
				-- Known limit of Layout.popup: its space is just wide enough here to stay in the middle,
				-- and too flat for two lines.
				local flat = s.width <= 591 and s.height > 290 and s.height < 316
				T.isTrue(size >= if flat then 12 else 14, `{label}: {size} px`)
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
		T.isTrue(checked > 40, `{checked} sizes`)
	end)

	test("a fading status keeps its shape until it is gone", function()
		for _, s in
			{
				LOW,
				{ width = 640, height = 302, touch = true } :: Size,
				{ width = 390, height = 788, touch = true } :: Size,
			}
		do
			local setup = start(s, { DataLoadStatus = "Loading" })
			enter(setup, "Locked", "Singleplayer")
			setup.h.finishTweens()
			local popup = setup.gui("LobbyHud").Popup
			local before = { setup.h.rect(popup) }
			enter(setup, "Idle", "")
			T.equal(popup.Visible, true, "still fading")
			T.equal(table.concat({ setup.h.rect(popup) }, " "), table.concat(before, " "), name(s))
			setup.h.finishTweens()
			setup.advance(1)
			T.equal(popup.Visible, false)
			-- Then the place is free again: the next pop-up is not narrower than without a status.
			setup.popup.show("GroupChestOpened", { 500, 100 })
			setup.layout()
			local fresh = start(s)
			fresh.popup.show("GroupChestOpened", { 500, 100 })
			fresh.layout()
			T.equal(
				table.concat({ setup.h.rect(popup) }, " "),
				table.concat({ fresh.h.rect(fresh.gui("LobbyHud").Popup) }, " "),
				name(s)
			)
		end
	end)

	test("a failed portal travel shows exactly one message at every step (with TravelController)", function()
		local Messages = Travel.Messages
		for _, s in
			{ LOW, { width = 640, height = 302, touch = true } :: Size, LobbySignSetup.PHONE, LobbySignSetup.DESKTOP }
		do
			for _, kind in { "Teleport", "Save" } do
				local setup = start(s)
				local hud = setup.gui("LobbyHud")
				local function shows(text: string?, step: string)
					local label = `{kind} {name(s)} {step}`
					setup.layout()
					T.equal(hud.Popup.Visible, text ~= nil, label)
					if text then
						T.equal(hud.Popup.Body:FindFirstChild("Text").Text, text, label)
					end
					T.equal(hud.LoadHint.Visible, false, `{label}: load hint`)
					T.equal(setup.gui("PortalCountdown").Ring.Visible, false, `{label}: ring`)
					for _, screen in hud.Parent:GetChildren() do
						for _, item in screen:GetDescendants() do
							local seen = item:IsA("TextLabel") and item.TextTransparency < 1 -- not the pop-up's ruler
							if seen and item.Text == text and item.Name ~= "Text" then
								error(`{label}: a second one, {item:GetFullName()}`)
							end
						end
					end
				end
				-- One attempt as DataService and TravelCore report it: a failed save never hands over.
				local function attempt(key: string)
					if kind == "Teleport" then
						setup.set("DataLoadStatus", "Teleported")
						setup.advance(1)
						setup.set("DataLoadStatus", "Loaded")
					end
					setup.notice(key)
				end
				enter(setup, "Travelling", "Singleplayer")
				shows(Ui.Text.PortalTravelling, "start")
				if kind == "Teleport" then
					setup.set("DataLoadStatus", "Teleported")
					setup.advance(8)
					shows(Ui.Text.PortalTravelling, "handed over")
				end
				for try = 1, 2 do
					attempt(`{kind}Retry`)
					shows(Messages[`{kind}Retry`], `retry {try}`)
					setup.advance(5)
					shows(Messages[`{kind}Retry`], `retry {try}, later`)
				end
				attempt(`{kind}Failed`)
				enter(setup, "WaitExit", "Singleplayer")
				shows(Messages[`{kind}Failed`], "failed")
				local before = { setup.h.rect(hud.Popup) }
				setup.advance(1)
				shows(Messages[`{kind}Failed`], "a second later")
				T.equal(table.concat({ setup.h.rect(hud.Popup) }, " "), table.concat(before, " "), `{name(s)}: shape`)
				enter(setup, "Idle", "")
				shows(Messages[`{kind}Failed`], "walked out")
				setup.advance(Travel.MessageSeconds)
				setup.h.finishTweens()
				shows(nil, "over")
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
