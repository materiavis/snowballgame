--!strict
-- The bar under the grid: the chosen pet with its stars and bonus, and the one Equip button. Its
-- second line also carries the hint for full slots and the answer to a request, and while the
-- inventory loads it says so.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiFolder = script.Parent.Parent.Parent:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PetUi = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("PetUi")) :: any
local PetPicture = require(script.Parent:WaitForChild("PetPicture"))
local PetsView = require(script.Parent:WaitForChild("PetsView"))

local Style = Components.Style
local Ui = Theme.Config
local View = PetUi.PetsWindow

export type Message = { text: string, autoLocalize: boolean? }
export type PetDetail = {
	root: Frame,
	equip: GuiObject,
	-- Components.Request on the button and this bar's message.
	request: any,
	show: (cell: PetsView.Cell, message: Message?) -> (),
	showLoading: () -> (),
	hide: () -> (),
	layout: (rect: PetsView.Rect, scale: number, wide: boolean) -> (),
}

local PetDetail = {}

-- onMessage gets the request's text, or nil when there is none any more.
function PetDetail.new(zIndex: number, onPress: () -> (), onMessage: (message: Message?) -> ()): PetDetail
	local z = zIndex
	local root = Style.frame("Detail", nil, z)
	root.Visible = false

	local picture = PetPicture.new(z + 1)
	picture.root.Parent = root
	local name = Style.label("PetName", "", Ui.TextSize.Body, z + 1, { display = true })
	name.Parent = root

	-- Stars, rarity name and bonus are separate labels: only the name is a word to translate, and
	-- none of them shrinks the others.
	local line = Style.frame("Rarity", nil, z + 1)
	line.Parent = root
	local stars = Style.label("Stars", "", Ui.TextSize.Hint, z + 2, { bold = true, autoLocalize = false })
	stars.Parent = line
	local crown = Components.Icon.new("Crown", z + 2)
	crown.root.Name = "Crown"
	crown.root.Parent = line
	local rarityName = Style.label("RarityName", "", Ui.TextSize.Hint, z + 2, { bold = true })
	rarityName.Parent = line
	local bonus = Style.label("Bonus", "", Ui.TextSize.Hint, z + 2, { display = true, autoLocalize = false })
	bonus.Parent = line

	local hint = Style.label("SlotsFullHint", View.Text.SlotsFullHint, Ui.TextSize.Hint, z + 1)
	hint.Parent = root
	for _, label in { name, stars, rarityName, bonus, hint } do
		label.TextXAlignment = Enum.TextXAlignment.Left
	end

	local message = Components.MessageLine.new("Message", z + 1)
	message.root.Parent = root

	local equip =
		Components.Button.new({ name = "Equip", text = Ui.Text.PetsEquip, zIndex = z + 1, variant = "Primary" })
	equip.root.Parent = root
	equip.onActivated(onPress)

	-- Request writes on this line. The panel decides whether the text belongs to the chosen pet, so
	-- it goes there first.
	local request = Components.Request.new({
		button = equip,
		line = table.freeze({
			root = message.root,
			layout = message.layout,
			show = function(_kind: any, text: string, _seconds: number?, autoLocalize: boolean?)
				onMessage({ text = text, autoLocalize = autoLocalize })
			end,
			hide = function()
				onMessage(nil)
			end,
		}),
	})

	local scale = 1
	local isWide = false
	local box: PetsView.Rect = { x = 0, y = 0, width = 0, height = 0 }
	local detail: PetsView.Detail? = nil

	-- The three parts follow each other. Every box has its size from the layout alone; only the
	-- position depends on the width of the text before it.
	local function placeLine()
		local current = detail
		if current == nil then
			return
		end
		local height, width = current.line.height, current.line.width
		local gap = Layout.px(View.Detail.StarGap, scale)
		local x = 0
		if crown.root.Visible then
			Style.place(crown.root, { x = 0, y = 0, width = height, height = height })
			x = height + gap
		else
			Style.place(stars, { x = 0, y = 0, width = width, height = height })
			x = math.ceil(stars.TextBounds.X) + gap
		end
		if rarityName.Visible then
			Style.place(rarityName, { x = x, y = 0, width = math.floor(width / 2), height = height })
			x += math.ceil(rarityName.TextBounds.X) + gap
		end
		Style.place(bonus, { x = x, y = 0, width = math.max(0, width - x), height = height })
	end
	stars:GetPropertyChangedSignal("TextBounds"):Connect(placeLine)
	rarityName:GetPropertyChangedSignal("TextBounds"):Connect(placeLine)

	local function showParts(parts: { [GuiObject]: boolean })
		for _, part in { picture.root, name, line, hint, equip.root } :: { GuiObject } do
			part.Visible = parts[part] == true
		end
	end

	return table.freeze({
		root = root,
		equip = equip.root,
		request = request,
		show = function(cell: PetsView.Cell, text: Message?)
			root.Visible = true
			root:SetAttribute("Uid", cell.uid)
			local full = cell.state == "SlotsFull"
			local coversName = detail ~= nil and detail.messageCoversName
			showParts({
				[picture.root] = isWide,
				[name] = text == nil or not coversName,
				[line] = text == nil and not full,
				[hint] = text == nil and full,
				[equip.root] = true,
			})
			name.Text = cell.name
			stars.Text = cell.stars
			stars.Visible = cell.stars ~= ""
			crown.root.Visible = cell.stars == ""
			local colour = Color3.fromRGB(cell.rgb[1], cell.rgb[2], cell.rgb[3])
			stars.TextColor3 = colour
			rarityName.Text = cell.rarityName
			rarityName.TextColor3 = colour
			rarityName.Visible = isWide
			bonus.Text = cell.bonusText
			placeLine()

			if detail then
				local r = detail.message
				message.layout(r.x, r.y, r.width, r.height, scale)
			end
			if text then
				message.show("Warning", text.text, nil, text.autoLocalize)
			else
				message.hide()
			end

			equip.setText(
				if full then Ui.Text.PetsSlotsFull elseif cell.equipped then Ui.Text.PetsUnequip else Ui.Text.PetsEquip
			)
			equip.setVariant(if cell.equipped then "Secondary" else "Primary")
			-- The reason stands beside the button, so the button itself needs none.
			equip.setState(if full then "Disabled" else "Normal")
		end,
		showLoading = function()
			root.Visible = true
			root:SetAttribute("Uid", nil)
			showParts({})
			local width = math.min(box.width, Layout.px(View.Detail.LoadingWidth, scale))
			message.layout(math.floor((box.width - width) / 2), 0, width, box.height, scale)
			message.show("Waiting", View.Text.Loading)
		end,
		hide = function()
			root.Visible = false
			message.hide()
		end,
		layout = function(rect: PetsView.Rect, nextScale: number, wide: boolean)
			box, scale, isWide = rect, nextScale, wide
			Style.place(root, rect)
			local current = PetsView.detail(rect.width, rect.height, scale, wide, View)
			detail = current
			if current.picture then
				Style.place(picture.root, current.picture)
			end
			Style.place(name, current.name)
			Style.place(line, current.line)
			Style.place(hint, current.line)
			Style.place(equip.root, current.button)
			Style.scaleText(root, scale)
			placeLine()
		end,
	})
end

return table.freeze(PetDetail)
