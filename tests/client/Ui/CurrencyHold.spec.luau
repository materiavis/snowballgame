--!strict
-- A gain waits at the currency until the flying amount lands (concept 7.5, ADR 0020), and the
-- widths of a themed list beside its scrollbar.

local roblox = require("@lune/roblox") :: any
local T = require("../../TestKit")
local ComponentSetup = require("./ComponentSetup")
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local function coins(): (any, any)
	local h, C, gui = ComponentSetup.setup()
	local display = C.CurrencyDisplay.new({ name = "Coins", icon = "Coins", zIndex = 1, format = tostring })
	display.root.Parent = gui
	display.set(100)
	return h, display
end

return T.suite("Ui currency hold and list gap", function(test)
	test("held: the gain waits, then counts up", function()
		local h, display = coins()
		display.hold(true)
		display.set(500)
		h.finishTweens()
		T.equal(display.value.Text, "100")
		display.hold(false)
		T.equal(#h.tweens(), 1, "counts now")
		h.finishTweens()
		T.equal(display.value.Text, "500")
	end)

	test("the flying amount was the +X, so a landing shows none", function()
		local h, C, gui = ComponentSetup.setup()
		local display = C.CurrencyDisplay.new({
			name = "Coins",
			icon = "Coins",
			zIndex = 1,
			format = tostring,
			formatGain = tostring,
		})
		display.root.Parent = gui
		display.set(100)
		display.hold(true)
		display.set(500)
		display.hold(false)
		T.equal(display.root.Gain.Visible, false)
		h.finishTweens()
		display.set(700)
		T.equal(display.root.Gain.Visible, true, "every other gain does")
		T.equal(display.root.Gain.Text, "200")
	end)

	test("a balance that arrived just before the sale goes back to its start", function()
		local h, display = coins()
		display.set(500)
		display.hold(true)
		T.equal(#h.tweens(), 0)
		T.equal(display.value.Text, "100")
		display.hold(false)
		h.finishTweens()
		T.equal(display.value.Text, "500")
	end)

	test("a purchase or a lost balance shows at once", function()
		local h, display = coins()
		display.hold(true)
		display.set(500)
		display.set(40)
		h.finishTweens()
		T.equal(display.value.Text, "40")
		display.set(nil)
		T.equal(display.value.Text, "–")
		display.hold(false)
		h.finishTweens()
		T.equal(display.value.Text, "–", "no old balance comes back")
	end)

	test("releasing without a change shows nothing new", function()
		local h, display = coins()
		display.hold(true)
		display.hold(false)
		T.equal(#h.tweens(), 0)
		T.equal(display.value.Text, "100")
	end)

	test("rows keep the gap to the bar, and the full width without one", function()
		local _, C = ComponentSetup.setup()
		T.equal(C.ScrollArea.contentWidth(200, 100, 100), 200)
		T.equal(
			C.ScrollArea.contentWidth(200, 100, 101),
			200 - UiTheme.Scroll.Thickness - UiTheme.Scroll.Gap,
			"bar and gap"
		)
	end)

	test("a list has a rail under its thumb only while it scrolls", function()
		local h, C, gui = ComponentSetup.setup()
		local list = C.ScrollArea.new("List", 1)
		C.place(list, { x = 0, y = 0, width = 200, height = 100 })
		list.Parent = gui
		h.layout(gui)
		T.equal(list.Rail.Visible, false, "empty")
		for _, case in { { 100, false }, { 260, true }, { 90, false } } :: { any } do
			list.CanvasSize = roblox.UDim2.fromOffset(0, case[1])
			h.fire(list, "prop:CanvasSize")
			T.equal(list.Rail.Visible, case[2], tostring(case[1]))
		end
		list.CanvasSize = roblox.UDim2.fromOffset(0, 260)
		h.fire(list, "prop:CanvasSize")
		T.equal(list.Rail.Size.Y.Offset, 260, "as long as the canvas")
		T.equal(list.Rail.Active, false)
	end)
end)
