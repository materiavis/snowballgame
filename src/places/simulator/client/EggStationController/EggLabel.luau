--!strict
-- What hangs at one egg station (concept 7.9, 8.5, ADR 0023): a pill with the egg's name and price,
-- seen from far away, and the chances above it from closer by. Sizes are in pixels, so the text
-- stays readable at every distance. An egg that is not on sale shows a grey pill with a lock. A check
-- mark behind the price says that the player has enough coins; without them the pill is grey too.
-- Instances only; texts come from EggStationView, places from EggLayout.
--
-- Playtest handles: PlayerGui.EggStationLabel (attribute EggIndex) with Pill.{Title, Price, CheckSlot, Closed},
-- and PlayerGui.EggStationChances (attribute EggIndex) with Card.Body.Odds.<Rarity>.{Pet, Stars or
-- Crown, Rarity, Chance}.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local EggCard = require(script.Parent:WaitForChild("EggCard"))
local EggPrice = require(script.Parent:WaitForChild("EggPrice"))
local EggStationView = require(script.Parent:WaitForChild("EggStationView"))

local Style = Components.Style
local Ui = Theme.Config
local Config = PetUi.EggStation
local Pill = Config.Pill

export type View = {
	title: string,
	price: string,
	canBuy: boolean,
	rows: { EggStationView.OddsRow }, -- empty for an egg that is not on sale
	open: boolean,
}

export type Label = {
	adornee: Instance,
	offset: Vector3,
	setRows: (view: View) -> (),
	setPrice: (price: string, canBuy: boolean) -> (),
	setVisible: (visible: boolean) -> (),
	layout: (scale: number, wide: boolean) -> (),
	destroy: () -> (),
}

local EggLabel = {}

local function billboard(name: string, egg: number, adornee: Instance, offset: Vector3, distance: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui:SetAttribute("EggIndex", egg)
	gui.Adornee = adornee
	gui.StudsOffsetWorldSpace = offset
	-- Its lower edge stands on the anchor, so a higher label grows upwards.
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.MaxDistance = distance
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = false
	gui.ClipsDescendants = false
	gui.Active = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	return gui
end

function EggLabel.new(parent: Instance, adornee: Instance, egg: number, offset: Vector3): Label
	local gui = billboard("EggStationLabel", egg, adornee, offset, Config.PillDistance)
	local chances = billboard("EggStationChances", egg, adornee, offset, Config.ChancesDistance)

	-- The dark edge outside the white one, as on the card: the pill stands off from snow.
	local strong, normal = Theme.Tokens.Stroke.Strong, Theme.Tokens.Stroke.Normal
	local pointerEdge = Style.frame("PointerEdge", Theme.Colours.Outline, 1)
	pointerEdge.AnchorPoint = Vector2.new(0.5, 0.5)
	pointerEdge.Rotation = 45
	pointerEdge.Parent = gui
	local edge = Style.frame("Edge", Theme.Colours.Outline, 1)
	Style.corner(edge, Style.Round)
	edge.Parent = gui
	local pill = Style.frame("Pill", Theme.Colours.Primary, 3)
	Style.corner(pill, Style.Round)
	Style.stroke(pill, Theme.Colours.Snow, strong)
	Style.gradient(pill, Style.Sequence.Panel)
	pill.Parent = gui
	local pointer = Style.frame("Pointer", Theme.Colours.Snow, 2)
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Rotation = 45
	pointer.Parent = gui

	local function slot(name: string, icon: string): Frame
		local frame = Style.frame(name, nil, 3)
		Components.Icon.new(icon, 3).root.Parent = frame
		frame.Parent = pill
		return frame
	end
	local eggSlot = slot("EggSlot", "Egg")
	local lockSlot = slot("LockSlot", "Lock")
	local checkSlot = slot("CheckSlot", "Check")
	checkSlot.Visible = false
	local title = Style.label("Title", "", Config.Card.NameSize, 3, { display = true })
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = pill
	local closed = Style.label("Closed", Ui.Text.EggComingSoon, Ui.TextSize.Hint, 3, { bold = true })
	closed.TextXAlignment = Enum.TextXAlignment.Left
	closed.Parent = pill

	local place: () -> ()
	local price = EggPrice.new(3, false, function()
		place()
	end)
	price.root.Parent = pill
	local card = EggCard.new("Card", 1, false)
	card.root.Parent = chances

	local scale, isWide, isOpen = 1, false, false

	place = function()
		local height = Layout.px(Pill.Height, scale)
		local gap, pad = Layout.px(Pill.Gap, scale), Layout.px(Pill.PaddingX, scale)
		local icon = Layout.px(Pill.Icon, scale)
		local pointerSize = Layout.px(Pill.Pointer, scale)
		local total = Layout.px(Pill.MaxWidth, scale)
		local top = (height - icon) / 2
		local x = pad
		Style.place(eggSlot, { x = x, y = top, width = icon, height = icon })
		x += icon + gap // 2
		local nameWidth = Layout.px(Pill.NameWidth, scale)
		Style.place(title, { x = x, y = 0, width = nameWidth, height = height })
		x += math.ceil(title.TextBounds.X) + gap
		if isOpen then
			price.layout(x + price.width(), height / 2, scale)
			x += price.width()
			if checkSlot.Visible then
				local check = Layout.px(Pill.CheckIcon, scale)
				x += gap // 2
				Style.place(checkSlot, { x = x, y = (height - check) / 2, width = check, height = check })
				x += check
			end
		else
			Style.place(lockSlot, { x = x, y = top, width = icon, height = icon })
			x += icon + gap // 2
			Style.place(closed, { x = x, y = 0, width = Layout.px(Pill.TextWidth, scale), height = height })
			x += math.ceil(closed.TextBounds.X)
		end
		local width = x + pad
		Style.place(pill, { x = (total - width) // 2, y = pointerSize // 2, width = width, height = height })
		local left = (total - width) // 2
		local out = strong + normal
		Style.place(edge, {
			x = left - out,
			y = pointerSize // 2 - out,
			width = width + 2 * out,
			height = height + 2 * out,
		})
		pointerEdge.Position = UDim2.fromOffset(total // 2, pointerSize // 2 + height)
		pointerEdge.Size = UDim2.fromOffset(pointerSize + 2 * normal, pointerSize + 2 * normal)
		pointer.Position = UDim2.fromOffset(total // 2, pointerSize // 2 + height)
		pointer.Size = UDim2.fromOffset(pointerSize, pointerSize)
		gui.Size = UDim2.fromOffset(total, height + 2 * pointerSize)
	end

	local function layout()
		Style.scaleText(gui, scale)
		price.layout(0, 0, scale)
		place()
		local wideWidth = if isWide then Config.Card.WideWorldWidth else Config.Card.WorldWidth
		local width = Layout.px(wideWidth, scale)
		local height = card.layout(strong, strong, width, scale, isWide, false)
		local below = gui.Size.Y.Offset + Layout.px(Ui.Gap, scale)
		chances.Size = UDim2.fromOffset(width + 2 * strong, height + 2 * strong + below)
	end
	for _, label in { title, closed } do
		label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	end

	gui.Parent = parent
	chances.Parent = parent

	local visible = true
	local function apply()
		gui.Enabled = visible
		chances.Enabled = visible and isOpen
	end

	local function setPrice(text: string, canBuy: boolean)
		price.set(text, canBuy)
		checkSlot.Visible = isOpen and canBuy
		pill.BackgroundColor3 = if isOpen and canBuy then Theme.Colours.Primary else Theme.SurfaceRaised
		place()
	end

	return table.freeze({
		adornee = adornee,
		offset = offset,
		setRows = function(view: View)
			isOpen = view.open
			title.Text = view.title
			price.root.Visible = view.open
			lockSlot.Visible = not view.open
			closed.Visible = not view.open
			setPrice(view.price, view.canBuy)
			card.setRows(view.rows)
			layout()
			apply()
		end,
		setPrice = setPrice,
		setVisible = function(nextVisible: boolean)
			visible = nextVisible
			apply()
		end,
		layout = function(nextScale: number, wide: boolean)
			scale, isWide = nextScale, wide
			layout()
		end,
		destroy = function()
			gui:Destroy()
			chances:Destroy()
		end,
	})
end

return table.freeze(EggLabel)
