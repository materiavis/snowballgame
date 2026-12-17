--!strict
-- The zone teleport window (#39, #198, ADR 0014, ADR 0022; concept 7.6): a list
-- of all unlocked zones). Opens with T, D-pad up and the left-edge "Teleport" button
-- (MenuController). One row per unlocked zone of this world, from the server's ZonesUnlocked
-- attribute (ZoneView). A press sends only the zone number; the server checks the unlock, the zone
-- start and the wait after the last teleport.
--
-- The window stays open until the server has moved the player. A refusal arrives as the server's
-- pop-up, which is then the only message; the window speaks only when no answer comes at all.
--
-- Playtest handles: PlayerGui.ZoneHud.ZoneTeleportWindow.Content.Rows with one TextButton
-- Zone<N> per row (attributes Zone and State), and Content.ListState (attribute Kind: Loading,
-- Empty, Error) while nothing can be listed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local LoadStatus = require(UiFolder:WaitForChild("LoadStatus"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SharedConfig = Shared:WaitForChild("Config")
local BallConfig = require(SharedConfig:WaitForChild("Ball")) :: any
local ZoneUi = require(SharedConfig:WaitForChild("ZoneUi")) :: any
local ZonesConfig = require(SharedConfig:WaitForChild("Zones")) :: any
local Formulas = require(Shared:WaitForChild("Formulas")) :: any
local PlaceInfo = require(Shared:WaitForChild("PlaceInfo"))
local ZoneAttributes = require(Shared:WaitForChild("ZoneAttributes"))
local TeleportRow = require(script.Parent:WaitForChild("TeleportRow"))
local ZoneLayout = require(script.Parent:WaitForChild("ZoneLayout"))
local ZoneRequests = require(script.Parent:WaitForChild("ZoneRequests"))
local ZoneView = require(script.Parent:WaitForChild("ZoneView"))

export type TeleportWindow = {
	window: Components.Window,
	-- Call before the window shows: the list then starts at the player's zone.
	open: () -> (),
	-- Call once it is gone: nothing moves in a closed window.
	closed: () -> (),
	layout: (screen: Layout.Screen) -> (),
	-- The server sent this pop-up (ZoneRequests.onPopup).
	answered: (key: string, value: number?) -> (),
}
export type Callbacks = {
	close: () -> (),
	-- Says again how long the wait after the last teleport still is, in seconds.
	showWait: (seconds: number) -> (),
}

type Request = typeof(Components.Request.new({} :: any))

local Ui = Theme.Config
local config = ZoneUi.TeleportWindow
local STATUS_ATTRIBUTE = "DataLoadStatus"
local WAIT_POPUP = "ZoneTeleportWait"
local FAILED_POPUP = "ZoneTeleportFailed"

local TeleportWindow = {}

function TeleportWindow.build(callbacks: Callbacks): TeleportWindow
	local player = Players.LocalPlayer
	local window = Components.window("ZoneTeleportWindow", Ui.Text.ZoneTeleportTitle)
	local z = Ui.ZIndex.Window + 4

	local list = Components.ScrollArea.new("Rows", z)
	list.Parent = window.content
	window.content.ClipsDescendants = false -- the list clips itself, a little outside this box
	local state = Components.StatePanel.new("ListState", z)
	state.root.Parent = window.content

	-- A row is built once per zone and only changes its look, so the list keeps its place.
	local views: { [number]: TeleportRow.TeleportRow } = {}
	local rows: { ZoneView.Row } = {}
	local kind: ZoneView.TeleportKind = "Loading"
	local screen: Layout.Screen? = nil
	local placed: ZoneLayout.Teleport = { rows = {}, canvas = 0 }

	local isOpen = false
	local asked: number? = nil -- the zone of the last request
	local stopWatching: (() -> ())? = nil
	local waitEndsAt = 0
	local request: Request

	local function render()
		local waiting = request.phase() == "Waiting"
		local cooling = os.clock() < waitEndsAt
		for _, row in rows do
			views[row.zone].set({
				name = row.name,
				here = row.here,
				waiting = waiting and row.zone == asked,
				off = cooling or (waiting and row.zone ~= asked),
			})
		end
	end

	-- The request talks through the row it was made from. `quiet`: the server's pop-up has said it.
	local quiet = false
	local line: any = {
		root = window.root,
		show = function(messageKind: any, text: string, _seconds: number?, autoLocalize: boolean?)
			local view = asked and views[asked]
			if view and not quiet then
				view.say(messageKind, text, autoLocalize)
			end
			render()
		end,
		hide = function()
			for _, view in views do
				view.say(nil)
			end
			render()
		end,
	}
	request = Components.Request.new({ line = line })

	-- The server refused, and its pop-up is the message: no second one here, and a timeout text goes.
	local function refuse()
		quiet = true
		request.reject()
		quiet = false
		line.hide()
	end

	local function watch(nextStop: (() -> ())?)
		if stopWatching then
			stopWatching()
		end
		stopWatching = nextStop
	end

	local function press(zone: number)
		if request.phase() == "Waiting" then
			return
		end
		local left = waitEndsAt - os.clock()
		if left > 0 then
			callbacks.showWait(math.ceil(left))
			return
		end
		asked = zone
		request.start(function()
			watch(ZoneRequests.onMoved(function()
				watch(nil)
				-- Also after the timeout: the answer was only late.
				request.confirm()
				callbacks.close()
			end))
			ZoneRequests.teleport(zone)
		end)
	end

	local function layout(nextScreen: Layout.Screen)
		screen = nextScreen
		local scale = Layout.scale(nextScreen, Ui)
		local button = Layout.button(nextScreen, Ui)
		local frame = Layout.window(nextScreen, Ui)
		local width = math.max(0, frame.rect.width - 2 * frame.padding)
		local height = math.max(0, frame.rect.height - frame.titleHeight - 2 * frame.padding)
		-- The list reaches into the window's padding, so that the ring of a marked row is not cut
		-- and the rows still stand in line with the title.
		local edge = config.Edge
		placed = ZoneLayout.teleport(
			#rows,
			width + 2 * edge,
			height + 2 * edge,
			button,
			scale,
			config,
			Components.ScrollArea.contentWidth
		)
		if not nextScreen.touch then
			-- A centred window is only as high as its list. A docked one keeps its size, so it does
			-- not jump while it loads.
			local wanted = if kind == "List" then placed.canvas - 2 * edge else Layout.px(config.StateHeight, scale)
			frame = ZoneLayout.fit(frame, wanted, true)
			height = math.max(0, frame.rect.height - frame.titleHeight - 2 * frame.padding)
		end
		Components.applyWindow(window, frame, scale)
		Components.place(list, { x = -edge, y = -edge, width = placed.width, height = height + 2 * edge })
		list.CanvasSize = UDim2.fromOffset(0, placed.canvas)
		state.layout(0, 0, width, height, scale)
		for index, row in rows do
			views[row.zone].layout(placed.rows[index], scale)
		end
	end

	local function refresh()
		local status = player:GetAttribute(STATUS_ATTRIBUTE)
		local failed = LoadStatus.hint(status, Ui)
		local nextKind, nextRows = ZoneView.teleport(
			status,
			failed ~= nil,
			player:GetAttribute(ZoneAttributes.UNLOCKED),
			player:GetAttribute(BallConfig.PlayerZoneAttribute),
			function(value: any)
				return ZoneAttributes.decode(value, Formulas.Zones.isZone)
			end,
			Formulas.Zones.worldOf,
			PlaceInfo.WorldIndex :: number,
			ZonesConfig.Names,
			Ui.Text
		)
		local changed = nextKind ~= kind
		kind = nextKind
		-- Without a list the rows stay as they were, hidden: the same list comes back in its place.
		if nextKind == "List" then
			changed = changed or #nextRows ~= #rows
			local wanted: { [number]: boolean } = {}
			for index, row in nextRows do
				wanted[row.zone] = true
				changed = changed or rows[index].zone ~= row.zone
				if views[row.zone] == nil then
					local view = TeleportRow.new(row.zone, z + 1)
					view.root.Activated:Connect(function()
						press(row.zone)
					end)
					view.root.Parent = list
					views[row.zone] = view
				end
				views[row.zone].root.LayoutOrder = index
			end
			for zone, view in views do
				view.root.Visible = wanted[zone] == true
			end
			rows = nextRows
		end
		list.Visible = nextKind == "List"
		if nextKind == "List" or not isOpen then
			state.hide()
		elseif nextKind == "Error" then
			state.show("Error", failed)
		elseif nextKind == "Empty" then
			state.show("Empty", ZoneUi.Text.NoZones, "ZoneTeleport")
		else
			state.show("Loading", Ui.Text.PortalLocked) -- the one sentence for "still loading"
		end
		if changed and screen then
			layout(screen)
		end
		render()
	end

	window.close.Activated:Connect(callbacks.close)
	player:GetAttributeChangedSignal(ZoneAttributes.UNLOCKED):Connect(refresh)
	player:GetAttributeChangedSignal(STATUS_ATTRIBUTE):Connect(refresh)
	player:GetAttributeChangedSignal(BallConfig.PlayerZoneAttribute):Connect(refresh)
	refresh()

	return table.freeze({
		window = window,
		open = function()
			isOpen = true
			refresh()
			if request.phase() ~= "Waiting" then
				watch(nil) -- an answer to an older request does not close this visit
			end
			for index, row in rows do
				if row.here then
					list.CanvasPosition = Vector2.new(0, ZoneLayout.scrollTo(placed, index, list.Size.Y.Offset))
				end
			end
		end,
		closed = function()
			isOpen = false
			state.hide()
		end,
		layout = layout,
		answered = function(key: string, value: number?)
			if key ~= WAIT_POPUP and key ~= FAILED_POPUP then
				return
			end
			watch(nil)
			if key == WAIT_POPUP and value then
				waitEndsAt = os.clock() + value
				task.delay(value, render)
			end
			refuse()
		end,
	})
end

return table.freeze(TeleportWindow)
