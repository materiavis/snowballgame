--!strict
-- One pet in the grid: a tap chooses it. Rarity shows as colour and as stars or the crown (8.5),
-- "equipped" as a check badge besides the green frame. PetGrid reuses cells for other pets while
-- scrolling, so everything a pet shows is written in set().

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local ComponentsFolder = UiFolder:WaitForChild("Components")
local Components = require(ComponentsFolder)
local Press = require(ComponentsFolder:WaitForChild("Press"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local PetUi = require(Config:WaitForChild("PetUi")) :: any
local RarityConfig = require(Config:WaitForChild("Rarity")) :: any
local PetPicture = require(script.Parent:WaitForChild("PetPicture"))
local PetsView = require(script.Parent:WaitForChild("PetsView"))

local Style, Icon, Motion = Components.Style, Components.Icon, Components.Motion
local Ui, Tokens = Theme.Config, Theme.Tokens
local View = PetUi.PetsWindow

export type PetCell = {
	root: TextButton,
	set: (cell: PetsView.Cell) -> (),
	-- An empty shape while the inventory loads. Takes no input.
	setBlank: () -> (),
	setWaiting: (waiting: boolean) -> (),
	place: (rect: PetsView.Rect, scale: number, wide: boolean) -> (),
}

local PetCell = {}

local function rgb(value: { number }): Color3
	return Color3.fromRGB(value[1], value[2], value[3])
end

-- Darkens towards the stars and ends in the dark strip they stand on.
local function tones(rarity: string, stripShare: number): ColorSequence
	local top, bottom, strip = PetsView.cellTones(RarityConfig.Tiers[rarity].FillColor, Ui.Colours.Outline, View)
	local edge = math.clamp(1 - stripShare, 0.02, 0.98)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(top)),
		ColorSequenceKeypoint.new(edge - 0.01, rgb(bottom)),
		ColorSequenceKeypoint.new(edge, rgb(strip)),
		ColorSequenceKeypoint.new(1, rgb(strip)),
	})
end

function PetCell.new(zIndex: number, onChosen: (uid: string) -> ()): PetCell
	local z = zIndex
	local radius = UDim.new(0, Tokens.Radius.Normal)
	local root = Instance.new("TextButton")
	root.Text = ""
	root.Font = Theme.FontBold
	root.TextColor3 = Theme.Text
	root.AutoButtonColor = false
	root.BorderSizePixel = 0
	root.ZIndex = z
	Style.corner(root, radius)
	local stroke = Style.stroke(root, Theme.Colours.Edge, Tokens.Stroke.Normal)
	local gradient = Style.gradient(root, Style.Sequence.Plain)
	Style.selection(root, radius)
	-- The chosen pet has the same light blue frame, so the focus gets a white line inside it.
	local focusLine = Style.frame("Line", nil, z + 6)
	local lineInset = Tokens.Stroke.Focus + View.Cell.FocusLine
	focusLine.Position = UDim2.fromOffset(lineInset, lineInset)
	focusLine.Size = UDim2.new(1, -2 * lineInset, 1, -2 * lineInset)
	Style.corner(focusLine, UDim.new(0, Tokens.Radius.Normal - View.Cell.FocusLine))
	Style.stroke(focusLine, Theme.Colours.Snow, View.Cell.FocusLine)
	focusLine.Parent = root.SelectionImageObject

	local picture = PetPicture.new(z + 1)
	picture.root.Parent = root

	local bonus = Style.label("Bonus", "", Ui.TextSize.Caption, z + 2, { display = true, autoLocalize = false })
	bonus.TextXAlignment = Enum.TextXAlignment.Left
	bonus.Parent = root
	local name = Style.label("PetName", "", Ui.TextSize.Caption, z + 2, { bold = true })
	name.Parent = root
	local stars = Style.label("Stars", "", Ui.TextSize.Caption, z + 2, { bold = true, autoLocalize = false })
	stars.Parent = root

	local veil = Style.frame("Veil", Theme.Colours.Snow, z + 5)
	veil.Size = UDim2.fromScale(1, 1)
	veil.BackgroundTransparency = 1
	Style.corner(veil, radius)
	veil.Parent = root

	-- Few cells need these two, so they are made on first use.
	local badge: Frame? = nil
	local crown: Frame? = nil

	local current: PetsView.Cell? = nil
	local isWide, scaleNow = false, 1
	local scaledTo = 0
	local veilTween: Tween? = nil

	local function placeParts()
		local c = View.Cell
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local pad, strip = Layout.px(c.Padding, scaleNow), Layout.px(c.StripHeight, scaleNow)
		local nameHeight = if isWide then Layout.px(c.NameHeight, scaleNow) else 0
		local badgeRect, bonusRect = PetsView.top(width, scaleNow, Tokens.Stroke.Normal, View)
		Style.place(bonus, bonusRect)
		Style.place(stars, { x = 0, y = height - strip, width = width, height = strip })
		Style.place(name, { x = pad, y = height - strip - nameHeight, width = width - 2 * pad, height = nameHeight })
		name.Visible = isWide and current ~= nil

		Style.place(picture.root, PetsView.picture(width, height, scaleNow, isWide, View))

		if badge then
			Style.place(badge, badgeRect)
		end
		if crown then
			local side = Layout.px(c.Crown, scaleNow)
			Style.place(crown, {
				x = math.floor((width - side) / 2),
				y = height - strip + math.floor((strip - side) / 2),
				width = side,
				height = side,
			})
		end
		if current then
			gradient.Color = tones(current.rarity, if height > 0 then strip / height else 0)
		end
		if scaledTo ~= scaleNow then
			scaledTo = scaleNow
			Style.scaleText(root, scaleNow)
		end
		local starText = stars:FindFirstChildOfClass("UITextSizeConstraint")
		if starText then
			starText.MaxTextSize = PetsView.starSize(width, scaleNow, Ui.TextSize.Caption, View)
		end
	end

	local function newBadge(): Frame
		local frame = Style.frame("EquippedMark", Theme.Colours.Snow, z + 3)
		Style.corner(frame, Style.Round)
		Style.stroke(frame, Theme.Colours.Outline, Tokens.Stroke.Normal)
		local check = Icon.new("Check", z + 4)
		check.root.AnchorPoint = Vector2.new(0.5, 0.5)
		check.root.Position = UDim2.fromScale(0.5, 0.5)
		check.root.Size = UDim2.fromScale(View.Cell.BadgeIcon, View.Cell.BadgeIcon)
		check.root.Parent = frame
		frame.Parent = root
		return frame
	end

	local function set(cell: PetsView.Cell)
		local isNew = current == nil or current.uid ~= cell.uid
		current = cell
		root.Name = cell.uid
		root:SetAttribute("State", cell.state)
		root:SetAttribute("Kind", cell.kind)
		if isNew then
			-- No hover left over from the pet before, nor a fade still running.
			if veilTween then
				veilTween:Cancel()
				veilTween = nil
			end
			veil.BackgroundTransparency = 1
			root.Interactable = true
			root.Selectable = true
			root.BackgroundColor3 = Theme.Colours.Snow -- the gradient brings the colour
			picture.root.Visible = true
			bonus.Text = cell.bonusText
			name.Text = cell.name
			stars.Text = cell.stars
			stars.TextColor3 = rgb(cell.rgb)
			if cell.stars == "" and crown == nil then
				local icon = Icon.new("Crown", z + 2)
				icon.root.Name = "Crown"
				icon.root.Parent = root
				crown = icon.root
			end
			if crown then
				crown.Visible = cell.stars == ""
			end
		end
		if cell.equipped and badge == nil then
			badge = newBadge()
		end
		if badge then
			badge.Visible = cell.equipped
		end
		stroke.Color = if cell.equipped then Theme.Colours.Success else Theme.RarityFill[cell.rarity]
		stroke.Thickness = if cell.equipped then Tokens.Stroke.Strong else Tokens.Stroke.Normal
	end

	local function setBlank()
		current = nil
		root.Name = "Blank"
		root:SetAttribute("State", nil)
		root:SetAttribute("Kind", nil)
		root.Interactable = false
		root.Selectable = false
		root.BackgroundColor3 = Theme.SurfaceRaised
		gradient.Color = Style.Sequence.Panel
		stroke.Color = Theme.Colours.Edge
		stroke.Thickness = Tokens.Stroke.Normal
		bonus.Text, name.Text, stars.Text = "", "", ""
		picture.root.Visible = false
		if badge then
			badge.Visible = false
		end
		if crown then
			crown.Visible = false
		end
	end

	Press.watch(root, function(hover: boolean, pressed: boolean)
		local shade = if pressed then Tokens.Shade.Press elseif hover then Tokens.Shade.Hover else nil
		if shade then
			veil.BackgroundColor3 = Theme.Colours[shade.Colour]
		end
		veilTween = Motion.tween(veil, if pressed then Tokens.Motion.Press else Tokens.Motion.Hover, {
			BackgroundTransparency = if shade then shade.Transparency else 1,
		})
	end)
	root.Activated:Connect(function()
		if current then
			onChosen(current.uid)
		end
	end)

	return table.freeze({
		root = root,
		set = set,
		setBlank = setBlank,
		setWaiting = function(waiting: boolean)
			picture.setTransparency(if waiting then View.Cell.WaitingTransparency else 0)
		end,
		place = function(rect: PetsView.Rect, scale: number, wide: boolean)
			isWide, scaleNow = wide, scale
			Style.place(root, rect)
			placeParts()
		end,
	})
end

return table.freeze(PetCell)
