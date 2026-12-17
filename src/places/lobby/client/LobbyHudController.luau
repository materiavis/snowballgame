--!strict
-- Lobby HUD (concept 10.2 and 6.5, #90 and #196, ADR 0020 "Lobby HUD"): Coins and Snow Coins top
-- left, the load hint top centre and the centre pop-up. No left-edge buttons yet: Shop (#62), Trade
-- (#49) and Settings (#91) only have their room in Layout.lobbyHud.
-- Display only, with the same rules as the Simulator: balances only while DataLoadStatus is
-- "Loaded", otherwise "–"; the hint only on "Failed" (Config.Ui.LoadHints). Coins, SnowCoins and
-- DataLoadStatus are player attributes written by the server on every server.
-- The ScreenGui has ResetOnSpawn off and this controller lives in PlayerScripts, so the HUD
-- survives the respawns of the Lobby (no floor yet, the character falls and respawns).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NumberFormat")) :: any

local Ui = Theme.Config

local STATUS_ATTRIBUTE = "DataLoadStatus"
-- Currency ids of Config.Currency, which are also the balance attribute names (ADR 0007) and the
-- icon names (Config.Images).
local COINS = "Coins"
local SNOW_COINS = "SnowCoins"

local LobbyHudController = {}

local function place(display: Components.CurrencyDisplay, rect: Layout.Rect, gain: Layout.Rect?)
	Components.place(display.root, rect)
	display.placeGain(if gain then gain.x - rect.x - rect.width else 0, gain and gain.width)
end

function LobbyHudController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbyHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud

	local function currency(id: string): Components.CurrencyDisplay
		local display = Components.CurrencyDisplay.new({
			name = id,
			icon = id,
			zIndex = Ui.ZIndex.Hud,
			format = NumberFormat.number,
			formatGain = NumberFormat.signed,
		})
		display.root.Parent = gui
		return display
	end
	local coins = currency(COINS)
	local snowCoins = currency(SNOW_COINS)
	local hint = Components.Hint.new("LoadHint", Ui.ZIndex.Hud)
	hint.root.Parent = gui

	PopupController.attach(gui)

	local function relayout()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local hud = Layout.lobbyHud(screen, Ui)
		place(coins, hud.coins, hud.coinsGain)
		place(snowCoins, hud.snowCoins, hud.snowCoinsGain)
		hint.layout(hud.hint, hud.scale)
		Components.scaleText(gui, hud.scale)
		local avoid = { hud.coins, hud.snowCoins }
		if hint.root.Visible then
			table.insert(avoid, hud.hint)
		end
		-- The pop-up of a reward never covers the amounts it talks about.
		local gains = {}
		for _, gain in { hud.coinsGain or false, hud.snowCoinsGain or false } :: { any } do
			if gain then
				table.insert(gains, gain)
			end
		end
		PopupController.place(screen, avoid, gains)
	end

	local function refresh()
		local status = player:GetAttribute(STATUS_ATTRIBUTE)
		coins.set(LoadStatus.balance(status, player:GetAttribute(COINS)))
		snowCoins.set(LoadStatus.balance(status, player:GetAttribute(SNOW_COINS)))
		hint.set(LoadStatus.hint(status, Ui))
	end
	-- The pop-ups keep clear of the hint only while it shows.
	hint.root:GetPropertyChangedSignal("Visible"):Connect(relayout)

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	for _, name in { STATUS_ATTRIBUTE, COINS, SNOW_COINS } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end

	refresh()
	gui.Parent = playerGui
	relayout()
end

return LobbyHudController
