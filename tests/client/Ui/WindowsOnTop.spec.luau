--!strict
-- Only the window on top is drawn (ADR 0028): every pair of the four real windows, with the buttons,
-- keys, X, gamepad B and the controller selection a player has. Headless, see RobloxHarness.

local T = require("../../TestKit")
local ScreenHarness = require("./ScreenHarness")
local Ui = require("../../../src/shared/Config/Ui") :: any
local roblox = require("@lune/roblox") :: any

local PC = { width = 1920, height = 1080, touch = false }
local LOADED = { DataLoadStatus = "Loaded", Coins = 4120, ZonesUnlocked = "1,2", BallZone = 1 }
local WINDOWS = {
	Upgrades = { gui = "SimulatorHud", root = "UpgradesWindow" },
	Pets = { gui = "PetsHud", root = "PetsWindow" },
	ZoneTeleport = { gui = "ZoneHud", root = "ZoneTeleportWindow" },
	ZoneUnlock = { gui = "ZoneHud", root = "ZoneUnlockWindow" },
}

local function start(device: string?, size: any?): any
	local barriers: any = nil
	local stubs: { [string]: any } = {
		["src/places/simulator/client/ZoneController/Barriers.luau"] = {
			start = function(callbacks: any)
				barriers = callbacks
			end,
		},
	}
	if device then
		stubs["src/client/Controllers/InputController.luau"] = {
			getDevice = function()
				return device
			end,
			onChanged = function()
				return function() end
			end,
		}
	end
	local s = ScreenHarness.start("simulator", size or PC, LOADED, nil, stubs)
	local self: any = { s = s, menu = s.menu, h = s.h }
	function self.root(id: string): any
		return s.gui(WINDOWS[id].gui)[WINDOWS[id].root]
	end
	function self.open(id: string)
		if id == "ZoneUnlock" then
			barriers.openWindow(3, 1200)
		else
			s.menu.open(id)
		end
	end
	function self.key(action: string)
		s.bound[action]("", s.h.Enum.UserInputState.Begin)
	end
	function self.selected(): any
		return s.h.services.GuiService.SelectedObject
	end
	-- Exactly this window is on the screen, at once and after every animation.
	function self.only(id: string?, where: string)
		for _ = 1, 2 do
			for other in WINDOWS do
				T.equal(self.root(other).Visible, other == id, `{where}: {other}`)
			end
			T.equal(s.menu.top(), id, `{where}: top`)
			s.h.finishTweens()
		end
		if id then
			T.equal(self.root(id).OpenScale.Scale, 1, where)
			T.equal(self.root(id).Interactable, true, where)
		end
	end
	return self
end

local function pairsOfWindows(run: (first: string, second: string, where: string) -> ())
	for first in WINDOWS do
		for second in WINDOWS do
			if first ~= second then
				run(first, second, `{first}, then {second}`)
			end
		end
	end
end

return T.suite("Windows on top of each other (ADR 0028)", function(test)
	test("a second window hides the first, closing it brings the first one back", function()
		local w = start()
		pairsOfWindows(function(first, second, where)
			w.open(first)
			w.only(first, where)
			w.open(second)
			w.only(second, where)
			T.equal(w.menu.isOpen(first), true, `{where}: the hidden one is open`)
			w.h.fire(w.root(second).Close, "Activated")
			w.only(first, `{where}, X`)
			w.open(second)
			w.key("MenuCloseTop")
			w.only(first, `{where}, B closes the visible one`)
			w.key("MenuCloseTop")
			T.equal(w.menu.top(), nil, where)
			w.h.finishTweens()
			w.only(nil, `{where}, all closed`)
		end)
	end)

	test("the hidden window keeps its state: it is neither closed nor opened again", function()
		local w = start()
		pairsOfWindows(function(first, second, where)
			w.open(first)
			w.h.finishTweens()
			local root = w.root(first)
			local changes = 0
			local scroll: any = nil
			for _, item in root:GetDescendants() do
				if item:IsA("ScrollingFrame") then
					scroll = item
				end
			end
			local place = roblox.Vector2.new(0, 90)
			if scroll then
				scroll.CanvasPosition = place
			end
			local disconnect = w.menu.onWindowsChanged(function(anyOpen: boolean)
				changes += 1
				T.equal(anyOpen, true, `{where}: a window is open all the time`)
			end)
			w.open(second)
			w.menu.close(second)
			T.equal(changes, 2, where)
			if scroll then
				T.equal(scroll.CanvasPosition, place, `{where}: scroll position`)
			end
			disconnect()
			w.menu.close(first)
			w.h.finishTweens()
		end)
	end)

	test("key and button of a hidden window bring it to the top, and close it only there", function()
		for id, action in
			{ Upgrades = "MenuToggleUpgrades", Pets = "MenuTogglePets", ZoneTeleport = "MenuToggleZoneTeleport" }
		do
			local w = start()
			for other in WINDOWS do
				if other == id then
					continue
				end
				w.open(id)
				w.open(other)
				w.key(action)
				w.only(id, `{id} over {other}, key`)
				T.equal(w.menu.isOpen(other), true)
				w.open(other)
				w.menu.activateButton(id)
				w.only(id, `{id} over {other}, button`)
				w.key(action)
				w.only(other, `{id} over {other}, key again`)
				w.menu.close(other)
				w.h.finishTweens()
			end
		end
	end)

	test("controller: the selection is on the visible window, and B brings a hidden one back", function()
		local w = start("Gamepad")
		pairsOfWindows(function(first, second, where)
			w.open(first)
			T.equal(w.selected(), w.root(first).Close, where)
			w.open(second)
			T.equal(w.selected(), w.root(second).Close, where)
			w.menu.closeTop()
			T.equal(w.selected(), w.root(first).Close, `{where}: back`)
			w.menu.closeTop()
			T.equal(w.selected(), nil, `{where}: none`)
		end)
		-- The D-pad moves the selection while a window is open, so it raises nothing then (ADR 0008).
		-- A hidden window comes back when B closes the one above; touch and mouse have its HUD button.
		w.open("Upgrades")
		w.open("Pets")
		T.isTrue(w.selected() ~= nil)
		local result = w.s.bound.MenuOpenUpgrades("", w.h.Enum.UserInputState.Begin)
		T.equal(result, w.h.Enum.ContextActionResult.Pass)
		w.only("Pets", "D-pad")
		w.menu.activateButton("Upgrades")
		w.only("Upgrades", "HUD button")
		T.equal(w.selected(), w.root("Upgrades").Close)
		w.open("Pets")
		w.key("MenuCloseTop")
		w.only("Upgrades", "B")
	end)

	test("a window closed while it is hidden stays away and leaves the selection alone", function()
		local w = start("Gamepad")
		w.open("ZoneUnlock")
		w.open("Upgrades")
		local row = w.root("Upgrades").Content
		w.h.services.GuiService.SelectedObject = row
		-- The server unlocked the zone: the window closes itself.
		w.s.set("ZonesUnlocked", "1,2,3")
		T.equal(w.menu.isOpen("ZoneUnlock"), false, "the unlock ended")
		T.equal(w.selected(), row)
		w.only("Upgrades", "closed while hidden")
		w.menu.closeTop()
		w.h.finishTweens()
		w.only(nil, "nothing comes back")
		pairsOfWindows(function(first, second, where)
			w.s.set("ZonesUnlocked", "1,2")
			w.open(first)
			w.open(second)
			w.menu.close(first)
			w.only(second, `{where}, first closed`)
			w.menu.close(second)
			w.h.finishTweens()
			w.only(nil, where)
		end)
	end)

	test("fast presses: both closed, or another one opened, in the middle of the animation", function()
		local w = start()
		pairsOfWindows(function(first, second, where)
			w.open(first)
			w.open(second)
			w.menu.closeTop()
			w.menu.closeTop()
			w.h.finishTweens()
			w.only(nil, `{where}, both closed`)
			-- The last one still shrinks while the next one opens.
			w.open(first)
			w.menu.closeTop()
			w.open(second)
			w.only(second, `{where}, opened while the other one closes`)
			w.menu.closeTop()
			w.open(second)
			w.only(second, `{where}, the same one again`)
			w.menu.closeTop()
			w.h.finishTweens()
		end)
	end)

	test("the HUD button of the visible window is lit, the one of a hidden window has the quiet ring", function()
		local w = start()
		local hud = w.s.gui("SimulatorHud")
		w.open("Upgrades")
		w.open("Pets")
		T.equal(hud.PetsButton:GetAttribute("State"), "Selected")
		T.equal(hud.UpgradesButton:GetAttribute("State"), "Behind")
		T.equal(hud.ZoneTeleportButton:GetAttribute("State"), "Normal")
		local Theme = w.h.load("Client/Ui/Theme")
		local thin = hud.UpgradesButton:FindFirstChildOfClass("UIStroke")
		local thick = hud.PetsButton:FindFirstChildOfClass("UIStroke")
		T.equal(thin.Color, Theme.Colours.Select)
		T.isTrue(thin.Thickness < thick.Thickness, "quieter than the lit one")
		-- Its button brings the hidden window to the top: the two marks change places.
		w.menu.activateButton("Upgrades")
		T.equal(hud.UpgradesButton:GetAttribute("State"), "Selected")
		T.equal(hud.PetsButton:GetAttribute("State"), "Behind")
		w.menu.activateButton("Pets")
		w.menu.closeTop()
		T.equal(hud.UpgradesButton:GetAttribute("State"), "Selected")
		T.equal(hud.PetsButton:GetAttribute("State"), "Normal")
	end)

	test("a window that comes back is simply there; one that opens or is raised plays its step", function()
		local w = start()
		-- The tweens of the window itself: its scale and its place.
		local function steps(id: string): number
			local root, count = w.root(id), 0
			for _, tween in w.h.tweens() do
				if tween.Instance == root or tween.Instance == root.OpenScale then
					count += 1
				end
			end
			return count
		end
		w.open("Upgrades")
		T.isTrue(steps("Upgrades") > 0, "opening")
		w.h.finishTweens()
		w.open("Pets")
		w.h.finishTweens()
		w.menu.closeTop()
		T.equal(steps("Upgrades"), 0, "uncovered")
		T.equal(w.root("Upgrades").OpenScale.Scale, 1)
		T.equal(w.root("Upgrades").Interactable, true)
		w.open("Pets")
		w.h.finishTweens()
		w.menu.activateButton("Upgrades")
		T.isTrue(steps("Upgrades") > 0, "raised")
	end)

	test("a badge goes once the player sees the window, also when it comes to the top", function()
		local w = start()
		w.open("Pets")
		w.open("Upgrades")
		w.menu.setBadge("Pets", 2)
		w.menu.activateButton("Pets")
		T.equal(w.menu.badge("Pets"), nil)
		T.isTrue(Ui.Keybinds.Pets ~= nil)
	end)

	test("the load hint does not repeat the sentence of the Unlock window", function()
		-- Here the window covers the hint's place, so the hint would stand beside it.
		local size = { width = 667, height = 317, touch = true }
		local w = start(nil, size)
		local Layout = w.h.load("Client/Ui/Layout")
		T.equal(Layout.overlaps(Layout.hud(size, Ui, 3).hint, Layout.window(size, Ui).rect), true)
		w.open("ZoneUnlock")
		w.s.set("DataLoadStatus", "Failed")
		w.h.advance(0) -- the hint looks again after the window did
		local line = w.root("ZoneUnlock").Content.MessageLine
		T.equal(line.Visible, true)
		T.equal(line.Message.Text, Ui.Text.LoadFailed)
		local hint = w.s.gui("SimulatorHud").LoadHint
		T.equal(hint.Visible, false)
		w.menu.closeTop()
		T.equal(hint.Visible, true, "without the window the hint is there")
	end)
end)
