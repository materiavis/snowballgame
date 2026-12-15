--!strict
-- The button of the component set (ADR 0020): face with a raised lip, hover and press, and the
-- states Normal, Selected, Waiting and Disabled with its reason. ButtonState decides the look.
--
--   local buy = Button.new({ name = "Buy", text = "Buy", zIndex = z, variant = "Primary" })
--   buy.onActivated(function() ... end)              -- never runs while waiting or disabled
--   buy.setState("Disabled", "Need 1.2K more")       -- a tap shows the reason for a moment
--   local request = buy.newRequest()                 -- Waiting, 5 s timeout, rejection message
--   request.start(function() remote:FireServer(id) end); request.confirm()

local UiFolder = script.Parent.Parent
local ButtonState = require(UiFolder:WaitForChild("ButtonState"))
local PendingRequest = require(UiFolder:WaitForChild("PendingRequest"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Press = require(script.Parent:WaitForChild("Press"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Spec = {
	name: string,
	text: string,
	zIndex: number,
	variant: ("Primary" | "Secondary" | "Confirm")?, -- Secondary
	icon: string?, -- Config.Images name, left of the text
	textSize: number?, -- Config.Ui.TextSize.Button
	autoLocalize: boolean?, -- false when the text carries a value
	-- Disabled: true shows the reason all the time instead of only after a tap.
	reasonAlways: boolean?,
}
export type Button = {
	root: TextButton,
	setText: (text: string) -> (),
	setVariant: (variant: "Primary" | "Secondary" | "Confirm") -> (),
	setState: (state: ButtonState.State, reason: string?) -> (),
	state: () -> ButtonState.State,
	-- Replaces the text for `seconds` (default Config.UiTheme.Request.MessageSeconds). Not
	-- auto-translated, because it usually carries a value.
	showMessage: (text: string, seconds: number?) -> (),
	onActivated: (callback: () -> ()) -> (),
	newRequest: () -> PendingRequest.PendingRequest,
}
export type Face = { apply: (variant: string, state: ButtonState.State) -> () }

local Button = {}

-- Corner, stroke, gradient, veil and gamepad ring on any GuiButton, plus hover and press. Shared
-- by every kind of button. `fixedColours` leaves the face and text colour to the caller.
function Button.dress(button: GuiButton, radius: UDim, fixedColours: boolean?): Face
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.Selectable = true
	Style.corner(button, radius)
	local stroke = Style.stroke(button, Theme.Colours.Outline, Tokens.Stroke.Normal)
	local gradient = Style.gradient(button, Style.Sequence.Lip)
	Style.selection(button, radius)
	local veil = Style.frame("Veil", Theme.Colours.Snow, button.ZIndex + 5)
	veil.Size = UDim2.fromScale(1, 1)
	local veilTransparency = 1
	veil.BackgroundTransparency = veilTransparency
	Style.corner(veil, radius)
	veil.Parent = button

	local variant, state = "Secondary", "Normal" :: ButtonState.State
	local hover, pressed = false, false

	local function render()
		local look = ButtonState.look(Tokens.Buttons, variant, state, hover, pressed)
		if not fixedColours then
			button.BackgroundColor3 = Theme.Colours[look.face]
			if button:IsA("TextButton") then
				button.TextColor3 = Theme.Colours[look.text]
			end
			stroke.Color = Theme.Colours[look.stroke]
			stroke.Thickness = if look.strong then Tokens.Stroke.Strong else Tokens.Stroke.Normal
		end
		gradient.Color = if look.lip
			then Style.Sequence.Lip
			elseif pressed and ButtonState.accepts(state) then Style.Sequence.Pressed
			else Style.Sequence.Panel
		local shade = look.shade and Tokens.Shade[look.shade]
		if shade then
			veil.BackgroundColor3 = Theme.Colours[shade.Colour]
		end
		local transparency = if shade then shade.Transparency else 1
		if transparency ~= veilTransparency then
			veilTransparency = transparency
			Motion.tween(veil, if pressed then Tokens.Motion.Press else Tokens.Motion.Hover, {
				BackgroundTransparency = transparency,
			})
		end
	end

	Press.watch(button, function(nextHover, nextPressed)
		hover, pressed = nextHover, nextPressed
		render()
	end)
	render()

	return {
		apply = function(nextVariant: string, nextState: ButtonState.State)
			variant, state = nextVariant, nextState
			render()
		end,
	}
end

function Button.new(spec: Spec): Button
	local z = spec.zIndex
	local root = Instance.new("TextButton")
	root.Name = spec.name
	root.Text = ""
	root.Font = Theme.FontDisplay
	root.AutoLocalize = false
	root.ZIndex = z
	local face = Button.dress(root, UDim.new(0, Tokens.Radius.Normal))

	local label = Style.label("Label", spec.text, spec.textSize or Ui.TextSize.Button, z + 1, {
		display = true,
		autoLocalize = spec.autoLocalize,
	})
	label.Parent = root

	local iconSlot = Style.frame("IconSlot", nil, z + 1)
	iconSlot.AnchorPoint = Vector2.new(0, 0.5)
	iconSlot.Position = UDim2.new(0, Tokens.Button.PaddingX, 0.5, 0)
	iconSlot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	iconSlot.Size = UDim2.fromScale(Tokens.Button.IconFraction, Tokens.Button.IconFraction)
	iconSlot.Parent = root
	local icon = Icon.new(spec.icon or "Waiting", z + 1)
	icon.root.Parent = iconSlot

	local variant: string = spec.variant or "Secondary"
	-- What the caller set. A request in flight shows as Waiting on top of it, so a refresh by the
	-- caller (e.g. the balance changed) does not make a waiting button look ready again.
	local state: ButtonState.State = "Normal"
	local pending = false
	local text = spec.text
	local reason: string? = nil
	local message: { text: string, isReason: boolean, localize: boolean }? = nil
	local messageToken = 0
	local stopSpin: (() -> ())? = nil

	local function effective(): ButtonState.State
		return if pending then "Waiting" else state
	end

	-- The label keeps clear of the icon; its width follows the button height like the icon does.
	local function placeLabel(withIcon: boolean)
		local pad = Tokens.Button.PaddingX
		local left = if withIcon
			then pad + root.AbsoluteSize.Y * Tokens.Button.IconFraction + Tokens.Button.IconGap
			else pad
		label.Position = UDim2.fromOffset(left, 0)
		label.Size = UDim2.new(1, -left - pad, 1, 0)
	end

	local function render()
		local current = effective()
		local waiting = current == "Waiting"
		local shown: string? = nil
		if message and not waiting then
			shown = message.text
		elseif current == "Disabled" and spec.reasonAlways then
			shown = reason
		end
		if shown then
			-- Amber needs a dark face to be readable on, whatever the variant.
			face.apply(variant, "Disabled")
			label.Text = shown
			label.TextColor3 = Theme.Colours.Warning
			label.AutoLocalize = message ~= nil and message.localize
		else
			face.apply(variant, current)
			label.Text = if waiting then Tokens.Text.Waiting else text
			label.TextColor3 = root.TextColor3
			label.AutoLocalize = waiting or spec.autoLocalize ~= false
		end
		local iconName = if waiting then "Waiting" elseif shown then "Warning" else spec.icon
		iconSlot.Visible = iconName ~= nil
		if iconName then
			icon.set(iconName)
		end
		placeLabel(iconName ~= nil)
		if waiting and stopSpin == nil then
			stopSpin = Motion.spin(icon.root)
		elseif not waiting and stopSpin then
			stopSpin()
			stopSpin = nil
		end
		root:SetAttribute("State", current) -- readable for playtests
	end

	local function show(nextText: string, seconds: number, isReason: boolean, localize: boolean)
		messageToken += 1
		local token = messageToken
		message = { text = nextText, isReason = isReason, localize = localize }
		render()
		task.delay(seconds, function()
			if token == messageToken and root.Parent then
				message = nil
				render()
			end
		end)
	end

	local function setState(nextState: ButtonState.State, nextReason: string?)
		state = nextState
		reason = nextReason
		-- A shown reason follows the state: new text, or gone once it no longer holds.
		if message and message.isReason then
			message = if nextState == "Disabled" and nextReason
				then { text = nextReason, isReason = true, localize = false }
				else nil
		end
		render()
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		placeLabel(iconSlot.Visible)
	end)
	root.Activated:Connect(function()
		if effective() == "Disabled" and reason and not spec.reasonAlways then
			show(reason, Tokens.Request.MessageSeconds, true, false)
		end
	end)
	render()

	local self = {
		root = root,
		setText = function(nextText: string)
			text = nextText
			render()
		end,
		setVariant = function(nextVariant: string)
			variant = nextVariant
			render()
		end,
		setState = setState,
		state = effective,
		showMessage = function(nextText: string, seconds: number?)
			show(nextText, seconds or Tokens.Request.MessageSeconds, false, false)
		end,
		onActivated = function(callback: () -> ())
			root.Activated:Connect(function()
				if ButtonState.accepts(effective()) then
					callback()
				end
			end)
		end,
		newRequest = function(): PendingRequest.PendingRequest
			local request = PendingRequest.new({
				timeoutSeconds = Tokens.Request.TimeoutSeconds,
				messageSeconds = Tokens.Request.MessageSeconds,
				timedOutText = Tokens.Text.TimedOut,
				failedText = Tokens.Text.Failed,
				delay = function(seconds: number, callback: () -> ())
					task.delay(seconds, callback)
				end,
				onChange = function(phase, requestMessage)
					pending = phase == "Waiting"
					if pending then
						message = nil -- a retry ends the message of the attempt before
					end
					if phase == "Message" and requestMessage then
						show(requestMessage, Tokens.Request.MessageSeconds, false, true)
					else
						render()
					end
				end,
			})
			root.Destroying:Connect(request.destroy)
			return request
		end,
	}
	return table.freeze(self) :: any
end

return table.freeze(Button)
