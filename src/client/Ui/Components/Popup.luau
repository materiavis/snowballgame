--!strict
-- The one look of every short message over the game (concept 10.2, ADR 0020 "Pop-ups"): a dark
-- panel with an icon, or a banner for a Legendary or Secret moment. Its size follows its text. It
-- only draws: PopupController decides what shows and for how long, and the sale amount of
-- SaleController is one of these in its own ScreenGui. It takes no input.
--
-- `root` has the size of the pop-up and is placed by the caller. The parts slide and fade inside
-- it, so moving the pop-up never disturbs its animation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local PopupLook = require(UiFolder:WaitForChild("PopupLook"))
local PopupShape = require(UiFolder:WaitForChild("PopupShape"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PopupUi = require(Shared:WaitForChild("Config"):WaitForChild("PopupUi")) :: any
local Rarity = require(Shared:WaitForChild("Rarity")) :: any
local Icon = require(script.Parent:WaitForChild("Icon"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Shape = PopupUi.Shape
local Times = PopupUi.Motion

export type Entry = PopupLook.Entry
export type Popup = {
	root: Frame,
	-- Shows an entry with the entrance, or at once with `instant`. Replaces what shows now.
	show: (entry: Entry, instant: boolean?) -> (),
	-- Leaves in `seconds` (default Motion.Out); `finished` runs when it is gone, not when another
	-- show() comes first.
	hide: (seconds: number?, finished: (() -> ())?) -> (),
	-- The space it may use, and the layout scale.
	limit: (width: number, height: number, scale: number) -> (),
	-- Stops following the text, for a pop-up that shrinks with a UIScale.
	freeze: () -> (),
}

local Popup = {}

local function sequence(stops: { { number } }): ColorSequence
	if #stops == 1 then
		return ColorSequence.new(Color3.fromRGB(stops[1][1], stops[1][2], stops[1][3]))
	end
	local keypoints = {}
	for index, rgb in stops do
		table.insert(
			keypoints,
			ColorSequenceKeypoint.new((index - 1) / (#stops - 1), Color3.fromRGB(rgb[1], rgb[2], rgb[3]))
		)
	end
	return ColorSequence.new(keypoints)
end

-- `resized` runs after the pop-up got another size, so the caller can place it.
function Popup.new(name: string, zIndex: number, resized: ((width: number, height: number) -> ())?): Popup
	local root = Style.frame(name, nil, zIndex)
	root.Visible = false
	local body = Style.frame("Body", nil, zIndex)
	body.Size = UDim2.fromScale(1, 1)
	body.Parent = root

	local shadow = Style.frame("Shadow", Theme.Colours.Outline, zIndex)
	shadow.Size = UDim2.fromScale(1, 1)
	local shadowCorner = Style.corner(shadow, UDim.new(0, Shape.Corner))
	shadow.Parent = body
	local panel = Style.frame("Panel", Theme.Surface, zIndex + 1)
	panel.Size = UDim2.fromScale(1, 1)
	local panelCorner = Style.corner(panel, UDim.new(0, Shape.Corner))
	local stroke = Style.stroke(panel, Theme.Colours.Snow, Theme.Tokens.Stroke.Strong)
	local gradient = Style.gradient(panel, Style.Sequence.Panel)
	panel.Parent = body

	local slot = Style.frame("IconSlot", nil, zIndex + 2)
	slot.Parent = body
	local icon = Icon.new("Info", zIndex + 2)
	icon.root.Parent = slot
	-- In front of the second line, for an entry with two currencies.
	local secondSlot = Style.frame("SecondIconSlot", nil, zIndex + 2)
	secondSlot.Visible = false
	secondSlot.Parent = body
	local secondIcon = Icon.new("Info", zIndex + 2)
	secondIcon.root.Parent = secondSlot

	local function label(labelName: string, size: number, options: Style.LabelOptions): TextLabel
		local created = Style.label(labelName, "", size, zIndex + 2, options)
		created.Parent = body
		return created
	end
	local text = label("Text", Ui.TextSize.Popup, { display = true })
	-- The same text on one line at full size, never seen: its TextBounds are what the text takes in
	-- the player's language, so the pop-up can choose its lines.
	local ruler = Style.ruler("Ruler")
	ruler.Parent = body
	local symbol = label("Symbol", Shape.DetailSize, { bold = true, autoLocalize = false })
	local rarityName = label("Rarity", Shape.HeadSize, { display = true })
	rarityName.TextXAlignment = Enum.TextXAlignment.Left

	local current: Entry? = nil
	local limitWidth, limitHeight, scale = 0, 0, 1
	local frozen = false
	local token = 0
	local panelRest = Ui.PanelTransparency
	local stopSpin: (() -> ())? = nil
	local running: { Tween } = {}

	local function place(gui: GuiObject, r: PopupShape.Rect)
		Style.place(gui, r)
	end

	-- The text's own room in the pop-up: one line high where that reads well, else no wider than its
	-- lines need, so it breaks evenly. It depends on the ruler, never on how the text is drawn.
	local function lines(entry: Entry, box: PopupShape.Rect): PopupShape.Rect
		local natural = ruler.TextBounds.X
		if natural <= 0 or string.find(entry.text or "", "\n", 1, true) then
			return box
		end
		local fit = Layout.textLines(box, PopupShape.words(entry.text or ""), natural, ruler.TextSize, Ui.Popup)
		if fit.lines > 1 then
			return { x = box.x, y = box.y, width = math.ceil(fit.width), height = box.height }
		end
		local height = math.min(box.height, math.ceil(fit.size * Ui.Popup.TextLine) + 1)
		return { x = box.x, y = box.y + (box.height - height) / 2, width = box.width, height = height }
	end

	local function arrange()
		local entry = current
		if entry == nil or frozen or limitWidth <= 0 then
			return
		end
		local limit = { width = limitWidth, height = limitHeight }
		local bounds = text.TextBounds
		local size: PopupShape.Size
		if entry.rarity then
			local iconWidth = math.floor(Shape.HeadIcon * scale + 0.5)
			local symbolWidth = if slot.Visible then iconWidth else math.ceil(symbol.TextBounds.X)
			local symbolBox = if slot.Visible then iconWidth else PopupShape.symbolBox(limit, Shape, scale)
			local result = PopupShape.rarity(
				limit,
				{ width = symbolWidth, height = 0 },
				symbolBox,
				{ width = rarityName.TextBounds.X, height = 0 },
				if entry.text then { width = bounds.X, height = bounds.Y } else nil,
				PopupUi.LineHeight,
				Shape,
				scale
			)
			size = result.panel
			place(slot, result.symbol)
			place(symbol, result.symbol)
			place(rarityName, result.name)
			place(text, result.detail)
		else
			local result =
				PopupShape.line(limit, { width = bounds.X, height = bounds.Y }, Shape, scale, secondSlot.Visible)
			size = result.panel
			place(slot, result.icon)
			if result.second then
				place(secondSlot, result.second)
			end
			place(text, lines(entry, result.text))
		end
		if root.Size ~= UDim2.fromOffset(size.width, size.height) then
			root.Size = UDim2.fromOffset(size.width, size.height)
		end
		if resized then
			resized(size.width, size.height)
		end
	end
	for _, item in { text, symbol, rarityName, ruler } do
		item:GetPropertyChangedSignal("TextBounds"):Connect(arrange)
	end

	local function stopTweens()
		for _, tween in running do
			tween:Cancel()
		end
		table.clear(running)
	end

	local function settleIcon()
		if stopSpin then
			stopSpin()
			stopSpin = nil
		end
	end

	-- Everything that has to fade, with its transparency at rest.
	local function fadeParts(): { { item: Instance, property: string, rest: number } }
		return {
			{ item = shadow, property = "BackgroundTransparency", rest = PopupUi.ShadowTransparency },
			{ item = panel, property = "BackgroundTransparency", rest = panelRest },
			{ item = stroke, property = "Transparency", rest = 0 },
			{ item = text, property = "TextTransparency", rest = 0 },
			{ item = symbol, property = "TextTransparency", rest = 0 },
			{ item = rarityName, property = "TextTransparency", rest = 0 },
			{ item = icon.root:FindFirstChild("Image") :: Instance, property = "ImageTransparency", rest = 0 },
			{ item = icon.root:FindFirstChild("Glyph") :: Instance, property = "TextTransparency", rest = 0 },
			{ item = secondIcon.root:FindFirstChild("Image") :: Instance, property = "ImageTransparency", rest = 0 },
			{ item = secondIcon.root:FindFirstChild("Glyph") :: Instance, property = "TextTransparency", rest = 0 },
		}
	end

	local function slideOffset(): UDim2
		return UDim2.fromOffset(0, -math.floor(Times.Slide * scale + 0.5))
	end

	local function apply(entry: Entry)
		local look = PopupUi.Kinds[entry.kind]
		assert(look or entry.rarity, `Popup: unknown kind {tostring(entry.kind)}`)
		local textColour: Color3
		local iconName: string? = nil
		gradient.Rotation = 90
		gradient.Color = Style.Sequence.Panel
		panel.BackgroundColor3 = Theme.Surface
		panelRest = Ui.PanelTransparency
		if entry.rarity then
			local info = Rarity.get(entry.rarity)
			local colour = Rarity.color3(entry.rarity)
			local banner = PopupUi.Banners[entry.rarity]
			if banner then
				panel.BackgroundColor3 = Theme.Colours.Snow -- the gradient multiplies it
				panelRest = 0
				gradient.Rotation = banner.Rotation
				gradient.Color = sequence(banner.Fill)
			end
			local nameColour = if banner and not banner.RarityText then Theme.Text else colour
			stroke.Color = nameColour
			rarityName.Text = info.name
			rarityName.TextColor3 = nameColour
			iconName = PopupUi.SymbolIcons[entry.rarity]
			symbol.Text = if iconName then "" else info.symbol
			symbol.TextColor3 = nameColour
			symbol.TextXAlignment = Enum.TextXAlignment.Left
			textColour = Theme.Text
		else
			stroke.Color = Theme.Colours[look.Stroke]
			iconName = entry.icon or look.Icon
			textColour = Theme.Colours[look.Text]
		end
		slot.Visible = iconName ~= nil
		symbol.Visible = entry.rarity ~= nil and iconName == nil
		rarityName.Visible = entry.rarity ~= nil
		if iconName then
			icon.set(iconName)
		end
		if entry.kind == "Waiting" and not entry.rarity then
			stopSpin = Motion.spin(icon.root)
		end
		text.Visible = entry.text ~= nil
		text:SetAttribute(
			"BaseTextSize",
			if entry.rarity then Shape.DetailSize else entry.textSize or Ui.TextSize.Popup
		)
		text.TextXAlignment = if entry.rarity then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		text.TextYAlignment = if entry.rarity then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
		text.TextColor3 = textColour
		text.AutoLocalize = entry.autoLocalize ~= false
		local second = entry.secondColour
		text.RichText = second ~= nil
		-- A currency's colour and icon have the same name (Config.Ui.Colours, Config.Images).
		secondSlot.Visible = false
		if second and string.find(entry.text or "", "\n", 1, true) then
			secondSlot.Visible = true
			secondIcon.set(second)
		end
		text.Text = if second then PopupLook.rich(entry.text or "", Ui.Colours[second]) else entry.text or ""
		ruler.AutoLocalize = text.AutoLocalize
		ruler.Text = entry.text or ""
		Style.scaleText(root, scale)
		ruler.TextSize = Layout.px(text:GetAttribute("BaseTextSize") :: number, scale)
		root:SetAttribute("Kind", if entry.rarity then entry.rarity else entry.kind) -- for playtests
	end

	local function show(entry: Entry, instant: boolean?)
		token += 1
		stopTweens()
		settleIcon()
		current = entry
		apply(entry)
		arrange()
		root.Visible = true
		body.Position = if instant then UDim2.new() else slideOffset()
		for _, part in fadeParts() do
			(part.item :: any)[part.property] = if instant then part.rest else 1
			if not instant then
				table.insert(running, Motion.tween(part.item, Times.In, { [part.property] = part.rest }))
			end
		end
		if not instant then
			table.insert(running, Motion.tween(body, Times.In, { Position = UDim2.new() }))
		end
	end

	local function hide(seconds: number?, finished: (() -> ())?)
		token += 1
		stopTweens()
		if not root.Visible then
			if finished then
				finished()
			end
			return
		end
		local mine = token
		local duration = seconds or Times.Out
		for _, part in fadeParts() do
			table.insert(running, Motion.tween(part.item, duration, { [part.property] = 1 }))
		end
		-- A frozen pop-up fades where it is: its caller moved it there.
		local slide = Motion.tween(body, duration, { Position = if frozen then body.Position else slideOffset() })
		table.insert(running, slide)
		slide.Completed:Connect(function()
			-- A newer show() or hide() cancelled this one.
			if mine ~= token then
				return
			end
			token += 1
			table.clear(running)
			settleIcon()
			current = nil
			root.Visible = false
			if finished then
				finished()
			end
		end)
	end

	root.Destroying:Connect(function()
		token += 1
		stopTweens()
		settleIcon()
	end)

	return table.freeze({
		root = root,
		show = show,
		hide = hide,
		limit = function(width: number, height: number, nextScale: number)
			limitWidth, limitHeight, scale = width, height, nextScale
			local corner = UDim.new(0, math.floor(Shape.Corner * scale + 0.5))
			panelCorner.CornerRadius = corner
			shadowCorner.CornerRadius = corner
			-- From the panel's top edge, so its own edge never shows through the panel.
			local below = math.floor(Shape.Shadow * scale + 0.5) + Theme.Tokens.Stroke.Strong
			shadow.Size = UDim2.new(1, 0, 1, below)
			Style.scaleText(root, scale)
			ruler.TextSize = Layout.px((text:GetAttribute("BaseTextSize") :: number?) or Ui.TextSize.Popup, scale)
			arrange()
		end,
		freeze = function()
			frozen = true
		end,
	})
end

return table.freeze(Popup)
