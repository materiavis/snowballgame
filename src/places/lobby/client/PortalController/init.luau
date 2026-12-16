--!strict
-- Lobby portals on the client (concept 7.1, 10.1; ADR 0015, 0024). Display only: the server decides
-- who is in which portal, runs the countdown and starts the travel. This controller
--   * puts a board above every portal the server bound (it has a PlayerCount attribute), and
--     changes it only when what it shows changes;
--   * shows the countdown ring while the local player's PortalState is Countdown
--     (PortalCountdownEnds is server time), and a pop-up for Closed, Locked and Travelling.
-- Portals stream in and out (ADR 0009); a board lives under the portal and goes with it.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local LobbyConfig = require(Config:WaitForChild("Lobby")) :: any
local MapConfig = require(Config:WaitForChild("Map")) :: any
local PopupUi = require(Config:WaitForChild("PopupUi")) :: any
local LobbyAttributes = require(Shared:WaitForChild("LobbyAttributes"))
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Layout = require(UiFolder:WaitForChild("Layout"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local CountdownPlace = require(script:WaitForChild("CountdownPlace"))
local CountdownRing = require(script:WaitForChild("CountdownRing"))
local PortalBoard = require(script:WaitForChild("PortalBoard"))
local PortalText = require(script:WaitForChild("PortalText"))

local Ui = Theme.Config
local Display = LobbyConfig.Display
local A = LobbyAttributes

local STATUS_ATTRIBUTE = "DataLoadStatus"
local RING_AREA, MENU_AREA = "PortalCountdown", "LobbyMenu" -- names for PopupController.avoid

type Bound = { refresh: () -> (), release: () -> () }

local PortalController = {}

local function startBoards(player: Player)
	local bound: { [Instance]: Bound } = {}

	local bind: (portal: Instance) -> ()
	function bind(portal: Instance)
		if not portal:IsA("Model") or bound[portal] then
			return
		end
		local model = portal :: Model
		local mode = model:GetAttribute(MapConfig.PortalModeAttribute)
		if type(mode) ~= "string" or Display.Board.Bands[mode] == nil then
			return
		end
		local primary = model.PrimaryPart
		if primary == nil then
			-- Not expected with Atomic streaming; bind once the PrimaryPart arrives.
			local connection: RBXScriptConnection
			connection = model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
				connection:Disconnect()
				bind(model)
			end)
			return
		end

		local anchor = model:FindFirstChild(MapConfig.LabelAnchorName, true)
		local parent: Instance = primary
		local height = primary.Size.Y / 2 + Display.Board.OffsetStuds
		if anchor and (anchor:IsA("Attachment") or anchor:IsA("BasePart")) then
			parent, height = anchor, 0
		end
		local board = PortalBoard.new(mode, Vector3.new(0, height + Display.Board.BottomOffset, 0))

		local function refresh()
			local count = model:GetAttribute(MapConfig.PlayerCountAttribute)
			-- Only portals the server bound carry PlayerCount; the client never validates a map.
			board.gui.Enabled = count ~= nil
			board.set(
				PortalText.board(
					mode,
					count,
					model:GetAttribute(MapConfig.PlayerCountAtAttribute),
					LobbyConfig.ClosedPortalModes[mode] == true,
					LoadStatus.isLoaded(player:GetAttribute(STATUS_ATTRIBUTE)),
					Ui.Text,
					NumberFormat.number
				)
			)
		end
		local connections: { RBXScriptConnection } = {}
		for _, name in { MapConfig.PlayerCountAttribute, MapConfig.PlayerCountAtAttribute } do
			table.insert(connections, model:GetAttributeChangedSignal(name):Connect(refresh))
		end
		bound[model] = {
			refresh = refresh,
			release = function()
				for _, connection in connections do
					connection:Disconnect()
				end
				board.gui:Destroy()
			end,
		}
		refresh()
		board.gui.Parent = parent
	end

	player:GetAttributeChangedSignal(STATUS_ATTRIBUTE):Connect(function()
		for _, entry in bound do
			entry.refresh()
		end
	end)
	CollectionService:GetInstanceAddedSignal(MapConfig.Tags.Portal):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(MapConfig.Tags.Portal):Connect(function(portal: Instance)
		local entry = bound[portal]
		if entry then
			bound[portal] = nil
			entry.release()
		end
	end)
	for _, portal in CollectionService:GetTagged(MapConfig.Tags.Portal) do
		bind(portal)
	end
end

-- The smallest area round the places kept for the menu buttons.
local function menuArea(screen: Layout.Screen): Layout.Rect
	local left, top, right, bottom = math.huge, math.huge, 0, 0
	for _, part in Layout.lobbyHud(screen, Ui).reserved.menuButtons do
		left, top = math.min(left, part.x), math.min(top, part.y)
		right, bottom = math.max(right, part.x + part.width), math.max(bottom, part.y + part.height)
	end
	return { x = left, y = top, width = right - left, height = bottom - top }
end

local function startState(player: Player)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PortalCountdown"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = Ui.DisplayOrder.Hud
	local ring = CountdownRing.new("Ring", Ui.ZIndex.Hud)
	ring.root.Parent = gui

	local screen: Layout.Screen? = nil
	local place: CountdownPlace.Place? = nil
	local runningTo: number? = nil -- the end the ring runs to
	local message: PopupController.Message? = nil
	local messageText: string? = nil

	-- Pop-ups keep off the ring and, while the status shows, off the places of the menu buttons.
	local function updateAreas()
		local ringRect = if runningTo and place and place.abovePlayer then place.rect else nil
		PopupController.avoid(RING_AREA, ringRect)
		PopupController.avoid(MENU_AREA, if messageText and screen then menuArea(screen) else nil)
	end

	local function relayout()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local now = { width = size.X, height = size.Y, touch = UserInputService.TouchEnabled }
		local popupHeights = { Ui.Popup.LineHeight, PopupUi.Shape.RarityHeight }
		local found = CountdownPlace.find(now, Ui, Display.Countdown, popupHeights, Layout)
		screen, place = now, found
		ring.place(found.rect, found.scale)
		updateAreas()
	end

	local function refresh()
		local state = player:GetAttribute(A.PORTAL_STATE)
		local endsAt = player:GetAttribute(A.PORTAL_COUNTDOWN_ENDS)
		-- The server writes the state before the end, so an end that is over belongs to the last
		-- countdown: wait for the new one.
		local left = if type(endsAt) == "number" then endsAt - Workspace:GetServerTimeNow() else 0
		-- The server cancels a countdown when the profile is not loaded, but only at its next check. The
		-- load hint may show by then, and the ring does not keep clear of it.
		if state == "Countdown" and LoadStatus.isLoaded(player:GetAttribute(STATUS_ATTRIBUTE)) then
			if endsAt ~= runningTo and left > 0 then
				runningTo = endsAt
				ring.start(left, LobbyConfig.PortalCountdown)
			end
		elseif runningTo then
			runningTo = nil
			ring.stop()
		end

		local status = PortalText.status(state, player:GetAttribute(STATUS_ATTRIBUTE), Ui.Text)
		local text = if status then status.text else nil
		if text ~= messageText then
			if message then
				message.close()
				message = nil
			end
			messageText = text
			updateAreas()
			if status then
				message = PopupController.message(status)
			end
		else
			updateAreas()
		end
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	for _, name in { A.PORTAL_STATE, A.PORTAL_COUNTDOWN_ENDS, STATUS_ATTRIBUTE } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	relayout()
	refresh()
end

function PortalController.Start()
	local player = Players.LocalPlayer
	startState(player)
	startBoards(player)
end

return PortalController
