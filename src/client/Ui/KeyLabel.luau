--!strict
-- The key a menu button's tooltip shows for the last used device (concept 3.2, ADR 0020). It asks
-- the module the hints use, so a hint and a tooltip always name the same key.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TutorialGlyphs = require(script.Parent:WaitForChild("TutorialGlyphs"))
local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UiTheme")) :: any

local KeyLabel = {}

-- "U", "D-pad →", or nil where there is no key: on touch, or a button without one for this device.
-- `binds` is a Config.Ui.Keybinds entry.
function KeyLabel.text(device: TutorialGlyphs.Device, binds: any): string?
	local glyph = TutorialGlyphs.menuKey(device, binds)
	if glyph.kind == "Key" then
		return glyph.label
	elseif glyph.kind == "DPad" then
		return UiTheme.DPadKeys[glyph.direction]
	end
	return nil
end

return table.freeze(KeyLabel)
