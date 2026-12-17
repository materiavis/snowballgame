--!strict
-- The "first sale" hint (concept 10.1, ADR 0017, 0025): a pulsing ring round the HUD's Upgrades button
-- with the key of the last used device on its corner (U, D-pad right), or a tapping hand on touch,
-- and an arrow where the place beside the button is free. The HUD is not changed: the button is
-- found by name (PlayerGui.SimulatorHud.UpgradesButton, ADR 0008), the places come from the same
-- Layout.hud, and the hint is drawn in the separate, inert TutorialHints layer with the same
-- insets. It keeps pop-ups away while it shows, and it hides while a window is open.

local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent.Parent
local Ui = Client:WaitForChild("Ui")
local Layout = require(Ui:WaitForChild("Layout"))
local TutorialGlyphs = require(Ui:WaitForChild("TutorialGlyphs"))
local TutorialHand = require(Ui:WaitForChild("TutorialHand"))
local TutorialPlace = require(Ui:WaitForChild("TutorialPlace"))
local Controllers = Client:WaitForChild("Controllers")
local MenuController = require(Controllers:WaitForChild("MenuController"))
local PopupController = require(Controllers:WaitForChild("PopupController"))

local HUD_NAME = "SimulatorHud"
local BUTTON_NAME = "UpgradesButton"
local BUTTON_ID = "Upgrades"
local POPUP_AREA = "TutorialUpgrades" -- name for PopupController.avoid

export type Options = {
	gui: ScreenGui,
	ui: any, -- Config.Ui
	tutorial: any, -- Config.Tutorial
	hud: Instance, -- PlayerGui
	getDevice: () -> string,
	onDeviceChanged: (fn: (device: string) -> ()) -> () -> (),
}

export type Hint = {
	setActive: (active: boolean) -> (),
	setWindowOpen: (open: boolean) -> (),
	isShown: () -> boolean,
}

local UpgradesHint = {}

function UpgradesHint.new(options: Options): Hint
	local gui = options.gui
	local display = options.tutorial.Display
	local active, windowOpen = false, false
	local parts: { TutorialHand.Handle } = {}
	local watched: GuiObject? = nil
	local connection: RBXScriptConnection? = nil

	local function button(): GuiObject?
		local hud = options.hud:FindFirstChild(HUD_NAME)
		local found = hud and hud:FindFirstChild(BUTTON_NAME)
		return if found and found:IsA("GuiObject") then found else nil
	end

	-- `changed`: the hint comes or goes now, so it moves; a redraw does not.
	local function draw(target: GuiObject?, changed: boolean)
		local wasShown = #parts > 0
		local size = gui.AbsoluteSize
		local ids = MenuController.visibleButtons()
		local index = table.find(ids, BUTTON_ID)
		local shows = active and not windowOpen and target ~= nil and target.Visible and size.X > 0 and size.Y > 0
		for _, part in parts do
			part.destroy(changed and not shows)
		end
		table.clear(parts)
		if not shows or index == nil then
			if wasShown then
				PopupController.avoid(POPUP_AREA, nil)
			end
			gui:SetAttribute("TutorialMenuGlyph", "")
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local hud = Layout.hud(screen, options.ui, #ids)
		local place = TutorialPlace.button(screen, hud, index, options.ui, display, Layout)
		local glyph = TutorialGlyphs.menuKey(options.getDevice() :: any, options.ui.Keybinds[BUTTON_ID])
		table.insert(parts, TutorialHand.pointAt(gui, place, hud.scale, changed))
		table.insert(parts, TutorialHand.menuKey(gui, glyph, place, hud.scale, changed))
		PopupController.avoid(POPUP_AREA, place.area)
		gui:SetAttribute("TutorialMenuGlyph", TutorialGlyphs.describe(glyph))
	end

	local function render(changed: boolean?)
		local target = button()
		if target ~= watched then
			watched = target
			if connection then
				connection:Disconnect()
				connection = nil
			end
			if target then
				connection = target:GetPropertyChangedSignal("Visible"):Connect(function()
					render()
				end)
			end
		end
		draw(target, changed == true)
	end

	local function redraw()
		if active then
			render()
		end
	end
	options.onDeviceChanged(redraw)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(redraw)
	-- Another button can take the place beside this one.
	MenuController.onButtonsChanged(redraw)
	-- The HUD may start after the hints.
	options.hud.ChildAdded:Connect(redraw)

	return {
		setActive = function(value: boolean)
			if value ~= active then
				active = value
				render(true)
			end
		end,
		setWindowOpen = function(value: boolean)
			if value ~= windowOpen then
				windowOpen = value
				render(true)
			end
		end,
		isShown = function(): boolean
			return #parts > 0
		end,
	}
end

return table.freeze(UpgradesHint)
