--!strict
-- The portal boards and the news board as they are built (#198, ADR 0024): states, texts that fit at
-- every distance, contrast, and how often they change.

local T = require("../../../TestKit")
local LobbySignSetup = require("./LobbySignSetup")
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

	test(
		"board texts: 14 px from any distance (12 px on a 320 px high viewport), whole and inside the board, also 40 % longer",
		function()
			local cases = {
				{ "Singleplayer", 12, "Loaded" },
				{ "Singleplayer", 99900, "Loaded" },
				{ "Singleplayer", 99900, "Loading" },
				{ "Multiplayer", 0, "Loaded" },
			} :: { { any } }
			for _, height in { 320, 360, 375, 390, 448, 800, 1080 } do
				for _, case in cases do
					for _, distance in { Board.DistanceLowerLimit, 29, Board.DistanceUpperLimit } do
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
								T.isTrue(size >= if height < 360 then 12 else 14, `{label}: {name} {size} px`)
								local long = text.Text .. string.rep("n", math.ceil(0.4 * #text.Text))
								T.isTrue(LobbySignSetup.drawn(setup.h, text, long) >= 8, `{label}: longer {name}`)
							end
						end
					end
				end
			end
		end
	)

	test("two boards of the test layout do not touch from the spawn", function()
		local distance = Lobby.Test.PortalDistance + 12 -- the camera stands behind the player
		local width = Board.WidthStuds * distance / Board.DistanceUpperLimit
		T.isTrue(width < 2 * Lobby.Test.PortalOffsetX, `{width} studs`)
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
