--!strict
-- Where a pop-up stands and how its text breaks (ADR 0028), over real phone, tablet and window
-- sizes. Pure: Layout and PopupShape with the fonts' own widths. That the real pop-up does the same
-- is tested at a few sizes at the end and in PopupViews.spec.

local T = require("../../TestKit")
local HudSetup = require("./HudSetup")
local ScreenHarness = require("./ScreenHarness")
local TextMetrics = require("./TextMetrics")
local Layout = require("../../../src/client/Ui/Layout")
local PopupShape = require("../../../src/client/Ui/PopupShape")
local PopupUi = require("../../../src/shared/Config/PopupUi") :: any
local Travel = require("../../../src/shared/Config/Travel") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any

type Rect = Layout.Rect
type Size = HudSetup.Size

local FONT = Ui.Fonts.Display
local MESSAGES: { string } = { Ui.Text.GroupChestJoinGroup, Ui.Text.ZoneTeleportFailed, Ui.Text.PetHatched }
for _, text in Travel.Messages do
	table.insert(MESSAGES, text)
end

local function simulator(s: Size): { Rect }
	local hud = Layout.hud(s, Ui, #Ui.LeftButtons)
	local parts = { hud.coins, hud.ballSize, hud.zoneName, hud.hint }
	table.move(hud.menuButtons, 1, #hud.menuButtons, #parts + 1, parts)
	return parts
end

local function lobby(s: Size): { Rect }
	local hud = Layout.lobbyHud(s, Ui)
	return { hud.coins, hud.snowCoins }
end

-- What the pop-up makes of `text` in its place: the size, the width of each line's end, and its rect.
local function drawn(s: Size, place: Layout.PopupLayout, text: string): { size: number, lines: number, rect: Rect }
	local scale = Layout.scale(s, Ui)
	local full = Layout.px(Ui.TextSize.Popup, scale)
	local limit = { width = place.rect.width, height = place.rect.height }
	local box = PopupShape.line(limit, { width = 0, height = 0 }, PopupUi.Shape, scale).text
	local natural = TextMetrics.width(FONT, text, full)
	local fit = Layout.textLines(box, PopupShape.words(text), natural, full, Ui.Popup)
	local width = if fit.lines > 1 then math.ceil(fit.width) else box.width
	local height = if fit.lines > 1 then box.height else math.ceil(fit.size * Ui.Popup.TextLine) + 1
	local size, w, h = TextMetrics.fit(FONT, text, full, width, math.min(height, box.height))
	local panel = PopupShape.line(limit, { width = w, height = h }, PopupUi.Shape, scale).panel
	return {
		size = size,
		lines = math.floor(h / (size * Ui.Popup.TextLine) + 0.5),
		rect = {
			x = PopupShape.left(place.rect, place.centre, panel.width),
			y = place.rect.y,
			width = panel.width,
			height = panel.height,
		},
	}
end

local function wide(s: Size): boolean
	return s.width >= 568
end

return T.suite("Ui pop-up place (ADR 0028)", function(test)
	test("Simulator: 14 px, 12 px when 40 % longer, always in the middle, at most one line over the ball", function()
		for _, s in HudSetup.SWEEP do
			local place = Layout.popup(s, Ui, simulator(s))
			local ball = Layout.zones(s, Ui).ball
			for _, text in MESSAGES do
				local label = `{HudSetup.name(s)} "{text}"`
				local now = drawn(s, place, text)
				T.isTrue(now.size >= 14, `{label}: {now.size} px`)
				T.isTrue(drawn(s, place, HudSetup.longer(text)).size >= 12, `{label} longer`)
				T.near(now.rect.x + now.rect.width / 2, s.width / 2, 1, `{label} is in the middle`)
				-- The HUD ends right above the zone on a phone. Where the text keeps to one line, the
				-- pop-up covers a fifth of the zone at most; from 360 px height on, nothing of it.
				if now.lines == 1 and Layout.overlaps(now.rect, ball) then
					T.isTrue(s.height < 360, `{label} covers the ball`)
				end
			end
		end
	end)

	test("Lobby: 14 px, 12 px when 40 % longer, and off the ball", function()
		for _, s in HudSetup.SWEEP do
			local place = Layout.popup(s, Ui, lobby(s))
			for _, text in MESSAGES do
				local label = `{HudSetup.name(s)} "{text}"`
				local now = drawn(s, place, text)
				T.isTrue(now.size >= 14, `{label}: {now.size} px`)
				T.isTrue(drawn(s, place, HudSetup.longer(text)).size >= 12, `{label} longer`)
				local covers = Layout.overlaps(now.rect, Layout.zones(s, Ui).ball)
				T.isTrue(not covers or s.height < 292, `{label} covers the ball`) -- 568 x 262 does a little
			end
		end
	end)

	test("a pop-up higher than the space still gets a place", function()
		for _, s in HudSetup.SWEEP do
			local place = Layout.popup(s, Ui, simulator(s), false, Ui.Popup.Height + 8)
			T.isTrue(place.rect.width > 0 and place.rect.height > 0, HudSetup.name(s))
		end
	end)

	test("beside an open window: 14 px on every phone held sideways, 12 px on an upright one", function()
		local sizes = table.clone(HudSetup.SWEEP)
		table.move(HudSetup.PORTRAIT, 1, #HudSetup.PORTRAIT, #sizes + 1, sizes)
		for _, s in sizes do
			local place = Layout.popup(s, Ui, simulator(s), true)
			local window = Layout.window(s, Ui).rect
			for _, text in MESSAGES do
				local label = `{HudSetup.name(s)} "{text}"`
				local now = drawn(s, place, text)
				T.isTrue(now.size >= if wide(s) then 14 else 12, `{label}: {now.size} px`)
				T.equal(Layout.overlaps(now.rect, window), false, `{label} covers the window`)
			end
		end
	end)

	test("one line wins over a slightly larger text, and more lines break evenly", function()
		local words = PopupShape.words("Teleport failed. You stay here.")
		T.equal(#words, 5)
		local natural = TextMetrics.width(FONT, "Teleport failed. You stay here.", 22)
		local one = Layout.textLines({ width = natural * 0.9, height = 80 }, words, natural, 22, Ui.Popup)
		T.equal(one.lines, 1)
		T.equal(one.size, 19)
		local two = Layout.textLines({ width = natural * 0.7, height = 80 }, words, natural, 22, Ui.Popup)
		T.equal(two.lines, 2)
		T.equal(two.size, 22)
		T.isTrue(two.width < natural * 0.62, `no line is much longer than the other: {two.width / natural}`)
		T.equal(PopupShape.words("Trying again…")[2], 7, "the dots are as wide as two letters")
	end)

	test("what Config.Ui says about the room round a text is what PopupShape takes", function()
		local shape = PopupUi.Shape
		T.equal(Ui.Popup.TextInsetX, shape.PaddingLeft + shape.IconSize + shape.IconGap + shape.PaddingRight)
		T.equal(Ui.Popup.TextInsetY, 2 * shape.PaddingY)
		T.equal(Ui.Popup.TextLine, PopupUi.LineHeight)
	end)

	test("the real pop-up: a travel message of the Lobby is one line in the middle", function()
		for _, s in { HudSetup.SMALL, HudSetup.PHONE, { width = 932, height = 430, touch = true } :: Size } do
			local screens = ScreenHarness.start("lobby", s, table.clone(HudSetup.ATTRIBUTES))
			local gui = screens.gui("LobbyHud")
			local popups = screens.h.load("Client/Controllers/PopupController")
			for _, text in { Travel.Messages.TeleportFailed, Travel.Messages.NotReady } do
				popups.message({ kind = "Failed", text = text })
				screens.h.layout(gui)
				screens.h.finishTweens()
				local x, y, width, height = screens.h.rect(gui.Popup)
				T.near(x + width / 2, s.width / 2, 1, `{HudSetup.name(s)} {text}`)
				T.equal(height, Layout.px(PopupUi.Shape.MinHeight, Layout.scale(s, Ui)), "one line")
				local expected = drawn(s, Layout.popup(s, Ui, lobby(s)), text).rect
				T.equal(y, expected.y, "as the sweep says")
				T.equal(width, expected.width, "as the sweep says")
			end
		end
	end)

	test("in the Lobby only the pop-up of a reward gives way to the +X, and only a visible hint counts", function()
		local s: Size = { width = 667, height = 375, touch = true }
		local screens = ScreenHarness.start("lobby", s, table.clone(HudSetup.ATTRIBUTES))
		local gui = screens.gui("LobbyHud")
		local popups = screens.h.load("Client/Controllers/PopupController")
		local function middle(): number
			screens.h.layout(gui)
			screens.h.finishTweens()
			local x, _, width = screens.h.rect(gui.Popup)
			return x + width / 2
		end
		local message = popups.message({ kind = "Failed", text = Travel.Messages.TeleportFailed })
		T.near(middle(), s.width / 2, 1)
		message.close()
		popups.show("GroupChestOpened", { 100, 10 })
		T.isTrue(middle() > s.width / 2 + 10, "the amounts stand beside it")
		screens.h.advance(Ui.Popup.DurationSeconds + 0.1)
		popups.message({ kind = "Failed", text = Travel.Messages.TeleportFailed })
		screens.set("DataLoadStatus", "Failed")
		screens.h.fire(gui.LoadHint, "prop:Visible")
		screens.h.layout(gui)
		local px, py, pw, ph = screens.h.rect(gui.Popup)
		local hx, hy, hw, hh = screens.h.rect(gui.LoadHint)
		T.equal(gui.LoadHint.Visible, true)
		T.equal(
			Layout.overlaps({ x = px, y = py, width = pw, height = ph }, { x = hx, y = hy, width = hw, height = hh }),
			false
		)
	end)
end)
