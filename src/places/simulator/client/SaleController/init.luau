--!strict
-- Sale feedback (concept 7.5, ADR 0012): "+3.4K" that flies to the Coins display. Display only.
-- The server sells and credits the coins; it fires SaleResult with the whole coins of one sale,
-- and this controller shows them with NumberFormat.signed, as a pop-up with the coin icon
-- (Components.Popup), then flies it to PlayerGui.SimulatorHud.Coins. The HUD takes the balance from
-- the Coins attribute itself; onFlight only tells it when to start counting up.
--
-- The label lives in its own ScreenGui (Config.Sell.Feedback.GuiName) with the HUD's insets, so
-- its coordinates match the Coins panel. Read-only playtest handles on that gui: SaleFlights,
-- LastSaleCoins, LastSaleText, LastSaleTarget ("Coins" or "None") and LastSaleArrived (the
-- label's centre ended inside the Coins panel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local SellConfig = require(Shared:WaitForChild("Config"):WaitForChild("Sell")) :: any
local NetConfig = require(Shared:WaitForChild("Config"):WaitForChild("Net")) :: any

local FlightPath = require(script:WaitForChild("FlightPath"))

local Ui = Theme.Config
local Feedback = SellConfig.Feedback

local REMOTE = "SaleResult"

local SaleController = {}

local started = false
local flights = 0
local underWay = 0
local listeners: { (flying: boolean) -> () } = {}

local function isCoins(value: any): boolean
	return type(value) == "number"
		and value == value
		and value >= 0
		and value <= NetConfig.Sale.MaxCoins
		and value % 1 == 0
end

local function feedbackGui(playerGui: Instance): ScreenGui
	local existing = playerGui:FindFirstChild(Feedback.GuiName)
	if existing and existing:IsA("ScreenGui") then
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = Feedback.GuiName
	gui.ResetOnSpawn = false
	-- The same insets as the Simulator HUD, so AbsolutePositions are in the same space.
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Feedback.DisplayOrder
	gui:SetAttribute("SaleFlights", 0)
	gui.Parent = playerGui
	return gui
end

local function coinsPanel(playerGui: Instance): GuiObject?
	local hud = playerGui:FindFirstChild(Feedback.HudGuiName)
	local panel = hud and hud:FindFirstChild(Feedback.CoinsPanelName)
	return if panel and panel:IsA("GuiObject") then panel else nil
end

-- Tells the HUD when an amount is on its way (true) and when the last one landed (false).
local function announce(change: number)
	local before = underWay
	underWay += change
	local flying = underWay > 0
	if flying == (before > 0) then
		return
	end
	for _, listener in table.clone(listeners) do
		task.spawn(listener, flying)
	end
end

local function fly(coins: number)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = feedbackGui(playerGui)
	local size = gui.AbsoluteSize
	local scale = Layout.scale({ width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }, Ui)

	local popup = Components.Popup.new(Feedback.LabelName, Ui.ZIndex.Popup)
	local root = popup.root
	local text = NumberFormat.signed(coins)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	local from = FlightPath.start(size.X, size.Y, Feedback.StartYFraction)
	root.Position = UDim2.fromOffset(from.x, from.y)
	root:SetAttribute("Coins", coins)
	-- It shrinks round its centre on the way, with everything in it.
	local shrink = Instance.new("UIScale")
	shrink.Name = "FlightScale"
	shrink.Parent = root
	root.Parent = gui
	popup.limit(Layout.px(Feedback.Width, scale), Layout.px(Feedback.Height, scale), scale)
	popup.show({ kind = "Gain", text = text, textSize = Feedback.TextSize, autoLocalize = false }, true)

	flights += 1
	gui:SetAttribute("SaleFlights", flights)
	gui:SetAttribute("LastSaleCoins", coins)
	gui:SetAttribute("LastSaleText", text)
	gui:SetAttribute("LastSaleArrived", false)

	local landed = false
	local function land()
		if not landed then
			landed = true
			announce(-1)
		end
	end
	if coinsPanel(playerGui) then
		announce(1)
		-- Whatever happens to the label, the balance never waits longer than the flight.
		task.delay(Feedback.ShowSeconds + Feedback.FlySeconds + Feedback.LandingGrace, land)
	end

	task.delay(Feedback.ShowSeconds, function()
		if root.Parent == nil then
			land()
			return
		end
		-- Read the panel now: the HUD may have relaid out since the sale.
		local panel = coinsPanel(playerGui)
		local target = if panel
			then FlightPath.target(
				panel.AbsolutePosition.X,
				panel.AbsolutePosition.Y,
				panel.AbsoluteSize.X,
				panel.AbsoluteSize.Y,
				gui.AbsolutePosition.X,
				gui.AbsolutePosition.Y
			)
			else { x = from.x, y = 0 }
		gui:SetAttribute("LastSaleTarget", if panel then Feedback.CoinsPanelName else "None")
		popup.freeze()
		local info = TweenInfo.new(Feedback.FlySeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local tween = TweenService:Create(root, info, { Position = UDim2.fromOffset(target.x, target.y) })
		TweenService:Create(shrink, info, { Scale = Feedback.EndScale }):Play()
		tween.Completed:Connect(function()
			if panel and panel.Parent then
				local centre = root.AbsolutePosition + root.AbsoluteSize / 2
				local arrived = FlightPath.inside(
					{ x = centre.X, y = centre.Y },
					panel.AbsolutePosition.X,
					panel.AbsolutePosition.Y,
					panel.AbsoluteSize.X,
					panel.AbsoluteSize.Y
				)
				gui:SetAttribute("LastSaleArrived", arrived)
			end
			land()
			popup.hide(Feedback.FadeSeconds, function()
				root:Destroy()
			end)
		end)
		tween:Play()
	end)
end

-- Calls fn(true) when a sale amount starts towards the Coins display and fn(false) when it lands,
-- with several at once when the last one lands.
-- The HUD holds its count-up in between. Nothing is called without a Coins display.
function SaleController.onFlight(fn: (flying: boolean) -> ())
	table.insert(listeners, fn)
end

function SaleController.Start()
	if started then
		return
	end
	started = true
	local remote = Net.waitForRemote(REMOTE) :: any
	remote.OnClientEvent:Connect(function(coins: any)
		if isCoins(coins) then
			fly(coins)
		end
	end)
end

return SaleController
