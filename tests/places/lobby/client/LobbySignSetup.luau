--!strict
-- Starts the real Lobby HUD, portal and news board controllers on RobloxHarness (#198, ADR 0027).
-- A test sets attributes and tags parts like the server and the map would.

local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local TextMetrics = require("../../../client/Ui/TextMetrics")
local Map = require("../../../../src/shared/Config/Map") :: any
local roblox = require("@lune/roblox") :: any

export type Size = { width: number, height: number, touch: boolean }
export type Setup = {
	h: RobloxHarness.Harness,
	popup: any, -- PopupController
	gui: (name: string) -> any,
	layout: () -> (), -- of every ScreenGui
	set: (attribute: string, value: any) -> (), -- on the player
	setWorkspace: (attribute: string, value: any) -> (),
	setOn: (item: any, attribute: string, value: any) -> (),
	now: () -> number, -- server time
	notice: (key: string) -> (), -- the server's TravelNotice
	advance: (seconds: number) -> (),
	add: (tag: string, item: any) -> (),
	remove: (tag: string, item: any) -> (),
	-- Moves the camera (a CFrame) and lets the next check run. There is no camera before the first call.
	look: (cframe: any, viewHeight: number) -> (),
	portal: (mode: string, withAnchor: boolean?) -> any, -- tagged, not yet bound by the server
	newsBoard: (width: number, height: number) -> any,
}

local LobbySignSetup = {}

local START = 1000 -- server time

LobbySignSetup.PHONE = { width = 844, height = 390, touch = true } :: Size
LobbySignSetup.DESKTOP = { width = 1920, height = 1080, touch = false } :: Size

function LobbySignSetup.start(size: Size, attributes: { [string]: any }?): Setup
	local h = RobloxHarness.new()
	local clock = START
	local player = roblox.Instance.new("Folder")
	player.Name = "Player"
	for name, value in attributes or { DataLoadStatus = "Loaded", Coins = 1234, SnowCoins = 45 } :: any do
		player:SetAttribute(name, value)
	end
	local playerGui = roblox.Instance.new("Folder")
	playerGui.Name = "PlayerGui"
	playerGui.Parent = player
	local world = roblox.Instance.new("Folder")

	local listeners: { [string]: { (any) -> () } } = {}
	local tagged: { [string]: { any } } = {}
	local function signal(name: string): any
		listeners[name] = listeners[name] or {}
		return {
			Connect = function(_self: any, callback: (any) -> ())
				table.insert(listeners[name], callback)
				return { Disconnect = function() end }
			end,
		}
	end
	local function tell(name: string, item: any)
		for _, callback in listeners[name] or {} do
			callback(item)
		end
	end

	h.services.Players = { LocalPlayer = player }
	h.services.GuiService = {}
	h.services.ContextActionService = {}
	h.services.UserInputService = {
		TouchEnabled = size.touch,
		LastInputTypeChanged = signal("input"),
		GetLastInputType = function()
			return if size.touch then h.Enum.UserInputType.Touch else h.Enum.UserInputType.Keyboard
		end,
		GetConnectedGamepads = function()
			return {}
		end,
	}
	h.services.CollectionService = {
		GetTagged = function(_self: any, tag: string)
			return tagged[tag] or {}
		end,
		GetInstanceAddedSignal = function(_self: any, tag: string)
			return signal(`+{tag}`)
		end,
		GetInstanceRemovedSignal = function(_self: any, tag: string)
			return signal(`-{tag}`)
		end,
	}
	local camera: any = nil
	h.services.Workspace = {
		GetPropertyChangedSignal = function(_self: any, name: string)
			return signal(`workspace.{name}`)
		end,
		GetAttribute = function(_self: any, name: string)
			return world:GetAttribute(name)
		end,
		GetAttributeChangedSignal = function(_self: any, name: string)
			return world:GetAttributeChangedSignal(name)
		end,
		GetServerTimeNow = function()
			return clock
		end,
	}
	h.stubs["src/shared/Net/init.luau"] = {
		waitForRemote = function(name: string): any
			return if name == "TravelNotice" then { OnClientEvent = signal(name) } else nil
		end,
	}
	h.screenSize.width, h.screenSize.height = size.width, size.height
	for _, name in { "LobbyHudController", "PortalController", "NewsBoardController" } do
		h.load(`Client/LobbyControllers/{name}`).Start()
	end
	h.load("Client/Controllers/TravelController").Start()

	local function look(cframe: any, viewHeight: number)
		local size2 = roblox.Vector2.new(viewHeight * 16 / 9, viewHeight)
		if camera then
			camera.CFrame, camera.ViewportSize = cframe, size2
			tell("camera.CFrame", nil)
			h.advance(1)
			return
		end
		camera = {
			CFrame = cframe,
			ViewportSize = size2,
			FieldOfView = 70,
			GetPropertyChangedSignal = function(_self: any, name: string)
				return signal(`camera.{name}`)
			end,
		}
		h.services.Workspace.CurrentCamera = camera
		tell("workspace.CurrentCamera", nil)
	end
	local function setOn(item: any, attribute: string, value: any)
		item:SetAttribute(attribute, value)
		h.fire(item, `attr:{attribute}`)
	end
	local function layout()
		for _, gui in playerGui:GetChildren() do
			h.layout(gui)
		end
	end
	local function add(tag: string, item: any)
		tagged[tag] = tagged[tag] or {}
		table.insert(tagged[tag], item)
		tell(`+{tag}`, item)
	end
	local function part(width: number, height: number): any
		local created = roblox.Instance.new("Part")
		created.Size = roblox.Vector3.new(width, height, 4)
		return created
	end
	layout()

	return {
		h = h,
		popup = h.load("Client/Controllers/PopupController"),
		gui = function(name: string): any
			return assert(playerGui:FindFirstChild(name), `no ScreenGui {name}`)
		end,
		layout = layout,
		set = function(attribute: string, value: any)
			setOn(player, attribute, value)
		end,
		setWorkspace = function(attribute: string, value: any)
			setOn(world, attribute, value)
		end,
		setOn = setOn,
		now = function(): number
			return clock
		end,
		advance = function(seconds: number)
			clock += seconds
			h.advance(seconds)
		end,
		add = add,
		remove = function(tag: string, item: any)
			tell(`-{tag}`, item)
		end,
		look = look,
		notice = function(key: string)
			tell("TravelNotice", key)
		end,
		portal = function(mode: string, withAnchor: boolean?): any
			local model = roblox.Instance.new("Model")
			model:SetAttribute(Map.PortalModeAttribute, mode)
			local volume = part(10, 10)
			volume.Parent = model
			model.PrimaryPart = volume
			if withAnchor then
				local anchor = roblox.Instance.new("Attachment")
				anchor.Name = Map.LabelAnchorName
				anchor.Parent = volume
			end
			add(Map.Tags.Portal, model)
			return model
		end,
		newsBoard = function(width: number, height: number): any
			local board = part(width, height)
			add(Map.Tags.NewsBoard, board)
			return board
		end,
	}
end

-- A board's drawing on a screen of `width` x `height` px: the harness gives no size to what hangs
-- in the 3D world.
function LobbySignSetup.onScreen(h: RobloxHarness.Harness, root: any, width: number, height: number): any
	local screen = h.screen(width, height)
	root.Parent = screen
	h.layout(screen)
	return screen
end

-- The size Roblox draws a one-line text at: the whole pixels that fit its box. `text` replaces the
-- label's own, e.g. with a longer translation.
function LobbySignSetup.drawn(h: RobloxHarness.Harness, label: any, text: string?): number
	local _, _, width, height = h.rect(label)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	local size =
		TextMetrics.fit(label.Font.Name, text or label.Text, if limit then limit.MaxTextSize else 100, width, height)
	return size
end

function LobbySignSetup.overlaps(a: { number }, b: { number }): boolean
	return a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]
end

return table.freeze(LobbySignSetup)
