--!strict
-- The chances of an egg: one row per pet with its rarity (colour, stars or crown) and chance. The
-- same card hangs at the station and stands on the screen at the prompt; there it also has the
-- egg's name, the price and a message line. Instances only, it takes no input.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local PetPicture = require(script.Parent.Parent:WaitForChild("PetsWindowController"):WaitForChild("PetPicture"))
local EggLayout = require(script.Parent:WaitForChild("EggLayout"))
local EggPrice = require(script.Parent:WaitForChild("EggPrice"))
local EggStationView = require(script.Parent:WaitForChild("EggStationView"))

local Style = Components.Style
local Ui = Theme.Config
local Config = PetUi.EggStation.Card

type RowView = {
	root: Frame,
	place: (row: EggLayout.Row) -> (),
}

export type EggCard = {
	root: Frame,
	setRows: (rows: { EggStationView.OddsRow }) -> (),
	setHeader: (title: string, price: string, canBuy: boolean) -> (),
	setMessage: (message: EggStationView.Message?) -> (),
	-- A short bounce: the press was seen, the message says why nothing happens.
	nudge: () -> (),
	-- Returns the height without the message line.
	layout: (x: number, y: number, width: number, scale: number, wide: boolean, compact: boolean) -> number,
}

local EggCard = {}

local function rowView(data: EggStationView.OddsRow, zIndex: number): RowView
	local root = Style.frame(data.rarity, nil, zIndex)
	root.Size = UDim2.fromScale(1, 1)
	local colour = Color3.fromRGB(data.rgb[1], data.rgb[2], data.rgb[3])

	local paw = PetPicture.new(zIndex)
	for _, part in paw.root:GetChildren() do
		if part:IsA("Frame") then
			part.BackgroundColor3 = colour
		end
	end
	paw.root.Parent = root
	local name = Style.label("Pet", data.pet, Ui.TextSize.Hint, zIndex)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Parent = root
	local stars = Style.label("Stars", data.stars, Config.StarSize, zIndex, { bold = true, autoLocalize = false })
	stars.TextColor3 = colour
	stars.TextXAlignment = Enum.TextXAlignment.Right
	stars.Parent = root
	local crown: any = nil
	if data.stars == "" then
		local created = Components.Icon.new("Crown", zIndex)
		created.root.Name = "Crown"
		created.root.AnchorPoint = Vector2.new(1, 0.5)
		created.root.Parent = root
		crown = created
	end
	local rarityName = Style.label("Rarity", data.rarityName, Ui.TextSize.Hint, zIndex, { bold = true })
	rarityName.TextColor3 = colour
	rarityName.TextXAlignment = Enum.TextXAlignment.Left
	rarityName.Parent = root
	local chance =
		Style.label("Chance", data.chance, Config.ChanceSize, zIndex, { display = true, autoLocalize = false })
	chance.TextXAlignment = Enum.TextXAlignment.Right
	chance.Parent = root

	return {
		root = root,
		place = function(row: EggLayout.Row)
			Style.place(paw.root, row.paw)
			Style.place(name, row.name)
			Style.place(stars, row.stars)
			if crown then
				local size = math.min(row.stars.height, Config.Crown)
				crown.root.Position =
					UDim2.fromOffset(row.stars.x + row.stars.width, row.stars.y + row.stars.height / 2)
				crown.root.Size = UDim2.fromOffset(size, size)
			end
			rarityName.Visible = row.rarityName ~= nil
			if row.rarityName then
				Style.place(rarityName, row.rarityName)
			end
			Style.place(chance, row.chance)
		end,
	}
end

function EggCard.new(name: string, zIndex: number, docked: boolean): EggCard
	local root = Style.frame(name, nil, zIndex)
	-- Everything sits in Body, which bounces round its own middle.
	local body = Style.frame("Body", nil, zIndex)
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = root
	-- The dark edge outside the white one, so the card stands off from snow.
	local edge = Style.frame("Edge", Theme.Colours.Outline, zIndex)
	local strong, normal = Theme.Tokens.Stroke.Strong, Theme.Tokens.Stroke.Normal
	local corner = Theme.Tokens.Radius.Normal
	edge.BackgroundTransparency = 1
	edge.Position = UDim2.fromOffset(-strong, -strong)
	edge.Size = UDim2.new(1, 2 * strong, 1, 2 * strong)
	Style.corner(edge, UDim.new(0, corner + strong))
	Style.stroke(edge, Theme.Colours.Outline, normal)
	edge.Parent = body
	local panel = Style.frame("Panel", Theme.Surface, zIndex)
	panel.BackgroundTransparency = Ui.PanelTransparency
	panel.Size = UDim2.fromScale(1, 1)
	Style.corner(panel, UDim.new(0, corner))
	Style.stroke(panel, Theme.Colours.Snow, strong)
	Style.gradient(panel, Style.Sequence.Panel)
	panel.Parent = body

	local odds = Style.frame("Odds", nil, zIndex + 1)
	odds.Size = UDim2.fromScale(1, 1)
	odds.Parent = body

	local relayout: () -> () = function() end
	local header: Frame? = nil
	local title: TextLabel? = nil
	local eggSlot: Frame? = nil
	local price: EggPrice.EggPrice? = nil
	local message: any = nil
	if docked then
		local frame = Style.frame("Header", nil, zIndex + 1)
		frame.Parent = body
		local slot = Style.frame("IconSlot", nil, zIndex + 1)
		slot.Parent = frame
		Components.Icon.new("Egg", zIndex + 1).root.Parent = slot
		local label = Style.label("Title", "", Config.NameSize, zIndex + 1, { display = true })
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = frame
		local created = EggPrice.new(zIndex + 1, true, function()
			relayout()
		end)
		created.root.Parent = frame
		local line = Components.MessageLine.new("Message", zIndex + 1)
		line.root.Parent = body
		header, title, eggSlot, price, message = frame, label, slot, created, line
	end

	local rows: { RowView } = {}
	local dividers: { Frame } = {}
	local last: { x: number, y: number, width: number, scale: number, wide: boolean, compact: boolean }? = nil
	local hasMessage = false

	local function layout(): number
		local at = last
		if at == nil then
			return 0
		end
		local card = EggLayout.card(Layout, at.scale, at.width, #rows, docked, at.wide, at.compact, Config)
		local height = card.height + if hasMessage then card.messageHeight else 0
		Style.place(root, { x = at.x, y = at.y, width = at.width, height = height })
		for index, view in rows do
			view.place(card.rows[index])
		end
		for index, divider in dividers do
			Style.place(divider, card.dividers[index])
		end
		-- The compact card has one line for both.
		local named = not (at.compact and hasMessage)
		if title and eggSlot then
			title.Visible, eggSlot.Visible = named, named
		end
		if header and title and eggSlot and price and card.header then
			Style.place(header, card.header)
			local size = Layout.px(Config.HeaderIcon, at.scale)
			local gap = Layout.px(Config.Gap, at.scale)
			Style.place(eggSlot, { x = 0, y = (card.header.height - size) / 2, width = size, height = size })
			Style.place(title, {
				x = size + gap,
				y = 0,
				width = card.header.width / 2 - size - gap,
				height = card.header.height,
			})
		end
		Style.scaleText(root, at.scale)
		if price and card.header then
			price.layout(card.header.width, card.header.height / 2, at.scale)
		end
		if message and card.message then
			local m = card.message
			local width = if at.compact and price
				then m.width - price.width() - Layout.px(Config.Gap, at.scale)
				else m.width
			message.layout(m.x, m.y, width, m.height, at.scale)
		end
		return card.height
	end

	relayout = function()
		-- The message of the compact card stands beside the price.
		if last and last.compact then
			layout()
		end
	end

	local nudgeScale = Instance.new("UIScale")
	nudgeScale.Parent = body

	return table.freeze({
		root = root,
		setRows = function(data: { EggStationView.OddsRow })
			for _, view in rows do
				view.root:Destroy()
			end
			for _, divider in dividers do
				divider:Destroy()
			end
			table.clear(rows)
			table.clear(dividers)
			for index, row in data do
				local view = rowView(row, zIndex + 2)
				view.root.Parent = odds
				table.insert(rows, view)
				if index > 1 then
					local divider = Style.frame("Divider", Theme.Colours.Edge, zIndex + 1)
					divider.Parent = odds
					table.insert(dividers, divider)
				end
			end
			layout()
		end,
		setHeader = function(text: string, priceText: string, canBuy: boolean)
			if title and price then
				title.Text = text
				price.set(priceText, canBuy)
			end
		end,
		setMessage = function(next: EggStationView.Message?)
			if message then
				if next then
					message.show(next.kind, next.text, nil, next.autoLocalize)
				else
					message.hide()
				end
				if hasMessage ~= (next ~= nil) then
					hasMessage = next ~= nil
					layout()
				end
			end
		end,
		nudge = function()
			nudgeScale.Scale = PetUi.EggStation.NudgeScale
			Components.Motion.tween(nudgeScale, PetUi.EggStation.NudgeSeconds, { Scale = 1 })
		end,
		layout = function(x: number, y: number, width: number, scale: number, wide: boolean, compact: boolean): number
			last = { x = x, y = y, width = width, scale = scale, wide = wide, compact = compact }
			return layout()
		end,
	})
end

return table.freeze(EggCard)
