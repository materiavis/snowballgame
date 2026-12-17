--!strict
-- Starts the real HUD and window controllers of a Place on RobloxHarness, with a player whose
-- attributes a test sets like the server would. Barriers, the test buttons and the remotes are
-- left out: they need the 3D world or the server.

local RobloxHarness = require("./RobloxHarness")
local roblox = require("@lune/roblox") :: any

export type Screens = {
	h: RobloxHarness.Harness,
	menu: any, -- MenuController
	gui: (name: string) -> any,
	set: (attribute: string, value: any) -> (),
	bound: { [string]: any }, -- bound ContextActionService actions: name -> handler
}
export type Place = "simulator" | "lobby"

local ScreenHarness = {}

local WINDOW_CONTROLLERS = { "SimulatorHudController", "PetsWindowController", "ZoneController" }
local SIMULATOR = "src/places/simulator/client"

function ScreenHarness.start(
	place: Place,
	size: { width: number, height: number, touch: boolean },
	attributes: { [string]: any },
	remotes: { [string]: any }?, -- stand-ins for Net.waitForRemote; every other remote stays nil
	stubs: { [string]: any }? -- more modules to replace, by source path
): Screens
	local h = RobloxHarness.new()
	local player = roblox.Instance.new("Folder")
	player.Name = "Player"
	for name, value in attributes do
		player:SetAttribute(name, value)
	end
	local playerGui = roblox.Instance.new("Folder")
	playerGui.Name = "PlayerGui"
	playerGui.Parent = player

	local bound: { [string]: any } = {}
	local nothing = {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
	h.services.Players = { LocalPlayer = player }
	h.services.GuiService = {}
	h.services.CollectionService = {}
	h.services.ProximityPromptService = { PromptTriggered = nothing }
	h.services.ContextActionService = {
		BindActionAtPriority = function(_self: any, name: string, callback: any)
			bound[name] = callback
		end,
		UnbindAction = function(_self: any, name: string)
			bound[name] = nil
		end,
	}
	h.services.UserInputService = {
		TouchEnabled = size.touch,
		LastInputTypeChanged = nothing,
		GetLastInputType = function()
			return if size.touch then h.Enum.UserInputType.Touch else h.Enum.UserInputType.Keyboard
		end,
		GetConnectedGamepads = function()
			return {}
		end,
	}
	h.stubs["src/shared/Net/init.luau"] = {
		waitForRemote = function(name: string)
			return remotes and remotes[name]
		end,
	}
	h.stubs[`{SIMULATOR}/SimulatorHudController/TestButtons.luau`] = { start = function() end }
	h.stubs[`{SIMULATOR}/ZoneController/Barriers.luau`] = { start = function() end }
	h.stubs[`{SIMULATOR}/ZoneController/ZoneRequests.luau`] = { onPopup = function() end }
	h.stubs["src/shared/PlaceInfo.luau"] = { WorldIndex = 1, Mode = "World1" }
	for path, stub in stubs or {} do
		h.stubs[path] = stub
	end
	h.screenSize.width, h.screenSize.height = size.width, size.height

	if place == "simulator" then
		for _, name in WINDOW_CONTROLLERS do
			h.load(`Client/PlaceControllers/{name}`).Start()
		end
	else
		h.load("Client/LobbyControllers/LobbyHudController").Start()
	end
	for _, gui in playerGui:GetChildren() do
		h.layout(gui)
	end

	return {
		h = h,
		menu = h.load("Client/Controllers/MenuController"),
		bound = bound,
		gui = function(name: string): any
			return assert(playerGui:FindFirstChild(name), `no ScreenGui {name}`)
		end,
		set = function(attribute: string, value: any)
			player:SetAttribute(attribute, value)
			h.fire(player, `attr:{attribute}`)
		end,
	}
end

return table.freeze(ScreenHarness)
