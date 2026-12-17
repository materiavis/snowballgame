--!strict
-- What a screen shows instead of its content: loading, empty or failed. An icon and one
-- sentence, centred. Every screen has all three (UI standard).

local UiFolder = script.Parent.Parent
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Kind = "Loading" | "Empty" | "Error"
export type StatePanel = {
	root: Frame,
	-- `text` is needed for Empty and Error; Loading has a default. `icon` is for Empty.
	show: (kind: Kind, text: string?, icon: string?) -> (),
	hide: () -> (),
	layout: (x: number, y: number, width: number, height: number, scale: number) -> (),
}

local StatePanel = {}

function StatePanel.new(name: string, zIndex: number): StatePanel
	local root = Style.frame(name, nil, zIndex)
	root.Visible = false
	local slot = Style.frame("IconSlot", nil, zIndex + 1)
	slot.AnchorPoint = Vector2.new(0.5, 1)
	slot.Parent = root
	local icon = Icon.new("Waiting", zIndex + 1)
	icon.root.Parent = slot
	local label = Style.label("Message", "", Ui.TextSize.Body, zIndex + 1, { muted = true })
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = root

	local stopSpin: (() -> ())? = nil
	local function still()
		if stopSpin then
			stopSpin()
			stopSpin = nil
		end
	end

	return table.freeze({
		root = root,
		show = function(kind: Kind, text: string?, iconName: string?)
			still()
			if kind == "Loading" then
				icon.set("Waiting")
				stopSpin = Motion.spin(icon.root)
			else
				icon.set(if kind == "Error" then "Warning" else iconName or "Star")
			end
			label.Text = text or (if kind == "Error" then Tokens.Text.Failed else Tokens.Text.Loading)
			label.TextColor3 = if kind == "Error" then Theme.Colours.Warning else Theme.TextMuted
			root:SetAttribute("Kind", kind)
			root.Visible = true
		end,
		hide = function()
			still()
			root.Visible = false
		end,
		layout = function(x: number, y: number, width: number, height: number, scale: number)
			Style.place(root, { x = x, y = y, width = width, height = height })
			local size = Layout.px(Tokens.State.Icon, scale)
			local gap = Layout.px(Tokens.State.Gap, scale)
			-- Icon and text meet a little above the middle, so the pair looks centred.
			local meet = math.max(size, math.floor(height * Tokens.State.MeetFraction))
			slot.Position = UDim2.new(0.5, 0, 0, meet)
			slot.Size = UDim2.fromOffset(size, size)
			label.Position = UDim2.fromOffset(gap, meet + gap)
			label.Size = UDim2.new(1, -2 * gap, 0, math.max(0, height - meet - gap))
			Style.scaleText(root, scale)
		end,
	})
end

return table.freeze(StatePanel)
