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
local function start(station: boolean, inView: boolean): (any, () -> boolean, (kind: string?) -> (), any, any)
	local screens = ScreenHarness.start(
		"simulator",
		{ width = 844, height = 390, touch = true },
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
	h.services.Workspace = {
		CurrentCamera = {
			WorldToScreenPoint = function()
				return roblox.Vector3.new(600, 220, 20), inView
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

	test("a hatch without a reveal shows the pop-up", function()
		local _, serverPopup, hatch, popup, control = start(true, true)
		hatch("UnknownPet")
		T.equal(control.reveal(), nil)
		T.equal(serverPopup(), true)
		T.equal(popup.Visible, true)
		T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
	end)
end)
