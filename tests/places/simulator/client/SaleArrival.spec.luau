--!strict
-- A whole sale in the real HUD: the amount flies to Coins and the balance counts up when it lands
-- (#38, ADR 0012, ADR 0020). Headless, see tests/client/Ui/RobloxHarness.

local T = require("../../../TestKit")
local ScreenHarness = require("../../../client/Ui/ScreenHarness")
local Sell = require("../../../../src/shared/Config/Sell") :: any

local FEEDBACK = Sell.Feedback

local function start(): (any, (coins: number) -> (), any)
	local screens = ScreenHarness.start(
		"simulator",
		{ width = 844, height = 390, touch = true },
		{ DataLoadStatus = "Loaded", Coins = 100 }
	)
	local sell: ((coins: any) -> ())? = nil
	screens.h.stubs["src/shared/Net/init.luau"].waitForRemote = function()
		return {
			OnClientEvent = {
				Connect = function(_self: any, callback: (coins: any) -> ())
					sell = callback
				end,
			},
		}
	end
	screens.h.load("Client/PlaceControllers/SaleController").Start()
	return screens, sell :: any, screens.gui("SimulatorHud").Coins.Value
end

return T.suite("SaleController in the HUD (AC2)", function(test)
	for _, order in { "balance first", "sale first" } do
		test(`the balance counts up at the landing, {order}`, function()
			local screens, sell, value = start()
			if order == "balance first" then
				screens.set("Coins", 3500)
				sell(3400)
			else
				sell(3400)
				screens.set("Coins", 3500)
			end
			local gui = screens.gui(FEEDBACK.GuiName)
			local label = gui[FEEDBACK.LabelName]
			T.equal(label.Body.Text.Text, "+3.4K")
			T.equal(label.Body.Text.AutoLocalize, false)
			T.equal(label.Visible, true, "visible at once")
			T.equal(value.Text, "100")
			screens.h.advance(FEEDBACK.ShowSeconds)
			screens.h.layout(gui)
			local flight = screens.h.tweens()[1]
			T.equal(flight.Info.Time, FEEDBACK.FlySeconds)
			T.equal(flight.Info.EasingStyle, screens.h.Enum.EasingStyle.Quad)
			T.equal(flight.Info.EasingDirection, screens.h.Enum.EasingDirection.In)
			T.equal(value.Text, "100", "still flying")
			flight.finish()
			T.equal(gui:GetAttribute("LastSaleTarget"), "Coins")
			T.equal(gui:GetAttribute("LastSaleCoins"), 3400)
			T.equal(gui:GetAttribute("LastSaleText"), "+3.4K")
			screens.h.finishTweens()
			screens.h.finishTweens()
			T.equal(value.Text, "3.5K")
			T.equal(gui:FindFirstChild(FEEDBACK.LabelName), nil, "the label is gone")
		end)
	end

	test("an upgrade bought during the flight shows at once", function()
		local screens, sell, value = start()
		screens.set("Coins", 1000)
		screens.h.finishTweens()
		screens.set("Coins", 4400)
		sell(3400)
		screens.set("Coins", 4200)
		screens.h.advance(0)
		screens.h.finishTweens()
		T.equal(value.Text, "800")
	end)

	test("after the disconnect nothing is told", function()
		local screens = start()
		local sale = screens.h.load("Client/PlaceControllers/SaleController")
		local told = 0
		local disconnect = sale.onFlight(function()
			told += 1
			return function() end
		end)
		disconnect()
		sale.Start()
		T.equal(told, 0)
	end)

	test("with two sales in the air each lands by itself", function()
		local screens, sell, value = start()
		sell(3400)
		screens.set("Coins", 3500)
		screens.h.advance(0.2)
		sell(1000)
		screens.set("Coins", 4500)
		screens.h.advance(FEEDBACK.ShowSeconds + FEEDBACK.FlySeconds + FEEDBACK.LandingGrace - 0.2)
		T.equal(value.Text, "100", "counting up from the first landing")
		screens.h.advance(0.2)
		screens.h.finishTweens()
		T.equal(value.Text, "4.5K")
	end)

	test("the amount only fades at Coins, it does not slide away", function()
		local screens, sell = start()
		sell(3400)
		screens.h.advance(FEEDBACK.ShowSeconds)
		screens.h.tweens()[1].finish()
		local label = screens.gui(FEEDBACK.GuiName)[FEEDBACK.LabelName]
		T.equal(label.Body.Position.Y.Offset, 0)
		for _, tween in screens.h.tweens() do
			if tween.Instance == label.Body then
				T.equal(tween.Goal.Position.Y.Offset, 0, "no slide")
			end
		end
	end)

	test("the balance does not wait for a flight that never lands", function()
		local screens, sell, value = start()
		sell(3400)
		screens.set("Coins", 3500)
		screens.gui(FEEDBACK.GuiName)[FEEDBACK.LabelName]:Destroy()
		screens.h.advance(FEEDBACK.ShowSeconds + FEEDBACK.FlySeconds + FEEDBACK.LandingGrace)
		screens.h.finishTweens()
		T.equal(value.Text, "3.5K")
	end)

	test("a wrong amount shows nothing", function()
		local screens, sell = start()
		for _, bad in { -1, 0.5, 0 / 0, "5" } :: { any } do
			sell(bad)
		end
		T.equal(#screens.h.tweens(), 0)
	end)
end)
