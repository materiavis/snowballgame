--!strict
-- The server's "New Pet!" pop-up stays away exactly while the hatch reveal shows the pet, and shows
-- when there is no reveal (ADR 0020 "Pop-ups", ADR 0023). Headless, see tests/client/Ui/RobloxHarness.

local T = require("../../../TestKit")
local roblox = require("@lune/roblox") :: any
local ScreenHarness = require("../../../client/Ui/ScreenHarness")
local Eggs = require("../../../../src/shared/Config/Eggs") :: any
local Map = require("../../../../src/shared/Config/Map") :: any
local PetUi = require("../../../../src/shared/Config/PetUi") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any

local Reveal = Eggs.Reveal
local MUTE = PetUi.EggReveal.MuteSeconds + 0.01

-- A HUD, and an egg station unless `station` is false. Its place on the screen: `inView` or not.
local function start(
	station: boolean,
	inView: boolean,
	large: boolean?
): (any, () -> boolean, (kind: string?) -> (), any, any)
	local screens = ScreenHarness.start(
		"simulator",
		if large then { width = 1920, height = 1080, touch = false } else { width = 844, height = 390, touch = true },
		{ DataLoadStatus = "Loaded" }
	)
	local h = screens.h
	local nothing = {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
	local prompts = {}
	local removed: { (item: any) -> () } = {}
	local pressed: { [any]: (input: any, processed: boolean) -> () } = {}
	if station then
		local model = roblox.Instance.new("Model")
		model.Name = "Station"
		local part = roblox.Instance.new("Part")
		part.Position = roblox.Vector3.new(0, 0, 0)
		part.Parent = model
		local prompt = roblox.Instance.new("ProximityPrompt")
		prompt:SetAttribute(Map.EggStation.EggAttribute, 1)
		prompt:SetAttribute(Map.EggStation.OpenAttribute, true)
		prompt.Parent = part
		prompts = { prompt }
	end
	h.services.CollectionService = {
		HasTag = function(_self: any, item: any, tag: string): boolean
			return tag == Map.Tags.EggStation and item.Name == "Station"
		end,
		GetTagged = function()
			return prompts
		end,
		GetInstanceAddedSignal = function()
			return nothing
		end,
		GetInstanceRemovedSignal = function()
			return {
				Connect = function(_self: any, callback: any)
					table.insert(removed, callback)
				end,
			}
		end,
	}
	-- The player stands at the station.
	local showPrompt: (prompt: any) -> () = function(_prompt: any) end
	local promptShown = {
		Connect = function(_self: any, callback: any)
			showPrompt = callback
		end,
	}
	h.services.ProximityPromptService = { PromptShown = promptShown, PromptHidden = nothing, PromptTriggered = nothing }
	h.services.UserInputService.TouchTapInWorld = nothing
	h.services.UserInputService.InputBegan = {
		Connect = function(_self: any, callback: any)
			local connection = {}
			pressed[connection] = callback
			function connection.Disconnect()
				pressed[connection] = nil
			end
			return connection
		end,
	}
	local isInView = inView
	h.services.Workspace = {
		CurrentCamera = {
			WorldToScreenPoint = function()
				local at = if large then { 1250, 600 } else { 600, 220 }
				return roblox.Vector3.new(at[1], at[2], 20), isInView
			end,
		},
	}
	h.load("Client/PlaceControllers/EggStationController").Start()
	if station then
		showPrompt(prompts[1])
	end
	local popups = h.load("Client/Controllers/PopupController")
	local function serverPopup(): boolean
		return popups.show("PetHatched")
	end
	local function hatch(kind: string?)
		screens.set("EggLastHatch", `a1:{kind or "SnowHare"}`)
	end
	local control = {
		turnAway = function()
			isInView = false
		end,
		skip = function()
			local key = { KeyCode = roblox.Enum.KeyCode.E, UserInputType = roblox.Enum.UserInputType.Keyboard }
			for _, callback in table.clone(pressed) do
				callback(key, false)
			end
		end,
		unload = function()
			for _, callback in removed do
				callback(prompts[1])
			end
		end,
		reveal = function(): any
			return h.services.Players.LocalPlayer.PlayerGui:FindFirstChild("EggReveal")
		end,
	}
	return screens, serverPopup, hatch, screens.gui("SimulatorHud").Popup, control
end

return T.suite("Hatch pop-up and reveal (#41, ADR 0020, ADR 0023)", function(test)
	test("the reveal shows and the pop-up does not, in either order, at the station or not", function()
		for _, case in
			{ { true, true, "Station" }, { true, false, "Screen" }, { false, true, "Screen" } } :: { { any } }
		do
			for _, first in { "reveal", "pop-up" } do
				local screens, serverPopup, hatch, popup, control = start(case[1], case[2])
				if first == "reveal" then
					hatch()
					T.equal(serverPopup(), false)
				else
					serverPopup()
					hatch()
				end
				T.equal(control.reveal():GetAttribute("Host"), case[3], first)
				screens.h.finishTweens()
				T.equal(popup.Visible, false, first)
			end
		end
	end)

	test("muted for as long as the reveal runs, and the next one shows again", function()
		local screens, serverPopup, hatch, _, control = start(true, true)
		hatch()
		local elapsed = 0
		while elapsed < Reveal.EndAt - 0.05 do
			T.equal(serverPopup(), false, `after {elapsed} s`)
			screens.h.advance(0.1)
			elapsed += 0.1
		end
		screens.h.advance(0.1)
		T.equal(control.reveal(), nil)
		screens.h.advance(MUTE)
		T.equal(serverPopup(), true)
	end)

	test("a skip ends it too", function()
		local screens, serverPopup, hatch, _, control = start(true, true)
		hatch()
		screens.h.advance(Reveal.HoldAt)
		T.isTrue(control.reveal() ~= nil)
		control.skip()
		T.equal(control.reveal(), nil)
		screens.h.advance(MUTE)
		T.equal(serverPopup(), true)
	end)

	test("the player leaves and the station unloads: the reveal goes on on the screen, then ends", function()
		local screens, serverPopup, hatch, popup, control = start(true, true)
		hatch("SnowyOwl")
		screens.h.advance(1)
		screens.h.finishTweens()
		control.unload()
		T.equal(control.reveal():GetAttribute("Host"), "Screen")
		T.equal(serverPopup(), false)
		T.equal(popup.Visible, true, "the banner")
		screens.h.advance(2.6) -- PopupUi.BannerSeconds is 2.5
		screens.h.finishTweens()
		T.equal(popup.Visible, false, "one banner, not two")
		T.isTrue(control.reveal() ~= nil)
		screens.h.advance(Reveal.BigEndAt - 2.6)
		T.equal(control.reveal(), nil)
		T.equal(popup.Visible, false, "no second banner at the end")
		screens.h.advance(MUTE)
		T.equal(serverPopup(), true)
	end)

	-- The server's pop-up arrives with the answer, so before all that happens later.
	test("a window open when the answer arrives: the pop-up shows, and no reveal behind the window", function()
		for _, large in { false, true } do
			for _, first in { "answer", "pop-up" } do
				local screens, serverPopup, hatch, popup, control = start(true, true, large)
				screens.menu.open("Pets")
				if first == "answer" then
					hatch()
					T.equal(serverPopup(), true)
				else
					T.equal(serverPopup(), true)
					hatch()
				end
				T.equal(control.reveal(), nil)
				screens.h.finishTweens()
				T.equal(popup.Visible, true, first)
				T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
			end
		end
	end)

	test("a window opened during the reveal: the reveal ends and the pop-up shows once", function()
		for _, large in { false, true } do
			for _, seconds in { 0.1, 0.5, 1.3, 2 } do
				local screens, serverPopup, hatch, popup, control = start(true, true, large)
				hatch()
				T.equal(serverPopup(), false)
				screens.h.advance(seconds)
				screens.h.finishTweens()
				screens.menu.open("Upgrades")
				T.equal(control.reveal(), nil, `after {seconds} s`)
				screens.h.advance(MUTE)
				screens.h.finishTweens()
				T.equal(popup.Visible, true, `after {seconds} s`)
				T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
				screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
				screens.h.finishTweens()
				T.equal(popup.Visible, false, "once")
			end
		end
	end)

	test("a Legendary behind a window still gets its banner", function()
		local screens, _, hatch, popup = start(true, true, true)
		screens.menu.open("Pets")
		hatch("SnowyOwl")
		screens.h.finishTweens()
		T.equal(popup.Visible, true)
	end)

	test("the player turns away: on the screen before the pet was shown in full, the pop-up after", function()
		for _, large in { false, true } do
			local screens, serverPopup, hatch, _, control = start(true, true, large)
			hatch()
			T.equal(control.reveal():GetAttribute("Host"), "Station")
			T.equal(serverPopup(), false)
			control.turnAway()
			screens.h.advance(MUTE)
			T.equal(control.reveal():GetAttribute("Host"), "Screen")
			T.equal(control.reveal():GetAttribute("Phase"), "Wobble", "from the start")
			screens.h.advance(Reveal.BurstAt)
			T.isTrue(control.reveal().Reveal:FindFirstChild("Pet") ~= nil)

			local late, latePopup, lateHatch, popup, lateControl = start(true, true, large)
			lateHatch()
			T.equal(latePopup(), false)
			late.h.advance(Reveal.HoldAt)
			late.h.finishTweens()
			lateControl.turnAway()
			late.h.advance(MUTE)
			T.equal(lateControl.reveal(), nil)
			late.h.advance(MUTE)
			late.h.finishTweens()
			T.equal(popup.Visible, true)
			T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
		end
	end)

	test("a hatch answered behind the window right after a reveal ended loses no pop-up", function()
		for _, skipped in { false, true } do
			local screens, serverPopup, hatch, popup, control = start(true, true)
			hatch()
			T.equal(serverPopup(), false)
			screens.h.advance(Reveal.HoldAt)
			if skipped then
				control.skip()
			end
			screens.menu.open("Pets") -- ends the reveal if it still runs, and then shows its pop-up
			screens.h.advance(0.05)
			hatch("AlpineChough")
			T.equal(serverPopup(), true, `skipped: {skipped}`)
			screens.h.finishTweens()
			T.equal(popup.Visible, true)
			screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
			screens.h.finishTweens()
			T.equal(popup.Visible, not skipped, "two hatches, two pop-ups; the first had its reveal if skipped")
		end
	end)

	test("a reveal ended before the server's pop-up came: that pop-up shows, once", function()
		local screens, serverPopup, hatch, popup = start(true, true)
		hatch()
		screens.menu.open("Pets") -- ends the reveal; nothing was held back yet
		screens.h.finishTweens()
		T.equal(popup.Visible, false, "no pop-up of its own")
		T.equal(serverPopup(), true)
		screens.h.finishTweens()
		T.equal(popup.Visible, true)
		screens.h.advance(Ui.Popup.DurationSeconds + 0.01)
		screens.h.finishTweens()
		T.equal(popup.Visible, false, "not a second one")
	end)

	test("turning away before the egg opens does not give a Legendary away", function()
		local screens, _, hatch, popup, control = start(true, true)
		hatch("SnowyOwl")
		control.turnAway()
		screens.h.advance(MUTE)
		screens.h.finishTweens()
		T.equal(control.reveal():GetAttribute("Host"), "Screen")
		T.equal(popup.Visible, false, "no banner before the egg opens")
		screens.h.advance(Reveal.BigEndAt)
		screens.h.finishTweens()
		T.equal(popup.Visible, true, "it comes with the pet")
		screens.h.advance(2.6)
		screens.h.finishTweens()
		T.equal(popup.Visible, false, "once")
	end)

	test("a hatch without a reveal shows the pop-up", function()
		local _, serverPopup, hatch, popup, control = start(true, true)
		hatch("UnknownPet")
		T.equal(control.reveal(), nil)
		T.equal(serverPopup(), true)
		T.equal(popup.Visible, true)
		T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
	end)
end)
