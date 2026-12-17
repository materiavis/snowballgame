--!strict
-- The server's "New Pet!" pop-up stays away while the hatch reveal shows the pet, and shows when the
-- player can see no reveal (ADR 0020 "Pop-ups"). Headless, see tests/client/Ui/RobloxHarness.

local T = require("../../../TestKit")
local roblox = require("@lune/roblox") :: any
local ScreenHarness = require("../../../client/Ui/ScreenHarness")
local Eggs = require("../../../../src/shared/Config/Eggs") :: any
local Map = require("../../../../src/shared/Config/Map") :: any
local PetUi = require("../../../../src/shared/Config/PetUi") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any

local REVEAL_SECONDS = Eggs.Reveal.WobbleSeconds + Eggs.Reveal.ShowSeconds

-- A HUD, and an egg station at the origin unless `station` is false, seen from `distance` studs.
local function start(station: boolean, distance: number): (any, () -> boolean, () -> (), any)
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
			return nothing
		end,
	}
	h.services.RunService = { RenderStepped = nothing }
	h.services.Workspace = { CurrentCamera = { CFrame = roblox.CFrame.new(0, 0, distance) } }
	h.load("Client/PlaceControllers/EggStationController").Start()
	local popups = h.load("Client/Controllers/PopupController")
	local function serverPopup(): boolean
		return popups.show("PetHatched")
	end
	local function hatch()
		screens.set("EggLastHatch", "a1:SnowHare")
	end
	return screens, serverPopup, hatch, screens.gui("SimulatorHud").Popup
end

return T.suite("Hatch pop-up and reveal (#41, ADR 0020)", function(test)
	test("near the station the reveal shows and the pop-up does not, in either order", function()
		for _, first in { "reveal", "pop-up" } do
			local screens, serverPopup, hatch, popup = start(true, 20)
			if first == "reveal" then
				hatch()
				T.equal(serverPopup(), false)
			else
				serverPopup()
				hatch()
			end
			T.equal(screens.gui("EggStationLabel").Reveal.Visible, true, first)
			screens.h.finishTweens()
			T.equal(popup.Visible, false, first)
			screens.h.advance(REVEAL_SECONDS + 0.01)
			T.equal(serverPopup(), true, `{first}: the next one shows again`)
		end
	end)

	test("without a station, or too far from it, the pop-up shows", function()
		for _, case in { { false, 20 }, { true, PetUi.EggStationLabel.MaxDistance + 50 } } :: { any } do
			local _, serverPopup, hatch, popup = start(case[1], case[2])
			hatch()
			T.equal(serverPopup(), true)
			T.equal(popup.Visible, true)
			T.equal(popup.Body.Text.Text, Ui.Text.PetHatched)
		end
	end)
end)
