--!strict
-- The chances card at the prompt: name, price, chances and a message at a fixed place on the
-- screen, clear of the HUD and the touch controls (EggLayout.dock). It takes no input; the prompt is
-- the only way to buy. While it shows, pop-ups stay clear of it.
--
-- Playtest handles: PlayerGui.EggStationCard (attributes EggIndex while it shows, CoversEvents) with
-- Card.Body.Header.{Title, Price}, Card.Body.Odds.<Rarity> and Card.Body.Message.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local EggCard = require(script.Parent:WaitForChild("EggCard"))
local EggLayout = require(script.Parent:WaitForChild("EggLayout"))
local EggStationView = require(script.Parent:WaitForChild("EggStationView"))

local Ui = Theme.Config
local Config = PetUi.EggStation

local AVOID = "EggStationCard"

export type Content = {
	egg: number,
	title: string,
	price: string,
	canBuy: boolean,
	rows: { EggStationView.OddsRow },
	message: EggStationView.Message?,
}
export type Dock = {
	gui: ScreenGui,
	screen: () -> Layout.Screen,
	show: (content: Content) -> (),
	hide: () -> (),
	-- The egg whose full chances are on the screen right now.
	shownEgg: () -> number?,
	nudge: () -> (),
}

local EggDock = {}

function EggDock.new(playerGui: Instance, onLayout: (screen: Layout.Screen) -> ()): Dock
	local gui = Instance.new("ScreenGui")
	gui.Name = "EggStationCard"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud
	local card = EggCard.new("Card", Ui.ZIndex.Hud, true)
	card.root.Visible = false
	card.root.Parent = gui

	local rows: { EggStationView.OddsRow }? = nil
	local messageKey = ""
	local egg: number? = nil

	local function screen(): Layout.Screen
		local size = gui.AbsoluteSize
		return { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
	end

	local function yieldTo(covers: boolean)
		gui:SetAttribute("CoversEvents", covers)
		for _, name in Config.Dock.YieldingGuis do
			local other = playerGui:FindFirstChild(name)
			if other and other:IsA("ScreenGui") then
				other.Enabled = not covers
			end
		end
	end

	local function layout()
		local size = screen()
		if size.width <= 0 or size.height <= 0 or rows == nil then
			return
		end
		local scale = Layout.scale(size, Ui)
		local full = EggLayout.card(Layout, scale, 0, #rows, true, false, false, Config.Card)
		local compact = EggLayout.card(Layout, scale, 0, #rows, true, false, true, Config.Card)
		local dock = EggLayout.dock(Layout, size, Ui, full.height + full.messageHeight, compact.height, Config.Dock)
		card.layout(dock.rect.x, dock.rect.y, dock.rect.width, scale, false, dock.compact)
		local isShown = egg ~= nil
		PopupController.avoid(AVOID, if isShown then dock.rect else nil)
		yieldTo(isShown and dock.coversEvents)
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		layout()
		onLayout(screen())
	end)
	gui.Parent = playerGui

	return table.freeze({
		gui = gui,
		screen = screen,
		show = function(content: Content)
			local changed = rows ~= content.rows or egg ~= content.egg
			if rows ~= content.rows then
				rows = content.rows
				card.setRows(content.rows)
			end
			card.setHeader(content.title, content.price, content.canBuy)
			-- Only on a change, so the spinner does not start again.
			local message = content.message
			local key = if message then `{message.kind}:{message.text}` else ""
			if key ~= messageKey then
				messageKey = key
				card.setMessage(message)
			end
			card.root.Visible = true
			if changed then
				egg = content.egg
				gui:SetAttribute("EggIndex", egg)
				layout()
			end
		end,
		hide = function()
			if egg ~= nil then
				egg = nil
				gui:SetAttribute("EggIndex", nil)
				card.root.Visible = false
				layout()
			end
		end,
		shownEgg = function(): number?
			return if card.root.Visible and rows and #rows > 0 then egg else nil
		end,
		nudge = card.nudge,
	})
end

return table.freeze(EggDock)
