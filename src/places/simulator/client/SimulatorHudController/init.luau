--!strict
-- Simulator HUD (concept 10.2, issues #35, #90 and #196, ADR 0008): Coins top left, ball size top
-- centre with the progress bar to the zone maximum and the zone name under it (BallPanel), menu
-- buttons down the left edge, the load hint and the centre pop-up.
-- Display only. Coins, DataLoadStatus, BallSizeMetres, BallIsMax and BallZone are player
-- attributes written by the server on every server (CurrencyService, DataService, BallService);
-- this controller reads them and never decides a value. The zone maximum comes from the shared
-- zone formula for the published zone.
-- Left-edge buttons are drawn for what MenuController.registerButton holds: Upgrades here,
-- Pets (#41), Zonen-Teleport (#39) and Lobby (Travel follow-up) once their features register. They
-- show an icon; the name and the key are in the tooltip.
-- The Upgrades window content is UpgradesPanel (#36, ADR 0010). It opens with U, the left-edge
-- button, D-pad right and an upgrade stand's prompt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local BallSize = require(UiFolder:WaitForChild("BallSize"))
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local KeyLabel = require(UiFolder:WaitForChild("KeyLabel"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local ZoneProgress = require(UiFolder:WaitForChild("ZoneProgress"))
local Controllers = Client:WaitForChild("Controllers")
local InputController = require(Controllers:WaitForChild("InputController"))
local MenuController = require(Controllers:WaitForChild("MenuController"))
local PopupController = require(Controllers:WaitForChild("PopupController"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BallConfig = require(Shared:WaitForChild("Config"):WaitForChild("Ball")) :: any
local MapConfig = require(Shared:WaitForChild("Config"):WaitForChild("Map")) :: any
local ZonesConfig = require(Shared:WaitForChild("Config"):WaitForChild("Zones")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any
local SaleController = require(script.Parent:WaitForChild("SaleController"))
local BallPanel = require(script:WaitForChild("BallPanel"))
local LoadHint = require(script:WaitForChild("LoadHint"))
local TestButtons = require(script:WaitForChild("TestButtons"))
local UpgradesPanel = require(script:WaitForChild("UpgradesPanel"))

local Ui = Theme.Config

local UPGRADES_WINDOW = "Upgrades"
local COINS_ATTRIBUTE = "Coins"
local STATUS_ATTRIBUTE = "DataLoadStatus"

local SimulatorHudController = {}

function SimulatorHudController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "SimulatorHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud

	local coins = Components.CurrencyDisplay.new({
		name = "Coins",
		icon = "Coins",
		zIndex = Ui.ZIndex.Hud,
		format = NumberFormat.number,
		formatGain = NumberFormat.signed,
	})
	coins.root.Parent = gui
	-- A sale counts up when its amount lands here.
	SaleController.onFlight(coins.hold)
	local ballPanel = BallPanel.new(gui)

	-- One button per Config.Ui.LeftButtons id, hidden until MenuController holds a registration
	-- for it. Named "<id>Button" (UpgradesButton, PetsButton, ZoneTeleportButton, LobbyButton).
	local menuButtons: { [string]: Components.IconButton } = {}
	for _, id in Ui.LeftButtons do
		local button = Components.IconButton.new({
			name = `{id}Button`,
			icon = id,
			label = Ui.Text[id],
			zIndex = Ui.ZIndex.Hud + 1,
			key = function(): string?
				return KeyLabel.text(InputController.getDevice(), Ui.Keybinds[id])
			end,
			onKeyChanged = function(changed: (hide: boolean?) -> ())
				return InputController.onChanged(function(device)
					changed(device == "Touch")
				end)
			end,
		})
		button.root.Visible = false
		button.onActivated(function()
			MenuController.activateButton(id)
		end)
		button.root.Parent = gui
		menuButtons[id] = button
	end

	local window = Components.window("UpgradesWindow", Ui.Text.Upgrades)
	local upgrades = UpgradesPanel.build(window.content)
	window.root.Parent = gui

	PopupController.attach(gui)
	local hint = LoadHint.new(gui, gui:WaitForChild("Popup") :: GuiObject)

	local function refreshWindows()
		for id, button in menuButtons do
			-- A window under another one keeps a quieter mark: its button brings it back.
			button.setState(
				if MenuController.isButtonOnTop(id)
					then "Selected"
					elseif MenuController.isButtonOpen(id) then "Behind"
					else "Normal"
			)
		end
		hint.setWindow(MenuController.topRoot())
	end

	local function relayout()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local visible = MenuController.visibleButtons()
		local hud = Layout.hud(screen, Ui, #visible)
		Components.place(coins.root, hud.coins)
		local gain = hud.gain
		coins.placeGain(if gain then gain.x - hud.coins.x - hud.coins.width else 0, gain and gain.width)
		ballPanel.layout(hud)
		local avoid = { hud.coins, hud.ballSize, hud.zoneName }
		for id, button in menuButtons do
			local index = table.find(visible, id)
			if index then
				Components.place(button.root, hud.menuButtons[index])
				button.setBadge(MenuController.badge(id))
				table.insert(avoid, hud.menuButtons[index])
			end
			-- Only on a change: the tooltip goes with it.
			if button.root.Visible ~= (index ~= nil) then
				button.root.Visible = index ~= nil
			end
		end
		Components.scaleText(gui, hud.scale)
		hint.layout(screen, hud, avoid)
		table.insert(avoid, hud.hint)
		PopupController.place(screen, avoid)
		local windowLayout = Layout.window(screen, Ui)
		Components.applyWindow(window, windowLayout, hud.scale)
		refreshWindows()
		-- Same content width as Components.applyWindow.
		upgrades.layout(math.max(0, windowLayout.rect.width - 2 * windowLayout.padding), hud.button, hud.scale)
	end

	local function refreshBalances()
		local status = player:GetAttribute(STATUS_ATTRIBUTE)
		coins.set(LoadStatus.balance(status, player:GetAttribute(COINS_ATTRIBUTE)))
		hint.set(LoadStatus.hint(status, Ui))
		-- The open window may only show its error after this.
		task.defer(hint.refresh)
	end

	local function refreshBallSize()
		local metres = player:GetAttribute(BallConfig.PlayerSizeMetresAttribute)
		local zone = player:GetAttribute(BallConfig.PlayerZoneAttribute)
		local caption, isMax = BallSize.caption(player:GetAttribute(BallConfig.PlayerIsMaxAttribute), Ui)
		ballPanel.set(caption, isMax, BallSize.valueText(metres, NumberFormat.size, Ui))
		ballPanel.setProgress(
			ZoneProgress.fraction(metres, zone, Formulas.Zones),
			ZoneProgress.goalText(metres, zone, Formulas.Zones, NumberFormat.size, Ui)
		)
		ballPanel.setZone(ZoneProgress.zoneName(zone, ZonesConfig.Names, Formulas.Zones, Ui))
	end

	MenuController.register({
		id = UPGRADES_WINDOW,
		root = window.root,
		selection = window.close,
		setOpen = function(open: boolean)
			window.root.Visible = open
		end,
	})
	-- U, D-pad right and the button come from the left-edge registry (Config.Ui.Keybinds.Upgrades).
	MenuController.registerButton({ id = UPGRADES_WINDOW, window = UPGRADES_WINDOW })
	window.close.Activated:Connect(function()
		MenuController.close(UPGRADES_WINDOW)
	end)
	-- An upgrade stand opens the same window as U (ADR 0009). The server owns the prompt; it
	-- changes nothing by itself.
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if CollectionService:HasTag(prompt, MapConfig.UpgradeStand.PromptTag) then
			MenuController.open(UPGRADES_WINDOW)
		end
	end)

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	MenuController.onButtonsChanged(relayout)
	MenuController.onWindowsChanged(refreshWindows)
	PopupController.onMessageChanged(hint.setMessage)
	player:GetAttributeChangedSignal(COINS_ATTRIBUTE):Connect(refreshBalances)
	player:GetAttributeChangedSignal(STATUS_ATTRIBUTE):Connect(refreshBalances)
	for _, name in
		{ BallConfig.PlayerSizeMetresAttribute, BallConfig.PlayerIsMaxAttribute, BallConfig.PlayerZoneAttribute }
	do
		player:GetAttributeChangedSignal(name):Connect(refreshBallSize)
	end

	refreshBalances()
	refreshBallSize()
	gui.Parent = playerGui
	relayout()
	TestButtons.start(player)
end

return SimulatorHudController
