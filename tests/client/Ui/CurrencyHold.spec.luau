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
	test("an amount in the air waits, then counts up", function()
		local h, display = coins()
		local land = display.hold(400)
		display.set(500)
		h.finishTweens()
		T.equal(display.value.Text, "100")
		land()
		T.equal(#h.tweens(), 1, "counts now")
		h.finishTweens()
		T.equal(display.value.Text, "500")
		land()
		T.equal(#h.tweens(), 0, "lands once")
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
		local land = display.hold(400)
		display.set(500)
		land()
		T.equal(display.root.Gain.Visible, false)
		h.finishTweens()
		display.set(700)
		T.equal(display.root.Gain.Visible, true, "every other gain does")
		T.equal(display.root.Gain.Text, "200")
	end)

	test("a purchase that spends the amount in the air is no gain (100, sale 400, purchase 350)", function()
		for _, order in { "balance first", "sale first" } do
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
			local land: () -> ()
			if order == "balance first" then
				display.set(500)
				land = display.hold(400)
			else
				land = display.hold(400)
				display.set(500)
			end
			T.equal(display.value.Text, "100", order)
			display.set(150)
			T.equal(display.root.Gain.Visible, false, `{order}: nothing was earned`)
			h.finishTweens()
			T.equal(display.value.Text, "150", order)
			land()
			T.equal(display.root.Gain.Visible, false, `{order}: landing`)
			display.set(160)
			T.equal(display.root.Gain.Text, "10", `{order}: a real gain shows again`)
			T.equal(display.root.Gain.Visible, true, order)
		end
	end)

	test("another gain during the flight shows its own +X only", function()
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
		display.hold(400)
		display.set(500)
		T.equal(display.root.Gain.Visible, false)
		display.set(530)
		T.equal(display.root.Gain.Text, "30")
		h.finishTweens()
		T.equal(display.value.Text, "130")
	end)

	test("a balance that arrived just before the sale goes back to its start", function()
		local h, display = coins()
		display.set(500)
		local land = display.hold(400)
		T.equal(#h.tweens(), 0)
		T.equal(display.value.Text, "100")
		land()
		h.finishTweens()
		T.equal(display.value.Text, "500")
	end)

	test("a purchase during the flight shows at once, only the amount in the air is held", function()
		for _, order in { "balance first", "sale first" } do
			local h, C, gui = ComponentSetup.setup()
			local display = C.CurrencyDisplay.new({ name = "Coins", icon = "Coins", zIndex = 1, format = tostring })
			display.root.Parent = gui
			display.set(1000)
			local land: () -> ()
			if order == "balance first" then
				display.set(4400)
				land = display.hold(3400)
			else
				land = display.hold(3400)
				display.set(4400)
			end
			T.equal(display.value.Text, "1000", order)
			display.set(4200)
			h.finishTweens()
			T.equal(display.value.Text, "800", `{order}: 200 spent`)
			display.set(4250)
			h.finishTweens()
			T.equal(display.value.Text, "850", `{order}: another gain is not held`)
			land()
			h.finishTweens()
			T.equal(display.value.Text, "4250", order)
		end
	end)

	test("a purchase paid with the amount in the air shows the real balance (100, 3500, 3300)", function()
		local h, display = coins()
		local land = display.hold(3400)
		display.set(3500)
		T.equal(display.value.Text, "100")
		display.set(3300)
		h.finishTweens()
		T.equal(display.value.Text, "3300")
		display.set(3350)
		h.finishTweens()
		T.equal(display.value.Text, "3350", "nothing is held any more")
		land()
		h.finishTweens()
		T.equal(display.value.Text, "3350")
	end)

	test("a second sale right after a landing never jumps back to an older balance", function()
		for _, order in { "balance first", "sale first" } do
			local h, display = coins()
			local first = display.hold(3400)
			display.set(3500)
			first()
			h.tweens()[1].Instance.Value = 2000
			h.fire(h.tweens()[1].Instance, "Changed", 2000)
			local land: () -> ()
			if order == "balance first" then
				display.set(4500)
				land = display.hold(1000)
			else
				land = display.hold(1000)
				display.set(4500)
			end
			h.finishTweens()
			T.equal(display.value.Text, "3500", order)
			land()
			h.finishTweens()
			T.equal(display.value.Text, "4500", order)
		end
	end)

	test("a gain that has counted up already is not taken back for a late amount", function()
		local h, display = coins()
		display.set(500)
		h.tweens()[1].Instance.Value = 300
		local land = display.hold(400)
		h.finishTweens()
		T.equal(display.value.Text, "500")
		land()
		display.set(600)
		h.finishTweens()
		local other = display.hold(400)
		T.equal(display.value.Text, "600", "an old gain belongs to no new amount")
		other()
	end)

	test("overlapping sales land one by one", function()
		local h, display = coins()
		local lands = {}
		for index = 1, 8 do
			display.set(100 + index * 1000)
			table.insert(lands, display.hold(1000))
			if index > 1 then
				lands[index - 1]()
				h.finishTweens()
				T.equal(display.value.Text, tostring(100 + (index - 1) * 1000))
			end
		end
	end)

	test("a lost balance shows at once and nothing old comes back", function()
		local h, display = coins()
		local land = display.hold(400)
		display.set(500)
		display.set(nil)
		T.equal(display.value.Text, "–")
		display.set(700)
		T.equal(display.value.Text, "700")
		land()
		h.finishTweens()
		T.equal(display.value.Text, "700")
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
