--!strict
-- The "how to move" hint shared by the Lobby (LobbyMove) and the Simulator (ZoneMove): a hand on the
-- symbol of the last used device (W A S D, the touch joystick or the gamepad stick; concept 3.2,
-- 10.1; ADR 0017, 0025). Redrawn when the device changes or the screen is resized. Writes
-- `TutorialGlyph` and `TutorialDevice` on the hint ScreenGui for the playtest.

local UserInputService = game:GetService("UserInputService")

local Layout = require(script.Parent:WaitForChild("Layout"))
local TutorialGlyphs = require(script.Parent:WaitForChild("TutorialGlyphs"))
local TutorialHand = require(script.Parent:WaitForChild("TutorialHand"))
local TutorialPlace = require(script.Parent:WaitForChild("TutorialPlace"))

export type Options = {
	gui: ScreenGui,
	ui: any, -- Config.Ui
	tutorial: any, -- Config.Tutorial
	getDevice: () -> string,
	onDeviceChanged: (fn: (device: string) -> ()) -> () -> (),
}

export type Controls = { setVisible: (visible: boolean) -> (), destroy: () -> () }

local TutorialControls = {}

function TutorialControls.new(options: Options): Controls
	local gui = options.gui
	local visible = false
	local current: TutorialHand.Handle? = nil

	local function clear(animated: boolean?)
		if current then
			current.destroy(animated)
			current = nil
		end
	end

	-- `changed`: the hint comes or goes now, so it moves; a redraw does not.
	local function render(changed: boolean?)
		local device = options.getDevice()
		clear(changed and not visible)
		gui:SetAttribute("TutorialDevice", device)
		if not visible then
			gui:SetAttribute("TutorialGlyph", "")
			return
		end
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local screen = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled or device == "Touch" }
		local glyph = TutorialGlyphs.controls(device :: any, options.tutorial.Glyphs)
		local place = TutorialPlace.controls(glyph.kind, screen, options.ui, options.tutorial.Display, Layout)
		current = TutorialHand.controls(gui, glyph, place, changed == true)
		gui:SetAttribute("TutorialGlyph", TutorialGlyphs.describe(glyph))
	end

	local disconnectDevice = options.onDeviceChanged(function()
		render()
	end)
	local resized = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		render()
	end)

	return {
		setVisible = function(value: boolean)
			if value ~= visible then
				visible = value
				render(true)
			end
		end,
		destroy = function()
			disconnectDevice()
			resized:Disconnect()
			clear()
		end,
	}
end

return table.freeze(TutorialControls)
