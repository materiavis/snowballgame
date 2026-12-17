--!strict
-- The pictures of the hatch reveal (concept 7.9 "own effect per rarity"): egg with its crack and
-- glow, the burst, the pet with its card, and the soft colour at the screen edges. Built from
-- Frames and icons, so nothing needs its own upload. Instances only; EggReveal runs the times.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local PetPicture = require(script.Parent.Parent:WaitForChild("PetsWindowController"):WaitForChild("PetPicture"))
local EggStationView = require(script.Parent:WaitForChild("EggStationView"))

local Style = Components.Style
local Ui = Theme.Config
local Config = PetUi.EggReveal

local GOLDEN_ANGLE = math.pi * (3 - math.sqrt(5))
local Z = { Back = 1, Egg = 4, Front = 6 }

export type Burst = {
	root: Frame,
	flecks: Frame, -- grows from BurstFrom to its full size and takes the flecks along
	bars: Frame, -- turns
	rings: { { frame: Frame, stroke: UIStroke, size: number } },
}

local Parts = {}

local LENGTHS = {
	"Size",
	"CentreY",
	"Egg",
	"EggY",
	"Circle",
	"CircleY",
	"CardWidth",
	"CardTop",
	"CardPaddingX",
	"CardPaddingY",
	"LineIcon",
	"LineGap",
	"CrackThickness",
	"RingFrom",
	"RingTo",
	"RingStep",
	"RingThickness",
	"BarLength",
	"BarWidth",
	"TintWidth",
}

-- The config's lengths in real pixels. Not a UIScale: text sizes would depend on it.
function Parts.measures(scale: number): any
	local result = {}
	for _, key in LENGTHS do
		result[key] = math.floor(Config[key] * scale + 0.5)
	end
	result.Lines = {}
	for key, height in Config.Lines do
		result.Lines[key] = math.floor(height * scale + 0.5)
	end
	result.Glow = {}
	for index = 1, Config.GlowSteps do
		local share = (index - 1) / (Config.GlowSteps - 1)
		result.Glow[index] = (Config.GlowFrom + (Config.GlowTo - Config.GlowFrom) * share) * scale
	end
	return result
end

local function colourOf(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function rainbow(stops: { { number } }): ColorSequence
	local points = {}
	for index, rgb in stops do
		table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#stops - 1), colourOf(rgb)))
	end
	return ColorSequence.new(points)
end

local function centred(gui: GuiObject, x: number, y: number, width: number, height: number)
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Position = UDim2.fromOffset(x, y)
	gui.Size = UDim2.fromOffset(width, height)
end

-- Rainbow rarities go through the colours, the others have their one fill colour.
local function effectColour(view: EggStationView.Reveal, index: number): Color3
	if view.rarity == "Secret" then
		return colourOf(Config.Rainbow[(index - 1) % #Config.Rainbow + 1])
	end
	return Theme.RarityFill[view.rarity]
end

-- The square everything sits in. Its children count from the middle point of the reveal.
function Parts.stage(m: any): Frame
	local root = Style.frame("Reveal", nil, Z.Back)
	root.Size = UDim2.fromOffset(m.Size, m.Size)
	return root
end

function Parts.egg(view: EggStationView.Reveal, stage: Frame, m: any): (Frame, Frame, Frame)
	local x, y = m.Size / 2, m.CentreY + m.EggY
	local glow = Style.frame("Glow", nil, Z.Back)
	centred(glow, x, y, 0, 0)
	for index, diameter in m.Glow do
		local circle = Style.frame(`Circle{index}`, Theme.RarityFill[view.rarity], Z.Back)
		circle.BackgroundTransparency = Config.GlowTransparency
		centred(circle, 0, 0, diameter, diameter)
		Style.corner(circle, Style.Round)
		circle.Parent = glow
	end
	glow.Visible = false
	glow.Parent = stage

	local egg = Style.frame("Egg", nil, Z.Egg)
	centred(egg, x, y, m.Egg, m.Egg)
	Components.Icon.new("Egg", Z.Egg).root.Parent = egg
	local crack = Style.frame("Crack", nil, Z.Egg + 1)
	crack.Size = UDim2.fromScale(1, 1)
	for index = 2, #Config.Crack do
		local from, to = Config.Crack[index - 1], Config.Crack[index]
		local dx, dy = (to[1] - from[1]) * m.Egg, (to[2] - from[2]) * m.Egg
		local piece = Style.frame(`Piece{index - 1}`, Theme.Colours.Outline, Z.Egg + 1)
		local length = math.sqrt(dx * dx + dy * dy) + m.CrackThickness / 2
		centred(piece, (from[1] + to[1]) / 2 * m.Egg, (from[2] + to[2]) / 2 * m.Egg, length, m.CrackThickness)
		piece.Rotation = math.deg(math.atan2(dy, dx))
		Style.corner(piece, Style.Round)
		piece.Parent = crack
	end
	crack.Visible = false
	crack.Parent = egg
	egg.Parent = stage
	return egg, crack, glow
end

function Parts.burst(view: EggStationView.Reveal, stage: Frame, m: any, scale: number): Burst
	local effects = Config.Effects[view.rarity]
	local root = Style.frame("Burst", nil, Z.Back)
	centred(root, m.Size / 2, m.CentreY + m.CircleY, m.Size, m.Size)
	local middle = m.Size / 2

	local bars = Style.frame("Bars", nil, Z.Back)
	centred(bars, middle, middle, m.Size, m.Size)
	for index = 1, effects.Bars do
		local bar = Style.frame(`Bar{index}`, effectColour(view, index), Z.Back)
		centred(bar, middle, middle, m.BarWidth, m.BarLength)
		bar.Rotation = (index - 1) * 180 / effects.Bars
		-- Full near the pet, gone at both ends.
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, Config.BarTransparency),
			NumberSequenceKeypoint.new(0.8, Config.BarTransparency),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = bar
		bar.Parent = bars
	end
	bars.Parent = root

	local rings = {}
	for index = 1, effects.Rings do
		local ring = Style.frame(`Ring{index}`, nil, Z.Back + 1)
		centred(ring, middle, middle, m.RingFrom, m.RingFrom)
		Style.corner(ring, Style.Round)
		local stroke = Style.stroke(ring, effectColour(view, index), m.RingThickness)
		ring.Parent = root
		table.insert(rings, { frame = ring, stroke = stroke, size = m.RingTo + (index - 1) * m.RingStep })
	end

	-- Places from the golden angle: spread evenly without a pattern, and the same every time.
	local flecks = Style.frame("Flecks", nil, Z.Back + 2)
	centred(flecks, middle, middle, m.Size * Config.BurstFrom, m.Size * Config.BurstFrom)
	for index = 1, effects.Flecks do
		local arc = math.rad(Config.FleckArc)
		local angle = -(math.pi + arc) / 2 + index * GOLDEN_ANGLE % (2 * math.pi) * arc / (2 * math.pi)
		local distance = (Config.FleckInner + (index % Config.FleckSteps) * Config.FleckStep) / 2
		local size = Config.FleckSizes[index % #Config.FleckSizes + 1]
		local position = UDim2.fromScale(0.5 + math.cos(angle) * distance, 0.5 + math.sin(angle) * distance)
		local width = size * scale
		local fleck: GuiObject
		if view.rarity == "Common" then
			local puff = Style.frame(`Fleck{index}`, Theme.Colours.Snow, Z.Back + 2)
			Style.corner(puff, Style.Round)
			Style.stroke(puff, Theme.RarityFill.Common, Theme.Tokens.Stroke.Normal)
			fleck = puff
			width *= 0.6
		else
			local star =
				Style.label(`Fleck{index}`, view.sparkle, size, Z.Back + 2, { bold = true, autoLocalize = false })
			star.TextColor3 = if index % 3 == 0 then colourOf(view.rgb) else effectColour(view, index)
			Style.worldText(star);
			(star:FindFirstChildOfClass("UIStroke") :: UIStroke).Thickness = Config.FleckOutline
			fleck = star
			width *= 1.4 -- room for the line of the font
		end
		fleck.AnchorPoint = Vector2.new(0.5, 0.5)
		fleck.Position = position
		fleck.Size = UDim2.fromOffset(width, width)
		fleck.Parent = flecks
	end
	flecks.Parent = root
	root.Parent = stage
	return { root = root, flecks = flecks, bars = bars, rings = rings }
end

-- The pet's picture over its card. Returns the group and its UIScale for the pop.
function Parts.pet(view: EggStationView.Reveal, newText: string, stage: Frame, m: any): (Frame, UIScale)
	local group = Style.frame("Pet", nil, Z.Front)
	centred(group, m.Size / 2, m.CentreY, m.Size, m.Size)
	local scale = Instance.new("UIScale")
	scale.Parent = group
	local middle = m.Size / 2
	local strong, normal = Theme.Tokens.Stroke.Strong, Theme.Tokens.Stroke.Normal
	local isSecret = view.rarity == "Secret"
	local colour = colourOf(view.rgb)

	local function edge(name: string, width: number, height: number, x: number, y: number, corner: UDim)
		local frame = Style.frame(name, Theme.Colours.Outline, Z.Front)
		centred(frame, x, y, width + 2 * (strong + normal), height + 2 * (strong + normal))
		Style.corner(frame, corner)
		frame.Parent = group
	end

	local lines = m.Lines
	local height = lines.New + lines.Name + lines.Rarity + lines.Bonus + 2 * m.CardPaddingY
	local cardY = middle + m.CardTop + height / 2
	local radius = Theme.Tokens.Radius.Normal

	local circleY = middle + m.CircleY
	edge("CircleEdge", m.Circle, m.Circle, middle, circleY, Style.Round)
	local circle =
		Style.frame("Circle", if isSecret then Theme.Colours.Snow else Theme.RarityFill[view.rarity], Z.Front + 1)
	centred(circle, middle, circleY, m.Circle, m.Circle)
	Style.corner(circle, Style.Round)
	Style.stroke(circle, Theme.Colours.Snow, strong)
	local shade = Style.gradient(circle, if isSecret then rainbow(Config.Rainbow) else Style.Sequence.Panel)
	if isSecret then
		shade.Rotation = 30
	end
	circle.Parent = group
	local paw = PetPicture.new(Z.Front + 2)
	centred(paw.root, middle, circleY, m.Circle * Config.Paw, m.Circle * Config.Paw)
	paw.root.Parent = group

	edge("CardEdge", m.CardWidth, height, middle, cardY, UDim.new(0, radius + strong + normal))
	local card = Style.frame("Card", if isSecret then Theme.Colours.Snow else Theme.Surface, Z.Front + 3)
	centred(card, middle, cardY, m.CardWidth, height)
	Style.corner(card, UDim.new(0, radius))
	Style.stroke(card, if isSecret then Theme.Colours.Snow else colour, strong)
	local face = Style.gradient(card, if isSecret then rainbow(Config.RainbowCard) else Style.Sequence.Panel)
	if isSecret then
		face.Rotation = 10
	end
	card.Parent = group

	local inner = m.CardWidth - 2 * m.CardPaddingX
	local y = m.CardPaddingY
	local function row(name: string, rowHeight: number): Frame
		local frame = Style.frame(name, nil, Z.Front + 4)
		Style.place(frame, { x = m.CardPaddingX, y = y, width = inner, height = rowHeight })
		frame.Parent = card
		y += rowHeight
		return frame
	end
	local function fill(label: TextLabel, parent: Frame)
		label.Size = UDim2.fromScale(1, 1)
		label.Parent = parent
	end
	fill(Style.label("Text", newText, Ui.TextSize.Hint, Z.Front + 4, { bold = true }), row("New", lines.New))
	fill(Style.label("Text", view.name, Config.NameSize, Z.Front + 4, { display = true }), row("PetName", lines.Name))

	-- A symbol and a text, centred together. The text's box does not depend on its own width.
	local function pair(parent: Frame, symbol: GuiObject, symbolWidth: () -> number, text: TextLabel)
		text.TextXAlignment = Enum.TextXAlignment.Left
		symbol.Parent = parent
		text.Parent = parent
		local rowHeight = parent.Size.Y.Offset
		local function place()
			local width = symbolWidth()
			local left = math.max(0, (inner - width - m.LineGap - text.TextBounds.X) / 2)
			symbol.Position = UDim2.fromOffset(left, (rowHeight - symbol.Size.Y.Offset) / 2)
			text.Position = UDim2.fromOffset(left + width + m.LineGap, 0)
		end
		text.Size = UDim2.fromOffset(inner - symbolWidth() - m.LineGap, rowHeight)
		text:GetPropertyChangedSignal("TextBounds"):Connect(place)
		if symbol:IsA("TextLabel") then
			symbol:GetPropertyChangedSignal("TextBounds"):Connect(function()
				text.Size = UDim2.fromOffset(inner - symbolWidth() - m.LineGap, rowHeight)
				place()
			end)
		end
		place()
	end
	local function icon(name: string): Frame
		local frame = Style.frame(name, nil, Z.Front + 4)
		frame.Size = UDim2.fromOffset(m.LineIcon, m.LineIcon)
		Components.Icon.new(name, Z.Front + 4).root.Parent = frame
		return frame
	end

	local rarityRow = row("Rarity", lines.Rarity)
	local rarityName = Style.label("RarityName", view.rarityName, Ui.TextSize.Hint, Z.Front + 4, { bold = true })
	rarityName.TextColor3 = colour
	if view.stars == "" then
		pair(rarityRow, icon("Crown"), function()
			return m.LineIcon
		end, rarityName)
	else
		local stars =
			Style.label("Stars", view.stars, Ui.TextSize.Hint, Z.Front + 4, { bold = true, autoLocalize = false })
		stars.TextColor3 = colour
		stars.TextXAlignment = Enum.TextXAlignment.Left
		stars.Size = UDim2.fromOffset(inner / 2, lines.Rarity)
		pair(rarityRow, stars, function()
			return math.ceil(stars.TextBounds.X)
		end, rarityName)
	end
	pair(row("Bonus", lines.Bonus), icon("Coins"), function()
		return m.LineIcon
	end, Style.label("Value", view.bonusText, Config.BonusSize, Z.Front + 4, { display = true, autoLocalize = false }))
	group.Visible = false
	group.Parent = stage
	return group, scale
end

-- Four soft edges. Returns the frames with the transparency each one fades to.
function Parts.tint(view: EggStationView.Reveal, parent: Instance, width: number): { Frame }
	local edges = {
		{ UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, width), 90 },
		{ UDim2.new(0, 0, 1, -width), UDim2.new(1, 0, 0, width), 270 },
		{ UDim2.fromScale(0, 0), UDim2.new(0, width, 1, 0), 0 },
		{ UDim2.new(1, -width, 0, 0), UDim2.new(0, width, 1, 0), 180 },
	}
	local frames = {}
	for index, data in edges do
		local frame = Style.frame(`Tint{index}`, effectColour(view, 2 * index - 1), 1)
		frame.Position, frame.Size = data[1] :: UDim2, data[2] :: UDim2
		frame.BackgroundTransparency = 1
		local fade = Instance.new("UIGradient")
		fade.Rotation = data[3] :: number
		fade.Transparency = NumberSequence.new(0, 1)
		fade.Parent = frame
		frame.Parent = parent
		table.insert(frames, frame)
	end
	return frames
end

return table.freeze(Parts)
