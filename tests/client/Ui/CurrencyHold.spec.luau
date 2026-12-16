--!strict
-- A gain waits at the currency until the flying amount lands (concept 7.5, ADR 0020), and the
-- widths of a themed list beside its scrollbar.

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
end)
