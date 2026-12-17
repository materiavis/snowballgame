--!strict
-- Starts the real ZoneController on RobloxHarness for the zone window specs (#198). Attributes, the
-- own ball and the remotes are set by the test like the server would; pop-ups are only recorded.

local roblox = require("@lune/roblox") :: any
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local TextMetrics = require("../../../client/Ui/TextMetrics")

export type Screen = { width: number, height: number, touch: boolean }

local ZoneSetup = {}

local USER = 7

-- Real phones in landscape, width and height without the top bar: from 667 to 1366 wide and 302 to
-- 800 high. Every combination is checked, so no band between two devices is missed.
function ZoneSetup.phones(): { Screen }
	local list = {}
	for _, width in { 667, 703, 720, 736, 740, 760, 780, 800, 844, 896, 932, 1024, 1180, 1366 } do
		for _, height in { 302, 317, 332, 356, 372, 390, 430, 600, 744, 800 } do
			table.insert(list, { width = width, height = height, touch = true })
		end
	end
	return list
end

function ZoneSetup.start(screen: Screen, attributes: { [string]: any }?): any
	local h = RobloxHarness.new()
	local player = h.own(roblox.Instance.new("Folder"))
	local playerGui = roblox.Instance.new("Folder")
	playerGui.Name = "PlayerGui"
	playerGui.Parent = player
	for name, value in { DataLoadStatus = "Loaded", Coins = 4120, ZonesUnlocked = "1,2,3", BallZone = 3 } :: any do
		player:SetAttribute(name, value)
	end
	for name, value in attributes or {} :: any do
		player:SetAttribute(name, value)
	end
	local function nothing(): any
		return {
			Connect = function()
				return { Disconnect = function() end }
			end,
		}
	end
	local workspace = h.own(roblox.Instance.new("Folder"))
	local balls = roblox.Instance.new("Folder")
	balls.Name = "SnowBalls"
	balls.Parent = workspace
	local ball = roblox.Instance.new("Part")
	ball:SetAttribute("OwnerUserId", USER)
	ball:SetAttribute("Placements", 1)
	ball.Parent = balls

	h.services.Players = {
		LocalPlayer = setmetatable({ UserId = USER }, {
			__index = function(_, key: string)
				local value = player[key]
				if type(value) ~= "function" then
					return value
				end
				return function(_self: any, ...: any)
					return value(player, ...)
				end
			end,
		}),
	}
	h.services.Workspace = workspace
	h.services.GuiService = {}
	h.services.ContextActionService = { BindActionAtPriority = function() end, UnbindAction = function() end }
	h.services.UserInputService = {
		TouchEnabled = screen.touch,
		LastInputTypeChanged = nothing(),
		GetLastInputType = function()
			return if screen.touch then h.Enum.UserInputType.Touch else h.Enum.UserInputType.Keyboard
		end,
		GetConnectedGamepads = function()
			return {}
		end,
	}
	h.screenSize.width, h.screenSize.height = screen.width, screen.height

	local sent: { string } = {}
	local popups: { string } = {}
	local answer: ((key: string, value: number?) -> ())? = nil
	local barriers: any = nil
	h.stubs["src/shared/Net/init.luau"] = {
		waitForRemote = function(name: string): any
			return {
				FireServer = function(_self: any, zone: number)
					table.insert(sent, `{name} {zone}`)
				end,
				OnClientEvent = {
					Connect = function(_self: any, callback: any)
						assert(name == "Popup", name)
						answer = callback
					end,
				},
			}
		end,
	}
	h.stubs["src/client/Controllers/PopupController.luau"] = {
		show = function(key: string, numbers: { number })
			table.insert(popups, `{key} {numbers[1]}`)
			return true
		end,
	}
	h.stubs["src/places/simulator/client/ZoneController/Barriers.luau"] = {
		start = function(callbacks: any)
			barriers = callbacks
		end,
	}
	h.stubs["src/shared/PlaceInfo.luau"] = { WorldIndex = 1, Mode = "World1" }

	h.load("Client/PlaceControllers/ZoneController").Start()
	local menu = h.load("Client/Controllers/MenuController")
	local gui = playerGui.ZoneHud
	h.layout(gui)

	local self: any = {
		h = h,
		menu = menu,
		gui = gui,
		sent = sent,
		popups = popups,
		teleport = gui.ZoneTeleportWindow,
		unlock = gui.ZoneUnlockWindow,
	}
	function self.press(button: any)
		h.fire(button, "Activated")
		h.layout(gui)
	end
	function self.set(name: string, value: any)
		player:SetAttribute(name, value)
		h.fire(player, `attr:{name}`)
		h.layout(gui)
	end
	-- The server's pop-up remote.
	function self.popup(key: string, value: number?)
		(answer :: any)(key, value)
		h.layout(gui)
	end
	-- The server put the own ball down somewhere else.
	function self.moved()
		ball:SetAttribute("Placements", ball:GetAttribute("Placements") + 1)
		h.fire(ball, "attr:Placements")
		h.layout(gui)
	end
	function self.wait(seconds: number)
		h.advance(seconds)
		h.layout(gui)
	end
	function self.openTeleport()
		menu.open("ZoneTeleport")
		h.finishTweens()
		h.layout(gui)
	end
	function self.openUnlock(zone: number, price: number)
		barriers.openWindow(zone, price)
		h.finishTweens()
		h.layout(gui)
	end
	-- Lays out only `window`, so a sweep stays quick.
	function self.resize(width: number, height: number, window: any)
		-- Windows are placed in pixels, so only the controller has to see the new size.
		gui.AbsoluteSize = roblox.Vector2.new(width, height)
		h.fire(gui, "prop:AbsoluteSize")
		h.layout(window)
	end
	return self
end

-- The size in pixels a fitted label really draws its text at (not TextBounds), for its text or a
-- longer one.
function ZoneSetup.textSize(label: any, text: string?): number
	local maximum = label:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
	local size =
		TextMetrics.fit(label.Font.Name, text or label.Text, maximum, label.AbsoluteSize.X, label.AbsoluteSize.Y)
	return size
end

-- A text 40 % longer, as a translation may be.
function ZoneSetup.longer(text: string): string
	return `{text} {string.sub(text, 1, math.max(1, math.ceil(#text * 0.4) - 1))}`
end

return table.freeze(ZoneSetup)
