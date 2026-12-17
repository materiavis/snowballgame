--!strict
-- Count-up, gain and badge rules, and button states (ADR 0020).

local T = require("../../TestKit")
local ButtonState = require("../../../src/client/Ui/ButtonState")
local DisplayMath = require("../../../src/client/Ui/DisplayMath")
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

return T.suite("Ui DisplayMath and ButtonState", function(test)
	test("the first balance appears at once, later ones count", function()
		T.equal(DisplayMath.shouldCount(nil, 100), false)
		T.equal(DisplayMath.shouldCount(100, nil), false)
		T.equal(DisplayMath.shouldCount(100, 100), false)
		T.equal(DisplayMath.shouldCount(100, 50), true)
		T.equal(DisplayMath.shouldCount(0, 0 / 0), false)
		T.equal(DisplayMath.shouldCount(0, math.huge), false)
	end)

	test("only growth is a gain", function()
		T.equal(DisplayMath.gain(nil, 100), nil)
		T.equal(DisplayMath.gain(100, 40), nil)
		T.equal(DisplayMath.gain(100, 140), 40)
	end)

	test("a counted value stays between the two balances", function()
		T.equal(DisplayMath.counted(55.9, 10, 100), 55)
		T.equal(DisplayMath.counted(120, 10, 100), 100)
		T.equal(DisplayMath.counted(5, 10, 100), 10)
		T.equal(DisplayMath.counted(55.9, 100, 10), 55)
	end)

	test("badge: nothing, a dot, a number, 99+", function()
		local function shown(value: any): string
			local visible, text = DisplayMath.badge(value, 99)
			return if visible then `[{text}]` else "-"
		end
		T.equal(shown(nil), "-")
		T.equal(shown(false), "-")
		T.equal(shown(0), "-")
		T.equal(shown(-3), "-")
		T.equal(shown(true), "[]")
		T.equal(shown(7), "[7]")
		T.equal(shown(99), "[99]")
		T.equal(shown(100), "[99+]")
	end)

	test("only normal and selected buttons act", function()
		T.equal(ButtonState.accepts("Normal"), true)
		T.equal(ButtonState.accepts("Selected"), true)
		T.equal(ButtonState.accepts("Waiting"), false)
		T.equal(ButtonState.accepts("Disabled"), false)
	end)

	test("each state looks different", function()
		local function look(state: any, hover: boolean, pressed: boolean): string
			local l = ButtonState.look(UiTheme.Buttons, "Primary", state, hover, pressed)
			return `{l.face}/{l.text}/{l.stroke}/{l.strong}/{l.lip}/{l.shade}`
		end
		local normal = look("Normal", false, false)
		T.isTrue(look("Normal", true, false) ~= normal, "hover")
		T.isTrue(look("Normal", true, true) ~= look("Normal", true, false), "pressed")
		T.isTrue(look("Selected", false, false) ~= normal, "selected")
		T.isTrue(look("Disabled", false, false) ~= normal, "disabled")
		T.equal(look("Waiting", true, true), look("Waiting", false, false), "waiting does not react")
	end)

	test("an unknown variant is an error", function()
		T.throws(function()
			ButtonState.look(UiTheme.Buttons, "Pink", "Normal", false, false)
		end, "UiTheme.Buttons")
	end)
end)
