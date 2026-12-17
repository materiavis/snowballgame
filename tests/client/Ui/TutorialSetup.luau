--!strict
-- Starts the real HUD, travel and tutorial controllers of a Place on ScreenHarness (#198, ADR 0025).
-- A test sends what the server would: attributes, tags and the TravelNotice remote.

local ScreenHarness = require("./ScreenHarness")
local BallConfig = require("../../../src/shared/Config/Ball") :: any
local roblox = require("@lune/roblox") :: any

local USER_ID = 7

export type Size = { width: number, height: number, touch: boolean }
export type Setup = {
	h: any, -- RobloxHarness.Harness
	menu: any, -- MenuController
	popup: any, -- PopupController
	set: (attribute: string, value: any) -> (),
	notice: (key: any) -> (), -- TravelNotice from the server
	device: (inputType: string) -> (), -- the player uses this now
	sent: { string }, -- what the client sent on TutorialHintDone
	world: any, -- Workspace
	gui: (name: string) -> any,
	layout: () -> (), -- of every ScreenGui
	settle: () -> (), -- ends every animation that ends
}

local TutorialSetup = {}

TutorialSetup.INPUT = table.freeze({ Touch = "Touch", KeyboardMouse = "Keyboard", Gamepad = "Gamepad1" })

-- What Lune does not know and the shared harness has no use for. The player is a Folder there.
for name, class in { Character = "Folder", UserId = "Folder", LocalTransparencyModifier = "BasePart" } do
	local of: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
	roblox.implementProperty(class, name, function(item: any)
		return of[item]
	end, function(item: any, value: any)
		of[item] = value
	end)
end
-- Nothing here is added after the start.
roblox.implementProperty("Instance", "ChildAdded", function()
	return {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
end)

function TutorialSetup.start(place: ScreenHarness.Place, size: Size, attributes: { [string]: any }): Setup
	local s = ScreenHarness.start(place, size, attributes)
	local h = s.h :: any
	local sent: { string } = {}
	local onNotice = function(_key: any) end
	local onInput = function(_input: any) end

	local world = roblox.Instance.new("Folder")
	world.Name = "Workspace"
	h.services.Workspace = world
	local tagged: { [string]: { any } } = {}
	local nothing = {
		Connect = function()
			return { Disconnect = function() end }
		end,
	}
	local collection = h.services.CollectionService
	function collection.GetTagged(_self: any, tag: string): { any }
		return tagged[tag] or {}
	end
	function collection.GetInstanceAddedSignal(): any
		return nothing
	end
	collection.GetInstanceRemovedSignal = collection.GetInstanceAddedSignal
	h.services.UserInputService.LastInputTypeChanged = {
		Connect = function(_self: any, callback: (any) -> ())
			onInput = callback
			return { Disconnect = function() end }
		end,
	}
	h.stubs["src/shared/Net/init.luau"].waitForRemote = function(name: string): any
		return {
			OnClientEvent = {
				Connect = function(_self: any, callback: (any) -> ())
					if name == "TravelNotice" then
						onNotice = callback
					end
				end,
			},
			FireServer = function(_self: any, id: string)
				table.insert(sent, id)
			end,
		}
	end

	-- A character, and its ball 12 studs ahead.
	local player = h.services.Players.LocalPlayer
	local character = roblox.Instance.new("Model")
	local root = roblox.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = roblox.Vector3.new(0, 3, 0)
	root.Parent = character
	player.Character = character
	player.UserId = USER_ID
	local balls = roblox.Instance.new("Folder")
	balls.Name = BallConfig.FolderName
	local ball = roblox.Instance.new("Part")
	ball.Position = roblox.Vector3.new(12, 3, 0)
	ball.Size = roblox.Vector3.new(6, 6, 6)
	ball:SetAttribute(BallConfig.OwnerAttribute, USER_ID)
	ball.Parent = balls
	balls.Parent = world

	if place == "simulator" then
		-- The travel feature brings the fourth menu button.
		s.menu.registerButton({ id = "Lobby", activate = function() end })
	end
	h.load("Client/Controllers/InputController").Start()
	h.load("Client/Controllers/TravelController").Start()
	local folder = if place == "simulator" then "PlaceControllers" else "LobbyControllers"
	h.load(`Client/{folder}/TutorialController`).Start()

	local playerGui = h.services.Players.LocalPlayer:FindFirstChild("PlayerGui")
	local function layout()
		for _, gui in playerGui:GetChildren() do
			h.layout(gui)
		end
	end
	layout()
	return {
		h = h,
		menu = s.menu,
		popup = h.load("Client/Controllers/PopupController"),
		set = s.set,
		notice = function(key: any)
			onNotice(key)
		end,
		device = function(inputType: string)
			onInput({ Name = inputType })
		end,
		sent = sent,
		world = world,
		gui = s.gui,
		layout = layout,
		settle = function()
			layout()
			h.finishTweens()
			layout()
		end,
	}
end

return table.freeze(TutorialSetup)
