--!strict
-- Lobby portals on the client (concept 7.1, 10.1; ADR 0015, 0027). Display only: the server decides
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
local TravelConfig = require(Config:WaitForChild("Travel")) :: any
local LobbyAttributes = require(Shared:WaitForChild("LobbyAttributes"))
local NumberFormat = require(Shared:WaitForChild("NumberFormat")) :: any

local Client = script.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Layout = require(UiFolder:WaitForChild("Layout"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local BoardSight = require(script:WaitForChild("BoardSight"))
local CountdownPlace = require(script:WaitForChild("CountdownPlace"))
local CountdownRing = require(script:WaitForChild("CountdownRing"))
local PortalBoard = require(script:WaitForChild("PortalBoard"))
local PortalText = require(script:WaitForChild("PortalText"))

local Ui = Theme.Config
local Display = LobbyConfig.Display
local A = LobbyAttributes

local STATUS_ATTRIBUTE = "DataLoadStatus"
local RING_AREA, MENU_AREA = "PortalCountdown", "LobbyMenu" -- names for PopupController.avoid

local FADE_SPARE = 0.05 -- seconds after the fade, so it has surely ended

type Bound = {
	board: PortalBoard.PortalBoard,
	state: string, -- of PortalText.Board
	inUse: boolean, -- the server bound the portal
	parent: Attachment | BasePart,
	offset: number, -- studs from the parent up to the board
	refresh: () -> (),
	release: () -> (),
}

local PortalController = {}

local function startBoards(player: Player)
	local bound: { [Instance]: Bound } = {}
	local hidden: { [any]: boolean } = {}

	-- Distances of every board, and which ones hide because they would touch another (BoardSight).
	local function checkSight()
		local camera = Workspace.CurrentCamera
		if camera == nil or camera.ViewportSize.Y <= 1 then
			return
		end
		local height, fieldOfView = camera.ViewportSize.Y, camera.FieldOfView
		local limit = BoardSight.limit(height, fieldOfView, Display.Board)
		local boards: { BoardSight.Board } = {}
		for key, entry in bound do
			if entry.inUse then
				local parent = entry.parent
				table.insert(boards, {
					key = key,
					state = entry.state,
					position = if parent:IsA("Attachment") then parent.WorldPosition else parent.CFrame.Position,
					offset = entry.offset,
				})
			end
		end
		local reach: { [any]: number }
		hidden, reach = BoardSight.check({
			height = height,
			fieldOfView = fieldOfView,
			position = camera.CFrame.Position,
		}, boards, hidden, Display.Board)
		for key, entry in bound do
			entry.board.setDistances(limit, reach[key] or Display.Board.MaxDistance)
			entry.board.gui.Enabled = entry.inUse and not hidden[key]
		end
	end

	-- While the camera moves, a check every CheckSeconds; while it stands still, none.
	local waiting = false
	local function cameraMoved()
		if waiting or next(bound) == nil then
			return
		end
		waiting = true
		task.delay(Display.Board.CheckSeconds, function()
			waiting = false
			checkSight()
		end)
	end
	local cameraConnections: { RBXScriptConnection } = {}
	local function watchCamera()
		for _, connection in cameraConnections do
			connection:Disconnect()
		end
		table.clear(cameraConnections)
		local camera = Workspace.CurrentCamera
		if camera then
			for _, name in { "CFrame", "FieldOfView", "ViewportSize" } do
				table.insert(cameraConnections, camera:GetPropertyChangedSignal(name):Connect(cameraMoved))
			end
		end
		checkSight()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()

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
		local parent: Attachment | BasePart = primary
		local height = primary.Size.Y / 2 + Display.Board.OffsetStuds
		if anchor and (anchor:IsA("Attachment") or anchor:IsA("BasePart")) then
			parent, height = anchor, 0
		end
		local offset = height + Display.Board.BottomOffset
		local board = PortalBoard.new(mode, Vector3.new(0, offset, 0))
		local entry: Bound

		local function refresh()
			local count = model:GetAttribute(MapConfig.PlayerCountAttribute)
			local now = PortalText.board(
				mode,
				count,
				model:GetAttribute(MapConfig.PlayerCountAtAttribute),
				LobbyConfig.ClosedPortalModes[mode] == true,
				LoadStatus.isLoaded(player:GetAttribute(STATUS_ATTRIBUTE)),
				Ui.Text,
				NumberFormat.number
			)
			board.set(now)
			-- Only portals the server bound carry PlayerCount; the client never validates a map.
			entry.inUse, entry.state = count ~= nil, now.state
			board.gui.Enabled = entry.inUse and not hidden[model]
			checkSight()
		end
		local connections: { RBXScriptConnection } = {}
		for _, name in { MapConfig.PlayerCountAttribute, MapConfig.PlayerCountAtAttribute } do
			table.insert(connections, model:GetAttributeChangedSignal(name):Connect(refresh))
		end
		entry = {
			board = board,
			state = "Closed",
			inUse = false,
			parent = parent,
			offset = offset,
			refresh = refresh,
			release = function()
				for _, connection in connections do
					connection:Disconnect()
				end
				board.gui:Destroy()
			end,
		}
		bound[model] = entry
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
			checkSight()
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
	local keepsMenuClear = false -- while a status shows, and until it has faded
	local fadeToken = 0

	-- Pop-ups keep off the ring and, while the status shows, off the places of the menu buttons.
	local planned = 0 -- how many places of a ring at the top are handed over
	local function updateAreas()
		local ringRect = if runningTo and place and place.abovePlayer then place.rect else nil
		PopupController.avoid(RING_AREA, ringRect)
		-- A ring at the top stands over the pop-ups: they stay where it was placed over them.
		local parts: { Layout.Rect } = if runningTo and place and place.popupParts then place.popupParts else {}
		for index = 1, math.max(planned, #parts) do
			PopupController.avoid(`{RING_AREA}{index}`, parts[index])
		end
		planned = #parts
		PopupController.avoid(MENU_AREA, if keepsMenuClear and screen then menuArea(screen) else nil)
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
			local wasTravelling = messageText == Ui.Text.PortalTravelling
			messageText = text
			fadeToken += 1
			if status then
				keepsMenuClear = true
				updateAreas()
				message = PopupController.message(status)
			else
				-- Letting go of the area at once would change the shape of the pop-up that still shows: the
				-- fading status, or after a failed travel the answer of TravelController in its place.
				local answer = if wasTravelling then TravelConfig.MessageSeconds else 0
				updateAreas()
				local mine = fadeToken
				task.delay(answer + PopupUi.Motion.Out + FADE_SPARE, function()
					if mine == fadeToken then
						keepsMenuClear = false
						updateAreas()
					end
				end)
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
