--!strict
-- What the Simulator HUD does (ADR 0020 "Simulator HUD"): load hint, tooltips, badges, "+X".

local T = require("../../TestKit")
local Layout = require("../../../src/client/Ui/Layout")
local HudSetup = require("./HudSetup")
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

local PHONE = HudSetup.PHONE
local SMALL = HudSetup.SMALL
local SMALLEST = HudSetup.SMALLEST
local DESKTOP = HudSetup.DESKTOP
local SCREENS = HudSetup.SCREENS
local name = HudSetup.name
local start = HudSetup.start
local drawn = HudSetup.drawn
local longer = HudSetup.longer

-- A window of the test's own, where the real ones stand: what they show belongs to their features.
-- Returns its StatePanel.
local function ownWindow(screens: any, gui: any): any
	local components = screens.h.load("Client/Ui/Components")
	local window = components.window("TestWindow", "Test")
	window.root.Parent = gui
	screens.menu.register({
		id = "Test",
		root = window.root,
		setOpen = function(open: boolean)
			window.root.Visible = open
		end,
	})
	local state = components.StatePanel.new("State", 5)
	state.root.Parent = window.root
	return state
end

return T.suite("Ui Simulator HUD behaviour (#196)", function(test)
	test("the load hint: a panel with a warning sign, 14 px, also on the smallest phone", function()
		for _, s in SCREENS do
			local screens, gui = start(s, { DataLoadStatus = "Failed" })
			local hint = gui.LoadHint
			T.equal(hint.Visible, true)
			T.equal(hint.Line.IconSlot.Icon:GetAttribute("Icon"), "Warning")
			T.equal(hint.Line.Message.Text, Ui.Text.LoadFailed)
			T.isTrue(drawn(screens, hint.Line.Message) >= 14, `{name(s)}: {drawn(screens, hint.Line.Message)} px`)
			T.isTrue(drawn(screens, hint.Line.Message, longer(Ui.Text.LoadFailed)) >= 8, `{name(s)} +40 %`)
			T.equal(gui.Coins.Value.Text, Ui.Text.Missing)
			screens.set("DataLoadStatus", "Loaded")
			T.equal(hint.Visible, false)
		end
	end)

	test("beside a window too, the load hint is gone while there is a message", function()
		local screens, gui = start(HudSetup.PHONE, { DataLoadStatus = "Failed" })
		ownWindow(screens, gui)
		screens.menu.open("Test")
		T.equal(gui.LoadHint.Visible, true, "beside the window")
		local popups = screens.h.load("Client/Controllers/PopupController")
		local message = popups.message({ kind = "Failed", text = "Load failed. Back to the Lobby…" })
		T.equal(gui.LoadHint.Visible, false)
		message.close()
		screens.h.finishTweens()
		screens.h.fire(gui.Popup, "prop:Visible")
		T.equal(gui.LoadHint.Visible, true)
	end)

	test("a window over the load hint moves it beside, or shows the error itself", function()
		for _, s in SCREENS do
			local screens, gui = start(s, { DataLoadStatus = "Failed" })
			local hud = Layout.hud(s, Ui, #screens.menu.visibleButtons())
			local window = Layout.window(s, Ui).rect
			local meets = Layout.overlaps(hud.hint, window)
			T.equal(meets, s.touch, `{name(s)}: touch windows are docked at the hint`)
			local hint = gui.LoadHint
			local state = ownWindow(screens, gui)
			screens.menu.open("Test")
			T.equal(hint.Visible, true, `{name(s)}: the window has no error of its own`)
			T.isTrue(drawn(screens, hint.Line.Message) >= 14, `{name(s)}: {drawn(screens, hint.Line.Message)} px`)
			local x, y, width, height = screens.h.rect(hint)
			local r = { x = x, y = y, width = width, height = height }
			T.isTrue(not Layout.overlaps(r, window), `{name(s)}: clear of the window`)
			local zones = Layout.zones(s, Ui) :: any
			local others = { hud.coins, hud.ballSize, hud.zoneName, zones.joystick, zones.jump }
			for _, button in hud.menuButtons do
				table.insert(others, button)
			end
			for index, other in others do
				T.isTrue(not Layout.overlaps(r, other), `{name(s)}: part {index}`)
			end

			screens.menu.close("Test")
			state.show("Error", "x")
			T.equal(hint.Visible, true, `{name(s)} closed`)
			screens.menu.open("Test")
			T.equal(hint.Visible, not meets, `{name(s)}: the window says it`)
			screens.menu.close("Test")
			state.show("Loading")
			screens.menu.open("Test")
			T.equal(hint.Visible, true, `{name(s)}: loading is no error`)
		end
	end)

	test("a pop-up takes the place of the hint beside a window for its time", function()
		local screens, gui = start(SMALL, { DataLoadStatus = "Failed" })
		local popups = screens.h.load("Client/Controllers/PopupController")
		ownWindow(screens, gui)
		screens.menu.open("Test")
		popups.show("PetInventoryFull")
		screens.h.fire(gui.Popup, "prop:Visible")
		T.equal(gui.LoadHint.Visible, false)
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		screens.h.finishTweens()
		screens.h.fire(gui.Popup, "prop:Visible")
		T.equal(gui.LoadHint.Visible, true)
	end)

	test("an error that the open window shows later takes the hint away", function()
		local screens, gui = start(SMALL)
		local state = ownWindow(screens, gui)
		screens.menu.open("Test")
		screens.set("DataLoadStatus", "Failed")
		T.equal(gui.LoadHint.Visible, true)
		state.show("Error", "x") -- the window's own listener may run after the HUD's
		screens.h.advance(0)
		T.equal(gui.LoadHint.Visible, false)
	end)

	test("the size with its bar and goal, MAX! and the placeholders", function()
		local screens, gui = start(PHONE)
		local panel = gui.BallSize
		T.equal(panel.Value.Text, "1.8 m")
		T.equal(panel.ZoneProgress.Value.Text, "3.1 m")
		T.near(panel.ZoneProgress.Fill.Size.X.Scale, 1.8 / 3.125, 1e-6)
		T.equal(gui.ZoneName.Value.Text, "Alpine Hut")
		T.equal(panel.Caption.Text, Ui.Text.BallSize)
		screens.set("BallIsMax", true)
		T.equal(panel.Caption.Text, Ui.Text.BallSizeMax)
		screens.set("BallZone", nil)
		T.equal(panel.ZoneProgress.Value.Text, Ui.Text.ProgressPlaceholder)
		T.equal(gui.ZoneName.Value.Text, Ui.Text.ZoneNamePlaceholder)
		T.equal(panel.Caption.AutoLocalize and gui.ZoneName.Value.AutoLocalize, true, "words translate")
		T.equal(panel.Value.AutoLocalize or panel.ZoneProgress.Value.AutoLocalize, false, "numbers do not")
	end)

	test("menu buttons are icons with their name and key in the tooltip", function()
		local screens, gui = start(DESKTOP)
		local move = { UserInputType = screens.h.Enum.UserInputType.MouseMovement }
		for id, keys in { Upgrades = "U", Pets = "P", ZoneTeleport = "T", Lobby = "L" } do
			local button = gui:FindFirstChild(`{id}Button`)
			T.equal(button.Visible, true, id)
			T.equal(button.Text, "", `{id} has no text`)
			T.equal(button.IconSlot.Icon:GetAttribute("Icon"), id)
			screens.h.fire(button, "InputBegan", move)
			T.equal(gui.Tooltip.Label.Text, Ui.Text[id])
			T.equal(gui.Tooltip.Key.Text, keys)
			screens.h.fire(button, "InputEnded", move)
			T.equal(gui:FindFirstChild("Tooltip"), nil, `{id} tooltip is gone`)
		end
	end)

	test("the tooltip's key follows the device", function()
		local label = start(PHONE).h.load("Client/Ui/KeyLabel")
		T.equal(label.text("KeyboardMouse", Ui.Keybinds.Pets), "P")
		T.equal(label.text("Gamepad", Ui.Keybinds.Pets), UiTheme.DPadKeys.Left)
		T.equal(label.text("Gamepad", Ui.Keybinds.Upgrades), UiTheme.DPadKeys.Right)
		T.equal(label.text("Gamepad", Ui.Keybinds.Lobby), nil, "no D-pad direction")
		T.equal(label.text("Touch", Ui.Keybinds.Pets), nil)
	end)

	test("the button of the open window is marked, from any way to open it", function()
		local screens, gui = start(PHONE)
		T.equal(gui.PetsButton:GetAttribute("State"), "Normal")
		screens.menu.open("Pets")
		T.equal(gui.PetsButton:GetAttribute("State"), "Selected")
		T.equal(gui.UpgradesButton:GetAttribute("State"), "Normal")
		screens.h.fire(gui.PetsButton, "Activated")
		T.equal(screens.menu.isOpen("Pets"), false, "a press closes it again")
		T.equal(gui.PetsButton:GetAttribute("State"), "Normal")
	end)

	test("a badge shows until the player opens the content", function()
		local screens, gui = start(PHONE)
		T.equal(gui.PetsButton.Badge.Visible, false)
		screens.menu.setBadge("Pets", 3)
		screens.menu.setBadge("Lobby", true)
		T.equal(gui.PetsButton.Badge.Visible, true)
		T.equal(gui.PetsButton.Badge.Count.Text, "3")
		T.equal(gui.LobbyButton.Badge.Visible, true)
		screens.menu.open("Upgrades")
		T.equal(gui.PetsButton.Badge.Visible, true, "another window keeps it")
		screens.menu.open("Pets")
		T.equal(gui.PetsButton.Badge.Visible, false)
		screens.h.fire(gui.LobbyButton, "Activated")
		T.equal(gui.LobbyButton.Badge.Visible, false)
		T.throws(function()
			screens.menu.setBadge("Shop", 1)
		end, "unknown button")
	end)

	test("+X shows beside Coins where there is room, but not again after a flying amount", function()
		local screens, gui = start(PHONE)
		local gain = gui.Coins.Gain
		screens.set("Coins", 4634)
		T.equal(gain.Visible, true)
		T.equal(gain.Text, "+3.4K")
		T.isTrue(drawn(screens, gain) >= 18, "+X is readable")
		screens.h.finishTweens()
		T.equal(gui.Coins.Value.Text, "4.6K")
		screens.h.advance(UiTheme.Motion.GainShow)
		T.equal(gain.Visible, false)

		local tiny, tinyGui = start(SMALLEST)
		tiny.set("Coins", 9999)
		T.equal(tinyGui.Coins.Gain.Visible, false, "the Lobby button stands there")
	end)
end)
