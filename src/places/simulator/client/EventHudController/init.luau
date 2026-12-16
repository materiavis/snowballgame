--!strict
-- Event countdown and effects (concept 7.11, #46, ADR 0019). Display only: the server decides
-- the schedule and the effects (EventService) and writes the state as attributes with
-- server-time timestamps on ReplicatedStorage[Config.Events.StateFolderName]. This controller
-- sends nothing; it counts down against workspace:GetServerTimeNow().
--
-- Top right, under the top row: "Next: <event>" with the time until it, and one row per
-- running event with its effect and the time left (an extra Fresh Snow names its buyer).
-- While an event runs, snow falls around the camera (Snowfall). The announcements are the
-- server's centre pop-ups (PopupService, until AnnouncementService #50).
--
-- Read-only playtest handles on PlayerGui.EventHud: NextEvent (kind), NextCaption, NextValue,
-- NextInSeconds (whole seconds, rounded up), ActiveEvents ("FreshSnow,GoldenSnow"), ActiveText
-- (captions and values of the running rows) and Snowfall (kinds with falling snow).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local EventsConfig = require(Config:WaitForChild("Events")) :: any
local EconomyConfig = require(Config:WaitForChild("Economy")) :: any

local EventView = require(script:WaitForChild("EventView"))
local Snowfall = require(script:WaitForChild("Snowfall"))

local Ui = Theme.Config

local GUI_NAME = "EventHud"
local NEXT_ROW = "Next"

local EventHudController = {}

local started = false

function EventHudController.Start()
	if started then
		return
	end
	started = true

	local kinds: { string } = EventsConfig.Kinds
	local multipliers = {
		FreshSnow = EventsConfig.FreshSnowGrowthMultiplier,
		GoldenSnow = EconomyConfig.SellMultipliedBonuses[EventsConfig.GoldenSnowSellBonus],
	}
	local snowfall = Snowfall.new(EventsConfig.Snowfall, {
		FreshSnow = EventsConfig.Snowfall.FreshColourRGB,
		GoldenSnow = EventsConfig.Snowfall.GoldenColourRGB,
	}, kinds)

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	-- The same insets as the Simulator HUD, so the rows line up with its top row.
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud

	local panels: { [string]: Components.ValuePanel } = {}
	for _, name in { NEXT_ROW, table.unpack(kinds) } do
		local panel = Components.valuePanel(name, "")
		-- Captions carry a filled-in name or number, so neither label is auto-translated.
		panel.caption.AutoLocalize = false
		panel.value.AutoLocalize = false
		panel.frame.Visible = false
		panel.frame.Parent = gui
		panels[name] = panel
	end
	gui.Parent = playerGui

	local folder = ReplicatedStorage:WaitForChild(EventsConfig.StateFolderName)
	local lastRows = ""

	local function relayout(order: { string })
		local size = gui.AbsoluteSize
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local rects = EventView.layout(Layout, screen, Ui, #order)
		-- The HUD's own panel padding (SimulatorHudController).
		local padding = Layout.px(Ui.Window.Padding, Layout.scale(screen, Ui)) // 2
		for index, name in order do
			Components.placeValuePanel(panels[name], rects[index], padding)
		end
		Components.scaleText(gui, Layout.scale(screen, Ui))
	end

	local function refresh()
		local state = EventView.read(function(name: string): any
			return folder:GetAttribute(name)
		end, kinds)
		local now = Workspace:GetServerTimeNow()
		local view = EventView.build(state, now, kinds, Ui.Text, multipliers)

		local order: { string } = {}
		local nextRow = view.next
		local nextPanel = panels[NEXT_ROW]
		nextPanel.frame.Visible = nextRow ~= nil
		if nextRow then
			table.insert(order, NEXT_ROW)
			nextPanel.caption.Text = nextRow.caption
			nextPanel.value.Text = nextRow.value
		end
		local running: { [string]: boolean } = {}
		local activeNames, activeText = {}, {}
		for _, row in view.active do
			running[row.kind] = true
			table.insert(order, row.kind)
			table.insert(activeNames, row.kind)
			table.insert(activeText, `{row.caption} {row.value}`)
			local panel = panels[row.kind]
			panel.caption.Text = row.caption
			panel.value.Text = row.value
		end
		for _, kind in kinds do
			panels[kind].frame.Visible = running[kind] == true
			snowfall.setActive(kind, running[kind] == true)
		end

		local key = table.concat(order, ",")
		if key ~= lastRows then
			lastRows = key
			relayout(order)
		end

		gui:SetAttribute("NextEvent", if nextRow then nextRow.kind else "")
		gui:SetAttribute("NextCaption", if nextRow then nextRow.caption else "")
		gui:SetAttribute("NextValue", if nextRow then nextRow.value else "")
		gui:SetAttribute("NextInSeconds", if nextRow then math.max(0, math.ceil(nextRow.seconds)) else -1)
		gui:SetAttribute("ActiveEvents", table.concat(activeNames, ","))
		gui:SetAttribute("ActiveText", table.concat(activeText, " | "))
		gui:SetAttribute("Snowfall", table.concat(snowfall.activeKinds(), ","))
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		lastRows = ""
		refresh()
	end)
	folder.AttributeChanged:Connect(refresh)

	task.spawn(function()
		while gui.Parent do
			refresh()
			task.wait(Ui.EventHud.RefreshInterval)
		end
	end)
end

return EventHudController
