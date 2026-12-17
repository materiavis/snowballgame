--!strict
-- The board above a portal (concept 7.1, ADR 0027): the mode on a coloured band, and under it how
-- many play, or "Coming soon". A lock marks a portal that does not open, so the state never hangs on
-- the colour of the band.
--
-- Everything is sized in studs, so it reads like a sign in the world. The distance from which it keeps
-- its size on the screen, and the one up to which it shows, come from BoardSight.
--
-- Playtest handle: BillboardGui PortalBoard (attribute State: Open, Loading, Locked, Closed) with
-- Title, Count, Playing and Status.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local ComponentParts = UiFolder:WaitForChild("Components")
local Icon = require(ComponentParts:WaitForChild("Icon"))
local Style = require(ComponentParts:WaitForChild("Style"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local LobbyConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Lobby")) :: any
local PortalText = require(script.Parent:WaitForChild("PortalText"))

export type PortalBoard = {
	gui: BillboardGui,
	root: Frame, -- everything that is drawn
	set: (board: PortalText.Board) -> (),
	-- From `limit` studs on it keeps its size on the screen; beyond `max` it is gone.
	setDistances: (limit: number, max: number) -> (),
}

-- One part of a centred row: an icon of `width` studs, or a text in a box of that width.
type Item = { gui: GuiObject, label: TextLabel?, width: number, gap: number }

local Display = LobbyConfig.Display
local config = Display.Board

local MAX_TEXT_SIZE = 100

local PortalBoard = {}

PortalBoard.NAME = "PortalBoard"

local function times(colour: Color3, factor: number): Color3
	return Color3.new(colour.R * factor, colour.G * factor, colour.B * factor)
end

-- Band and face in one frame, so both share its round corners.
local function faceColours(band: Color3, bandShare: number): ColorSequence
	local low = times(Theme.Surface, Theme.Tokens.Gradient.PanelBottom)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, band),
		ColorSequenceKeypoint.new(bandShare - 0.005, times(band, config.BandBottom)),
		ColorSequenceKeypoint.new(bandShare + 0.005, Theme.Surface),
		ColorSequenceKeypoint.new(1, low),
	})
end

-- `offset` is the point the board stands on, from its parent.
function PortalBoard.new(mode: string, offset: Vector3): PortalBoard
	local gui = Instance.new("BillboardGui")
	gui.Name = PortalBoard.NAME
	gui.Size = UDim2.fromScale(config.WidthStuds, config.HeightStuds)
	gui.SizeOffset = Vector2.new(0, 0.5) -- it grows upwards with the distance, never into the portal
	gui.StudsOffset = offset
	gui.DistanceLowerLimit = config.DistanceLowerLimit
	gui.LightInfluence = 0
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local root = Style.frame("Board", nil, 1)
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui

	-- Studs on the board.
	local function put(item: GuiObject, x: number, y: number, width: number, height: number)
		item.Position = UDim2.fromScale(x / config.WidthStuds, y / config.HeightStuds)
		item.Size = UDim2.fromScale(width / config.WidthStuds, height / config.HeightStuds)
	end

	-- Plates instead of strokes: a stroke has a fixed width in pixels.
	local function plate(name: string, colour: Color3, inset: number, zIndex: number): Frame
		local frame = Style.frame(name, colour, zIndex)
		local height = config.HeightStuds - 2 * inset
		Style.corner(frame, UDim.new((config.Corner - inset) / height, 0))
		put(frame, inset, inset, config.WidthStuds - 2 * inset, height)
		frame.Parent = root
		return frame
	end
	local edge = config.Outline + config.Border
	plate("Outline", Theme.Colours.Outline, 0, 1)
	plate("Border", Theme.Colours.Snow, config.Outline, 2)
	local face = plate("Face", Theme.Colours.Snow, edge, 3) -- the gradient multiplies it
	local bandShare = config.BandHeight / (config.HeightStuds - 2 * edge)
	local gradient = Style.gradient(face, Style.Sequence.Plain)

	local room = config.WidthStuds - 2 * (edge + config.PaddingX)
	local withIcon = room - config.Icon - config.IconGap

	local function text(name: string, width: number, gap: number, options: Style.LabelOptions): (TextLabel, Item)
		-- The box sets the size, in studs. The limit is only the most Roblox fits a text to.
		local label = Style.label(name, "", MAX_TEXT_SIZE, 4, options)
		label.TextWrapped = false
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = root
		return label, { gui = label, label = label, width = width, gap = gap }
	end
	local function icon(name: string, iconName: string): (Icon.Icon, Item)
		local slot = Style.frame(name, nil, 4)
		slot.Parent = root
		local created = Icon.new(iconName, 4)
		created.root.Parent = slot
		return created, { gui = slot, width = config.Icon, gap = config.IconGap }
	end

	local _, titleLock = icon("TitleLock", "Lock")
	local title, titleItem = text("Title", room, 0, { display = true })
	local lineIcon, lineIconItem = icon("LineIcon", "Player")
	local count, countItem = text("Count", config.CountWidth, config.WordGap, { bold = true, autoLocalize = false })
	local playing, playingItem = text("Playing", withIcon - config.CountWidth - config.WordGap, 0, { bold = true })
	local status, statusItem = text("Status", withIcon, 0, { bold = true })
	playing.Text = config.Playing
	status.Text = Theme.Config.Text.PortalClosed

	-- The text's width in studs. Its box is a fixed share of the board, so this holds at any distance.
	local function widthOf(item: Item): number
		local label = item.label
		if label == nil then
			return item.width
		end
		local pixels = label.AbsoluteSize.X
		return if pixels > 0 then math.min(item.width, label.TextBounds.X / pixels * item.width) else 0
	end

	local placed: { [GuiObject]: number } = {}
	local function row(items: { Item }, y: number, height: number)
		local shown: { Item } = {}
		local total = 0
		for _, item in items do
			if item.gui.Visible then
				if #shown > 0 then
					total += shown[#shown].gap
				end
				table.insert(shown, item)
				total += widthOf(item)
			end
		end
		local x = (config.WidthStuds - total) / 2
		for _, item in shown do
			-- Text sizes move in whole pixels, so widths step a little while the player walks.
			local last = placed[item.gui]
			if last == nil or math.abs(last - x) > config.MoveFrom then
				placed[item.gui] = x
				if item.label then
					put(item.gui, x, y, item.width, height)
				else
					put(item.gui, x, y + (height - item.width) / 2, item.width, item.width) -- a square
				end
			end
			x += widthOf(item) + item.gap
		end
	end

	local titleHeight = config.TitleSize * Display.DisplayLine
	local lineHeight = config.LineSize * Display.TextLine
	local lineSpace = config.HeightStuds - 2 * edge - config.BandHeight
	local function arrange()
		row({ titleLock, titleItem }, edge + (config.BandHeight - titleHeight) / 2, titleHeight)
		row(
			{ lineIconItem, countItem, playingItem, statusItem },
			edge + config.BandHeight + (lineSpace - lineHeight) / 2,
			lineHeight
		)
	end
	for _, label in { title, count, playing, status } do
		label:GetPropertyChangedSignal("TextBounds"):Connect(arrange)
	end

	local last = ""
	return table.freeze({
		gui = gui,
		root = root,
		setDistances = function(limit: number, max: number)
			gui.DistanceUpperLimit = limit
			gui.MaxDistance = max
		end,
		set = function(board: PortalText.Board)
			local key = `{board.title}|{board.state}|{board.count}`
			if key == last then
				return
			end
			last = key
			local closed = board.state == "Closed"
			local shut = closed or board.state == "Locked"
			gui:SetAttribute("State", board.state)
			gradient.Color =
				faceColours(Theme.Colours[if shut then config.Bands.Shut else config.Bands[mode]], bandShare)
			title.Text = board.title
			count.Text = board.count
			-- The band's lock is for this player only; a closed portal says it in its line.
			titleLock.gui.Visible = board.state == "Locked"
			titleItem.width = if board.state == "Locked" then config.LockedTitleWidth else room
			lineIcon.set(if closed then "Lock" else "Player")
			count.Visible = not closed
			playing.Visible = not closed
			status.Visible = closed
			table.clear(placed)
			arrange()
		end,
	})
end

return table.freeze(PortalBoard)
