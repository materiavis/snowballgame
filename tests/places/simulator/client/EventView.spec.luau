--!strict
-- Event countdown top right (#46 AC2, ADR 0019): texts from the replicated state and the rows'
-- place on real screen sizes, clear of the HUD's top row and the ball area.

local T = require("../../../TestKit")
local Ui = require("../../../../src/shared/Config/Ui")
local Events = require("../../../../src/shared/Config/Events")
local Layout = require("../../../../src/client/Ui/Layout")
local EventView = require("../../../../src/places/simulator/client/EventHudController/EventView")

local MULTIPLIERS = { FreshSnow = 2, GoldenSnow = 3 }

local SCREENS = {
	{ width = 667, height = 375, touch = true }, -- iPhone SE landscape
	{ width = 375, height = 667, touch = true }, -- iPhone SE portrait
	{ width = 932, height = 430, touch = true },
	{ width = 1024, height = 744, touch = true },
	{ width = 1920, height = 1080, touch = false },
}

local function state(values: { [string]: any }): EventView.State
	return EventView.read(function(name: string): any
		return values[name]
	end, Events.Kinds)
end

return T.suite("EventHudController.EventView (#46, ADR 0019)", function(test)
	test("clock: m:ss rounded up, h:mm:ss from an hour", function()
		T.equal(EventView.clock(0), "0:00")
		T.equal(EventView.clock(0.2), "0:01")
		T.equal(EventView.clock(59.5), "1:00")
		T.equal(EventView.clock(899), "14:59")
		T.equal(EventView.clock(3600), "1:00:00")
		T.equal(EventView.clock(-5), "0:00")
	end)

	test("next event: the earlier one with its countdown", function()
		local view = EventView.build(
			state({ FreshSnowNextAt = 1900, FreshSnowEndsAt = 0, GoldenSnowNextAt = 4600, GoldenSnowEndsAt = 0 }),
			1000,
			Events.Kinds,
			Ui.Text,
			MULTIPLIERS
		)
		local nextRow = view.next :: EventView.Row
		T.equal(nextRow.kind, "FreshSnow")
		T.equal(nextRow.caption, "Next: Fresh Snow")
		T.equal(nextRow.value, "15:00")
		T.equal(#view.active, 0)
	end)

	test("running events: effect and time left; an extra Fresh Snow names its buyer", function()
		local values = {
			FreshSnowNextAt = 1900,
			FreshSnowEndsAt = 1060,
			FreshSnowBuyer = "",
			GoldenSnowNextAt = 4600,
			GoldenSnowEndsAt = 1030,
		}
		local view = EventView.build(state(values), 1000, Events.Kinds, Ui.Text, MULTIPLIERS)
		T.equal(#view.active, 2)
		T.equal(view.active[1].caption, "Fresh Snow ×2 growth")
		T.equal(view.active[1].value, "1:00 left")
		T.equal(view.active[2].caption, "Golden Snow ×3 coins")
		T.equal(view.active[2].value, "0:30 left")
		values.FreshSnowBuyer = "Snowy"
		view = EventView.build(state(values), 1000, Events.Kinds, Ui.Text, MULTIPLIERS)
		T.equal(view.active[1].caption, "Fresh Snow from Snowy")
		-- Ended: no row.
		view = EventView.build(state(values), 1060, Events.Kinds, Ui.Text, MULTIPLIERS)
		T.equal(#view.active, 0)
	end)

	test("missing or broken state shows no row instead of an error", function()
		local view = EventView.build(
			state({ FreshSnowNextAt = "x", GoldenSnowNextAt = 0 / 0, FreshSnowEndsAt = math.huge }),
			1000,
			Events.Kinds,
			Ui.Text,
			MULTIPLIERS
		)
		T.equal(view.next, nil)
		T.equal(#view.active, 0)
	end)

	test("AC2: rows sit top right, under the top row, clear of the ball area", function()
		for _, screen in SCREENS do
			local label = `{screen.width}x{screen.height}`
			local hud = Layout.hud(screen, Ui, 4)
			local ball = Layout.zones(screen, Ui).ball
			local rects = EventView.layout(Layout, screen, Ui, 3)
			local margin = Layout.px(Ui.Margin, Layout.scale(screen, Ui))
			for index, r in rects do
				T.equal(r.x + r.width, screen.width - margin, `{label} row {index} right edge`)
				T.isTrue(r.height >= Ui.MinTouchTarget, `{label} row height`)
				T.isTrue(not Layout.overlaps(r, hud.hint), `{label} row {index} clear of the top row`)
				T.isTrue(not Layout.overlaps(r, hud.ballSize), `{label} row {index} clear of the ball size`)
				T.isTrue(not Layout.overlaps(r, ball), `{label} row {index} clear of the ball`)
				T.isTrue(r.x > screen.width / 2, `{label} row {index} on the right half`)
			end
		end
	end)
end)
