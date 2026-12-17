--!strict
-- The symbol of the last used device (concept 3.2, 10.1; #42 ADR 0017). Pure, checked with the real
-- Config.Ui and Config.Tutorial. Where the symbols go: TutorialPlace.spec.

local T = require("../../TestKit")
local TutorialGlyphs = require("../../../src/client/Ui/TutorialGlyphs")
local Tutorial = require("../../../src/shared/Config/Tutorial")
local Ui = require("../../../src/shared/Config/Ui")

return T.suite("TutorialGlyphs", function(test)
	test("controls: W A S D on keyboard, the joystick on touch, the stick on gamepad", function()
		local keys = TutorialGlyphs.controls("KeyboardMouse", Tutorial.Glyphs) :: any
		T.equal(keys.kind, "Keys")
		T.equal(table.concat(keys.keys, ""), "WASD")
		T.equal(keys.press, "W")
		T.equal(TutorialGlyphs.controls("Touch", Tutorial.Glyphs).kind, "Joystick")
		local stick = TutorialGlyphs.controls("Gamepad", Tutorial.Glyphs) :: any
		T.equal(stick.kind, "Stick")
		T.equal(TutorialGlyphs.describe(stick), "Stick:L")
	end)

	test("menuKey: U on keyboard, D-pad right on gamepad, a tap on touch (Config.Ui.Keybinds)", function()
		local binds = Ui.Keybinds.Upgrades
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("KeyboardMouse", binds)), "Key:U")
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("Gamepad", binds)), "DPad:Right")
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("Touch", binds)), "Tap")
		-- A menu without a D-pad (Lobby button): gamepad falls back to a tap on the button.
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("Gamepad", Ui.Keybinds.Lobby)), "Tap")
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("Gamepad", { Toggle = { "ButtonY" } })), "Key:Y")
		T.equal(TutorialGlyphs.describe(TutorialGlyphs.menuKey("KeyboardMouse", nil)), "Tap")
	end)
end)
