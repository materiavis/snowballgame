--!strict
-- The portal boards and the news board as they are built (#198, ADR 0027): states, texts that fit at
-- every distance, contrast, and how often they change.

local T = require("../../../TestKit")
local BoardSight = require("../../../../src/places/lobby/client/PortalController/BoardSight")
local LobbySignSetup = require("./LobbySignSetup")
local roblox = require("@lune/roblox") :: any
local Lobby = require("../../../../src/shared/Config/Lobby") :: any
local Ui = require("../../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../../src/shared/Config/UiTheme") :: any

local Display = Lobby.Display
local Board, News = Display.Board, Display.NewsBoard
local FIELD_OF_VIEW = math.rad(70)
local GOTHAM = "Gotham"

-- Pixels per stud at `distance` on a viewport of `height` px.
local function scaleAt(height: number, distance: number): number
	return height / (2 * distance * math.tan(FIELD_OF_VIEW / 2))
end

-- Two or more portals in a row of the test layout, seen by a camera. Own arithmetic, not BoardSight's.
local CENTRE_Y = 5 -- of the walk-in volume
local OFFSET = 5 + Board.OffsetStuds + Board.BottomOffset -- from there up to the board

local function limitAt(height: number): number
	return BoardSight.limit(height, 70, Board)
end
local function drawnRect(cframe: any, height: number, position: any): { number }?
	local at = cframe:PointToObjectSpace(position)
	if at.Z >= 0 then
		return nil
	end
	local stud = scaleAt(height, math.clamp(-at.Z, Board.DistanceLowerLimit, limitAt(height)))
	local real = scaleAt(height, -at.Z)
	local width = Board.WidthStuds * stud
	return { at.X * real - width / 2, (at.Y + OFFSET) * real, width, Board.HeightStuds * stud }
end
local function camera(x: number, z: number, look: any): any
	return roblox.CFrame.lookAt(roblox.Vector3.new(x, 10, z), look)
end
local function sight(
	cframe: any,
	height: number,
	boards: { any },
	last: { [any]: boolean }
): ({ [any]: boolean }, { [any]: number })
	return BoardSight.check({
		height = height,
		fieldOfView = 70,
		position = cframe.Position,
	}, boards, last, Board)
end
local function row(states: { string }): { any }
	local boards = {}
	for index, state in states do
		local x = (index - (#states + 1) / 2) * 2 * Lobby.Test.PortalOffsetX
		table.insert(
			boards,
			{ key = index, state = state, position = roblox.Vector3.new(x, CENTRE_Y, 0), offset = OFFSET }
		)
	end
	return boards
end
-- The boards a player sees, after hiding and MaxDistance (`reach`, or the one of the state alone).
local function shownBoards(
	cframe: any,
	height: number,
	boards: { any },
	hidden: { [any]: boolean },
	reach: { [any]: number }
): { any }
	local shown = {}
	for _, board in boards do
		local distance = (board.position - cframe.Position).Magnitude
		local rect = drawnRect(cframe, height, board.position)
		if
			rect
			and not hidden[board.key]
			and distance <= (reach[board.key] or BoardSight.maxDistance(board.state, limitAt(height), Board))
		then
			table.insert(shown, { board = board, rect = rect })
		end
	end
	return shown
end
-- Whether two drawn boards lie over each other on a screen of 20 : 9, the widest phones.
local function covers(one: { number }, two: { number }, height: number): boolean
	local halfWidth, halfHeight = height * 10 / 9, height / 2
	local left = math.max(one[1], two[1], -halfWidth)
	local right = math.min(one[1] + one[3], two[1] + two[3], halfWidth)
	local bottom = math.max(one[2], two[2], -halfHeight)
	local top = math.min(one[2] + one[4], two[2] + two[4], halfHeight)
	return right > left and top > bottom
end
local HEIGHTS = { 320, 360, 390, 430, 768, 1080, 1440, 2160 }

local function luminance(rgb: { number }): number
	local function channel(value: number): number
		local c = value / 255
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(rgb[1]) + 0.7152 * channel(rgb[2]) + 0.0722 * channel(rgb[3])
end
local function contrast(a: { number }, b: { number }, factor: number): number
	local la, lb = luminance(a), luminance({ b[1] * factor, b[2] * factor, b[3] * factor })
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

local function bound(setup: LobbySignSetup.Setup, mode: string, count: number, at: number): (any, any)
	local portal = setup.portal(mode, true)
	setup.setOn(portal, "PlayerCount", count)
	setup.setOn(portal, "PlayerCountAt", at)
	return portal, portal:FindFirstChild("PortalBoard", true)
end

-- Every visible part of the board inside its face.
local function checkInside(setup: LobbySignSetup.Setup, root: any, face: { number }, label: string)
	for _, item in root:GetChildren() do
		if item.Visible and item.ZIndex >= 4 then
			local x, _, width = setup.h.rect(item)
			if item:IsA("TextLabel") then
				width = item.TextBounds.X
				T.isTrue(width > 0, `{label}: {item.Name} was not measured`)
			end
			T.isTrue(x >= face[1] - 0.5 and x + width <= face[1] + face[3] + 0.5, `{label}: {item.Name} sticks out`)
		end
	end
end

return T.suite("Lobby signs (#198)", function(test)
	test("a board shows open, loading, locked and closed, each with text and icon", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local portal = setup.portal("Singleplayer", true)
		local gui = portal:FindFirstChild("PortalBoard", true)
		T.equal(gui.Enabled, false, "not bound by the server yet")
		T.equal(gui.Parent.ClassName, "Attachment")
		local root = gui.Board
		setup.setOn(portal, "PlayerCount", 0)
		setup.setOn(portal, "PlayerCountAt", 0)
		T.equal(gui.Enabled, true)
		T.equal(gui:GetAttribute("State"), "Loading")
		T.equal(root.Count.Text, "–")
		setup.setOn(portal, "PlayerCount", 1500)
		setup.setOn(portal, "PlayerCountAt", 5)
		T.equal(gui:GetAttribute("State"), "Open")
		T.equal(root.Title.Text, "Singleplayer")
		T.equal(root.Count.Text, "1.5K")
		T.equal(root.Playing.Text, "playing")
		T.equal(root.LineIcon.Icon:GetAttribute("Icon"), "Player")
		T.equal(root.TitleLock.Visible, false)
		T.equal(root.Count.AutoLocalize, false, "a value")
		T.equal(root.Playing.AutoLocalize, true, "a word")
		setup.set("DataLoadStatus", "Loading")
		T.equal(gui:GetAttribute("State"), "Locked")
		T.equal(root.TitleLock.Visible, true)
		T.equal(root.Count.Text, "1.5K", "the count is still known")
		setup.set("DataLoadStatus", "Loaded")
		T.equal(gui:GetAttribute("State"), "Open")

		local _, closed = bound(setup, "Multiplayer", 0, 5)
		T.equal(closed:GetAttribute("State"), "Closed")
		T.equal(closed.Board.Status.Visible, true)
		T.equal(closed.Board.Status.Text, "Coming soon")
		T.equal(closed.Board.Count.Visible, false, "no count on a closed portal")
		T.equal(closed.Board.LineIcon.Icon:GetAttribute("Icon"), "Lock")
	end)

	test("a refresh of the server that changes nothing touches nothing", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local portal, gui = bound(setup, "Singleplayer", 12, 5)
		gui.Board.Count.Text = "untouched"
		setup.setOn(portal, "PlayerCountAt", 35)
		T.equal(gui.Board.Count.Text, "untouched")
		setup.setOn(portal, "PlayerCount", 13)
		T.equal(gui.Board.Count.Text, "13")
	end)

	test("a portal that streams out and in again has one board, and it works", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local portal = bound(setup, "Singleplayer", 12, 5)
		setup.remove("Portal", portal)
		T.equal(portal:FindFirstChild("PortalBoard", true), nil)
		setup.add("Portal", portal)
		local gui = portal:FindFirstChild("PortalBoard", true)
		T.equal(gui.Board.Count.Text, "12")
		setup.setOn(portal, "PlayerCount", 13)
		T.equal(gui.Board.Count.Text, "13")
	end)

	test("the board stands on its anchor, or above the portal without one", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local _, withAnchor = bound(setup, "Singleplayer", 1, 5)
		T.near(withAnchor.StudsOffset.Y, Board.BottomOffset, 1e-5)
		local without = setup.portal("Singleplayer").PrimaryPart.PortalBoard
		T.near(without.StudsOffset.Y, 5 + Board.OffsetStuds + Board.BottomOffset, 1e-5)
		T.near(withAnchor.SizeOffset.Y, 0.5, 1e-5, "its lower edge stays where it is")
		T.equal(withAnchor.AlwaysOnTop, false)
	end)

	test("board texts: 14 px from any distance  whole and inside the board, also 40 % longer", function()
		local cases = {
			{ "Singleplayer", 12, "Loaded" },
			{ "Singleplayer", 99900, "Loaded" },
			{ "Singleplayer", 99900, "Loading" },
			{ "Multiplayer", 0, "Loaded" },
		} :: { { any } }
		for _, height in { 320, 360, 375, 390, 448, 800, 1080 } do
			for _, case in cases do
				local limit = BoardSight.limit(height, 70, Board)
				for _, distance in { Board.DistanceLowerLimit, (Board.DistanceLowerLimit + limit) / 2, limit } do
					local setup = LobbySignSetup.start(LobbySignSetup.PHONE, { DataLoadStatus = case[3] })
					local _, gui = bound(setup, case[1], case[2], 5)
					local stud = scaleAt(height, distance)
					local root = gui.Board
					LobbySignSetup.onScreen(setup.h, root, Board.WidthStuds * stud, Board.HeightStuds * stud)
					local label = `{case[1]} {case[2]} {case[3]} at {distance} on {height}`
					checkInside(setup, root, { setup.h.rect(root.Face) }, label)
					local previous = 0
					for _, name in { "LineIcon", "Count", "Playing", "Status" } do
						local item = root:FindFirstChild(name)
						if item.Visible then
							local x, _, width = setup.h.rect(item)
							T.isTrue(x >= previous - 0.5, `{label}: {name} runs into the text before it`)
							previous = x + if item:IsA("TextLabel") then item.TextBounds.X else width
						end
					end
					for _, name in { "Title", "Count", "Playing", "Status" } do
						local text = root:FindFirstChild(name)
						if text.Visible then
							local size = LobbySignSetup.drawn(setup.h, text)
							T.isTrue(size >= 14, `{label}: {name} {size} px`)
							local long = text.Text .. string.rep("n", math.ceil(0.4 * #text.Text))
							T.isTrue(LobbySignSetup.drawn(setup.h, text, long) >= 8, `{label}: longer {name}`)
						end
					end
				end
			end
		end
	end)

	test("no board is ever covered by another: 5 to 150 studs, every side, phone to 4K", function()
		local layouts = {
			{ "Open", "Closed" },
			{ "Closed", "Open" },
			{ "Locked", "Closed" }, -- after a failed load
			{ "Closed", "Closed" },
			{ "Open", "Open" }, -- one day
			{ "Open", "Closed", "Open", "Locked" },
		}
		local checked, without = 0, 0
		for _, states in layouts do
			local boards = row(states)
			for _, height in HEIGHTS do
				for angle = -85, 85, 17 do
					local hidden, reach = {}, {}
					for distance = 5, 150, 2.5 do
						local a = math.rad(angle)
						local cframe =
							camera(math.sin(a) * distance, math.cos(a) * distance, roblox.Vector3.new(0, 8, 0))
						hidden, reach = sight(cframe, height, boards, hidden)
						local shown = shownBoards(cframe, height, boards, hidden, reach)
						-- Wherever the camera turns: what lies apart when looked at lies apart at the edge.
						for _, turn in { { 50, 0 }, { -50, 0 }, { 25, -35 }, { -25, 35 } } do
							-- Yaw and pitch, never roll, as a Roblox camera.
							local yaw, pitch = math.rad(angle + turn[1]), math.rad(turn[2])
							local from = cframe.Position
							local ahead = roblox.Vector3.new(-math.sin(yaw), math.tan(pitch), -math.cos(yaw))
							local turned = roblox.CFrame.lookAt(from, from + ahead)
							local drawn = shownBoards(turned, height, boards, hidden, reach)
							for i, one in drawn do
								for j = i + 1, #drawn do
									T.isTrue(
										not covers(one.rect, drawn[j].rect, height),
										`{height} px, {distance} studs, {angle} degrees, turned {turn[1]} {turn[2]}`
									)
								end
							end
						end
						local label = `{table.concat(states, " ")} {height} px, {distance} studs, {angle} degrees`
						checked += 1
						for i, one in shown do
							for j = i + 1, #shown do
								T.isTrue(not LobbySignSetup.overlaps(one.rect, shown[j].rect), label)
							end
						end
						local all = shownBoards(cframe, height, boards, {}, {})
						if #all >= 2 and LobbySignSetup.overlaps(all[1].rect, all[2].rect) then
							without += 1
						end
						-- The open portal wins: a hidden open board has another open one in its way.
						local open, shownOpen = 0, 0
						for _, board in boards do
							if board.state == "Open" and drawnRect(cframe, height, board.position) then
								open += 1
								if not hidden[board.key] then
									shownOpen += 1
								end
							end
						end
						-- With the camera inside an open portal, the board around it is the one that shows.
						local inside = false
						for _, board in boards do
							local away = (board.position - cframe.Position).Magnitude
							inside = inside or away < Board.WidthStuds / 2 + Board.AirBack
						end
						T.isTrue(inside or shownOpen >= math.min(1, open), `{label}: no open board left`)
						if #all > 0 and distance > 2 * Lobby.Test.PortalOffsetX * #boards then -- all in front
							T.isTrue(#shown > 0, `{label}: no board at all`)
						end
					end
				end
			end
		end
		T.isTrue(checked > 20000, `{checked} views`)
		T.isTrue(without > 1000, `{without} views would overlap without the rule, so the sweep sees it`)
	end)

	test("from in front the distances alone keep the boards apart, and both show at the spawn", function()
		local boards = row({ "Open", "Closed" })
		for _, height in HEIGHTS do
			local limit = limitAt(height)
			for distance = 10, 240, 0.5 do
				local cframe = camera(0, distance, roblox.Vector3.new(0, 10, 0))
				local shown = shownBoards(cframe, height, boards, {}, {})
				if #shown == 2 then
					T.isTrue(not LobbySignSetup.overlaps(shown[1].rect, shown[2].rect), `{height} px, {distance} studs`)
				end
				T.equal(shown[1].board.state, "Open")
			end
			T.near(BoardSight.maxDistance("Closed", limit, Board), math.min(250, 1.8 * limit), 1e-9)
			T.equal(BoardSight.maxDistance("Locked", limit, Board), BoardSight.maxDistance("Closed", limit, Board))
			T.equal(BoardSight.maxDistance("Loading", limit, Board), 250)
			if height >= 390 then
				local spawnView = camera(0, Lobby.Test.PortalDistance + 12, roblox.Vector3.new(0, 10, 0))
				local hidden, reach = sight(spawnView, height, boards, {})
				T.equal(#shownBoards(spawnView, height, boards, hidden, reach), 2, `{height} px: both at the spawn`)
			end
		end
		T.near(limitAt(1080), 98.9, 0.1, "as the barrier sign")
	end)

	test("walking and turning: boards cover nothing between two checks either, and nothing flickers", function()
		local FRAMES = 6 -- at 60 a second, between two checks
		local STEP = 1.6 / FRAMES -- 16 studs a second
		local V = roblox.Vector3.new
		local shows, blinks, changesMost = 0, {}, 0
		-- `path(t)` is the camera after t frames; nil at the end. Checked every sixth frame, drawn in all.
		local function run(label: string, height: number, states: { string }, late: number, path: (number) -> any)
			local boards = row(states)
			local hidden, reach, changes = {}, {}, 0
			local t, cframe = 0, path(0)
			while cframe do
				if t == 0 or (t + late) % FRAMES == 0 then
					local before = next(hidden)
					hidden, reach = sight(cframe, height, boards, hidden)
					changes += if t > 0 and next(hidden) ~= before then 1 else 0
				end
				local shown = shownBoards(cframe, height, boards, hidden, reach)
				shows += if #shown == 2 then 1 else 0
				if #shown == 2 and covers(shown[1].rect, shown[2].rect, height) then
					table.insert(blinks, `{table.concat(states, " ")} {height} px, {label}, frame {t}`)
				end
				t += 1
				cframe = path(t)
			end
			changesMost = math.max(changesMost, changes)
		end
		for _, states in { { "Open", "Closed" }, { "Locked", "Closed" }, { "Open", "Open" } } do
			for _, height in { 320, 390, 1080 } do
				local far = 1.25 * Board.ShutReach * limitAt(height)
				for late = 0, 4, 2 do
					for angle = -80, 80, 16 do
						local a = math.rad(angle)
						run(`towards them from {angle} degrees`, height, states, late, function(t: number): any
							local d = far - t * STEP
							return if d > 20 then camera(math.sin(a) * d, math.cos(a) * d, V(0, 8, 0)) else nil
						end)
					end
					for _, depth in { 30, 60 } do
						run(`past them at {depth} studs`, height, states, late, function(t: number): any
							local x = -far + t * STEP
							return if x < far then camera(x, depth, V(x, 8, 0)) else nil
						end)
						run(`turning at {depth} studs`, height, states, late, function(t: number): any
							local yaw = math.rad(t * 3) -- twice around in 4 s
							local from = V(40, 12, depth)
							local to = from + V(math.sin(yaw), -0.1, math.cos(yaw))
							return if t < 240 then roblox.CFrame.lookAt(from, to) else nil
						end)
					end
				end
			end
		end
		T.equal(#blinks, 0, `{#blinks} frames, first {blinks[1]}`)
		T.isTrue(shows > 10000, `{shows} frames with two boards`)
		T.isTrue(changesMost <= 4, `{changesMost} changes on one way`)
	end)

	test("the controller hides the closed board beside the open one, only while the camera moves", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local function at(mode: string, x: number): any
			local portal = setup.portal(mode)
			portal.PrimaryPart.CFrame = roblox.CFrame.new(x, CENTRE_Y, 0)
			setup.setOn(portal, "PlayerCount", 12)
			setup.setOn(portal, "PlayerCountAt", 5)
			return portal.PrimaryPart.PortalBoard
		end
		local open, closed = at("Singleplayer", -14), at("Multiplayer", 14)
		local middle = roblox.Vector3.new(0, 10, 0)
		setup.look(camera(0, 57, middle), 390)
		T.near(open.DistanceUpperLimit, limitAt(390), 1e-3)
		T.near(closed.MaxDistance, 1.8 * limitAt(390), 1e-3)
		T.equal(open.MaxDistance, Board.MaxDistance)
		T.equal(open.Enabled, true)
		T.equal(closed.Enabled, true, "both at the spawn")
		setup.look(camera(60, 10, roblox.Vector3.new(0, 10, 0)), 390)
		T.equal(open.Enabled, true, "from the side the open one stays")
		T.equal(closed.Enabled, false)
		setup.set("DataLoadStatus", "Loading")
		T.equal(open.Enabled, true, "locked still goes before closed")
		T.equal(open.MaxDistance, Board.MaxDistance, "the first board keeps its reach")
		T.near(closed.MaxDistance, 1.8 * limitAt(390), 1e-3)
		setup.set("DataLoadStatus", "Loaded")
		setup.look(camera(0, 30, middle), 1080)
		T.equal(closed.Enabled, true, "back again")
		T.near(open.DistanceUpperLimit, limitAt(1080), 1e-3)
		closed.Enabled = false
		setup.advance(10)
		T.equal(closed.Enabled, false, "a camera at rest starts no check")
	end)

	test("icons stand in the middle of their row", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE, { DataLoadStatus = "Loading" })
		local _, gui = bound(setup, "Singleplayer", 12, 5)
		local root = gui.Board
		LobbySignSetup.onScreen(setup.h, root, Board.WidthStuds * 30, Board.HeightStuds * 30)
		for icon, text in { TitleLock = "Title", LineIcon = "Count" } do
			local _, iconY, iconWidth, iconHeight = setup.h.rect(root:FindFirstChild(icon))
			local _, textY, _, textHeight = setup.h.rect(root:FindFirstChild(text))
			T.near(iconWidth, iconHeight, 1, "a square")
			T.near(iconY + iconHeight / 2, textY + textHeight / 2, 1, icon)
		end
	end)

	test("white text is readable on every band and face", function()
		for mode, key in Board.Bands do
			local ratio = contrast(Ui.Colours.Text, Ui.Colours[key], 1)
			T.isTrue(ratio >= 4.5, string.format("%s %.2f:1", mode, ratio))
		end
		for _, key in { "Text", "TextMuted", "Select" } do
			T.isTrue(contrast(Ui.Colours[key], Ui.Colours.Surface, 1) >= 4.5, key)
		end
		T.isTrue(contrast(Ui.Colours.Text, Ui.Colours.Primary, 1) >= 4.5, "news title")
		T.isTrue(UiTheme.Gradient.HeaderBottom <= 1, "gradients only darken")
	end)

	test("news board: coming soon, countdown and unknown, and it ticks only towards a date", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local part = setup.newsBoard(10, 6)
		local root = part.NewsBoardGui.Board
		T.equal(root:GetAttribute("State"), "Loading")
		T.equal(root.NextUpdate.Text, "–")
		T.equal(root.Title.Text, "News")
		T.equal(root.LatestUpdateCaption.Text, "Latest update")
		T.equal(root.LatestUpdate.Text, "First Snow")
		setup.setWorkspace("LobbyNewsNextUpdateAt", 0)
		T.equal(root.NextUpdate.Text, "Coming soon")
		T.equal(root.NextUpdate.AutoLocalize, true)
		root.NextUpdate.Text = "untouched"
		setup.advance(10)
		T.equal(root.NextUpdate.Text, "untouched", "no update without a date")

		setup.setWorkspace("LobbyNewsNextUpdateAt", setup.now() + 2 * 86400 + 2.5)
		T.equal(root.NextUpdate.Text, "2d 00:00:03")
		T.equal(root.NextUpdate.AutoLocalize, false)
		setup.advance(0.4)
		T.equal(root.NextUpdate.Text, "2d 00:00:03")
		setup.advance(0.1)
		T.equal(root.NextUpdate.Text, "2d 00:00:02", "on the whole second")
		setup.setWorkspace("LobbyNewsNextUpdateAt", setup.now() + 1)
		setup.advance(1)
		T.equal(root.NextUpdate.Text, "Coming soon", "the date is over")

		setup.remove("NewsBoard", part)
		T.equal(part:FindFirstChild("NewsBoardGui"), nil)
		setup.add("NewsBoard", part)
		T.equal(part.NewsBoardGui.Board.NextUpdate.Text, "Coming soon")
	end)

	test("the news countdown starts at a fixed place, whatever the digits", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local part = setup.newsBoard(10, 6)
		setup.setWorkspace("LobbyNewsNextUpdateAt", setup.now() + 10 * 3600 + 2)
		local root = part.NewsBoardGui.Board
		LobbySignSetup.onScreen(setup.h, root, 480, 288)
		local label = root.NextUpdate
		local places, shifts, last = {}, 0, nil
		for _ = 1, 30 do
			setup.advance(1)
			setup.h.layout(root.Parent)
			local x = label.Position.X.Offset
			if last ~= nil and x ~= last then
				shifts += 1
			end
			last = x
			table.insert(places, x)
		end
		T.equal(label.TextXAlignment.Name, "Left")
		T.equal(shifts, 0, table.concat(places, " "))
		local middle = label.Position.X.Offset + label.TextBounds.X / 2
		T.near(middle, 240, 20, "still about in the middle")
		setup.setWorkspace("LobbyNewsNextUpdateAt", 0)
		T.equal(label.TextXAlignment.Name, "Center")
	end)

	test("news board: every line whole, inside the face, on boards of any size", function()
		for _, size in { { 10, 6 }, { 8, 6 }, { 20, 12 }, { 16, 6 } } do
			local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
			setup.setWorkspace("LobbyNewsNextUpdateAt", setup.now() + 300 * 86400)
			local part = setup.newsBoard(size[1], size[2])
			local gui = part.NewsBoardGui
			T.near(gui.PixelsPerStud * size[2], News.CanvasHeight, 1e-3)
			local root = gui.Board
			local label = `{size[1]}x{size[2]}`
			LobbySignSetup.onScreen(setup.h, root, News.CanvasHeight * size[1] / size[2], News.CanvasHeight)
			local _, faceY, _, faceHeight = setup.h.rect(root.Face)
			local lowest = 0
			local function check(name: string, line: number, floor: number)
				local text = root:FindFirstChild(name)
				local _, y, _, height = setup.h.rect(text)
				local wanted = text:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize
				T.isTrue(height >= wanted * line, `{label} {name}: letters are cut`)
				T.isTrue(y >= faceY and y + height <= faceY + faceHeight, `{label} {name} leaves the face`)
				T.isTrue(y + height >= lowest, `{label} {name} in order`)
				lowest = y + height
				local drawn = LobbySignSetup.drawn(setup.h, text)
				-- From 16 studs on a phone 390 px high, for the 10 x 6 board.
				local pixels = drawn / News.CanvasHeight * 6 * scaleAt(390, 16)
				T.isTrue(pixels >= floor, string.format("%s %s: %.1f px", label, name, pixels))
			end
			check("Title", Display.DisplayLine, 14)
			check("LatestUpdateCaption", Display.TextLine, 12)
			check("LatestUpdate", Display.DisplayLine, 14)
			check("NextUpdateCaption", Display.TextLine, 12)
			check("NextUpdate", Display.DisplayLine, if size[1] < 10 then 12 else 14)
		end
	end)

	test("no Roblox default look and nothing that takes clicks, with the number of instances", function()
		local setup = LobbySignSetup.start(LobbySignSetup.PHONE)
		local _, portalGui = bound(setup, "Singleplayer", 12, 5)
		local newsGui = setup.newsBoard(10, 6).NewsBoardGui
		T.equal(#portalGui:GetDescendants(), 26, "portal board")
		T.equal(#newsGui:GetDescendants(), 18, "news board")
		for _, gui in { portalGui, newsGui, (setup.gui("PortalCountdown")) } do
			for _, item in gui:GetDescendants() do
				if item:IsA("GuiObject") then
					T.equal(item.Active, false, item.Name)
					T.equal(item.BorderSizePixel, 0, item.Name)
				end
				if item:IsA("TextLabel") then
					T.equal(string.find(item.Font.Name, GOTHAM, 1, true), nil, item.Name)
					T.isTrue(item.Font.Name ~= "Legacy" and item.Font.Name ~= "SourceSans", item.Name)
				end
			end
		end
	end)
end)
