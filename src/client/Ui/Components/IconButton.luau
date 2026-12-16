--!strict
-- A square button that shows only an icon (menu buttons, concept 10.2). Its name appears as a
-- tooltip on mouse hover and on gamepad selection, and a badge marks new content.

local UiFolder = script.Parent.Parent
local ButtonState = require(UiFolder:WaitForChild("ButtonState"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Badge = require(script.Parent:WaitForChild("Badge"))
local Button = require(script.Parent:WaitForChild("Button"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Style = require(script.Parent:WaitForChild("Style"))
local Tooltip = require(script.Parent:WaitForChild("Tooltip"))

local Tokens = Theme.Tokens

export type Spec = {
	name: string,
	icon: string, -- Config.Images name
	label: string, -- tooltip text
	zIndex: number,
	-- The key to show in the tooltip for the last used device, or nil for none.
	key: (() -> string?)?,
	onKeyChanged: ((changed: (hide: boolean?) -> ()) -> () -> ())?, -- as in Tooltip
}
export type IconButton = {
	root: TextButton,
	-- Disabled needs a reason: a tap shows it next to the button, on touch as well. `autoLocalize`
	-- false when the reason carries a value.
	setState: (state: ButtonState.State, reason: string?, autoLocalize: boolean?) -> (),
	setBadge: (value: (number | boolean)?) -> (),
	-- Never runs while the button is waiting or disabled.
	onActivated: (callback: () -> ()) -> (),
}

local IconButton = {}

function IconButton.new(spec: Spec): IconButton
	local z = spec.zIndex
	local root = Instance.new("TextButton")
	root.Name = spec.name
	root.Text = ""
	root.Font = Theme.FontDisplay
	root.ZIndex = z
	local face = Button.dress(root, UDim.new(0, Tokens.Radius.Normal))

	local slot = Style.frame("IconSlot", nil, z + 1)
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.Position = UDim2.fromScale(0.5, 0.48) -- optically centred above the lip
	slot.Size = UDim2.fromScale(Tokens.IconButton.IconFraction, Tokens.IconButton.IconFraction)
	slot.Parent = root
	local icon = Icon.new(spec.icon, z + 1)
	icon.root.Parent = slot

	local badge = Badge.new(root, z + 6)
	local explain = Tooltip.attach(root, {
		text = spec.label,
		key = spec.key,
		onKeyChanged = spec.onKeyChanged,
	})
	local state: ButtonState.State = "Normal"
	local reason: string? = nil
	local localizeReason = true
	root.Activated:Connect(function()
		if state == "Disabled" and reason then
			explain(reason, Tokens.Request.MessageSeconds, localizeReason)
		end
	end)

	return table.freeze({
		root = root,
		setState = function(nextState: ButtonState.State, nextReason: string?, autoLocalize: boolean?)
			assert(nextState ~= "Disabled" or nextReason, `IconButton {spec.name}: Disabled needs a reason`)
			state, reason = nextState, nextReason
			localizeReason = autoLocalize ~= false
			face.apply("Secondary", nextState)
			icon.setTransparency(if nextState == "Disabled" then Tokens.IconButton.DisabledIconTransparency else 0)
			root:SetAttribute("State", nextState)
		end,
		setBadge = badge.set,
		onActivated = function(callback: () -> ())
			root.Activated:Connect(function()
				if ButtonState.accepts(state) then
					callback()
				end
			end)
		end,
	})
end

return table.freeze(IconButton)
