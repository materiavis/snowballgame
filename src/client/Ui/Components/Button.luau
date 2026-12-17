--!strict
-- The button of the component set (ADR 0020): face with a raised lip, hover and press, and the
-- states Normal, Selected, Waiting and Disabled with its reason. ButtonState decides the look.
--
--   local buy = Button.new({ name = "Buy", text = "Buy", zIndex = z, variant = "Primary" })
--   buy.onActivated(function() ... end)              -- never runs while waiting or disabled
--   buy.setState("Disabled", "Need 1.2K more", false) -- a tap shows the reason for a moment
--   buy.setPrice("1.2K")                              -- on its own line under the word
--
-- Texts translate unless the caller passes autoLocalize false, which it does for every text that
-- carries a value. The price is its own label and never translates.
-- For a request to the server use Request.new({ button = buy }).

local UiFolder = script.Parent.Parent
local ButtonState = require(UiFolder:WaitForChild("ButtonState"))
local Placement = require(UiFolder:WaitForChild("Placement"))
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
	-- Currency icon (Config.Images name) and NumberFormat.price() text, instead of `icon`.
	price: { icon: string, text: string? }?,
	textSize: number?, -- Config.Ui.TextSize.Button
	autoLocalize: boolean?, -- false when the text carries a value
	-- Disabled: true shows the reason all the time instead of only after a tap.
	reasonAlways: boolean?,
}
export type Button = {
	root: TextButton,
	setText: (text: string) -> (),
	setVariant: (variant: "Primary" | "Secondary" | "Confirm") -> (),
	-- `autoLocalize` is about the reason.
	setState: (state: ButtonState.State, reason: string?, autoLocalize: boolean?) -> (),
	-- nil takes the price off. Waiting, Selected and messages cover it. Needs spec.price.
	setPrice: (text: string?) -> (),
	state: () -> ButtonState.State,
	-- Shown as Waiting on top of the state, until false. Request does this.
	setPending: (pending: boolean) -> (),
	-- Replaces the text for `seconds` (default Config.UiTheme.Request.MessageSeconds).
	showMessage: (text: string, seconds: number?, autoLocalize: boolean?) -> (),
	onActivated: (callback: () -> ()) -> (),
}
export type DressOptions = {
	fixedColours: boolean?, -- leaves the face and text colour to the caller
	snow: boolean?, -- the face is snow: its lip is ice blue, not grey
}
export type Face = { apply: (variant: string, state: ButtonState.State) -> () }

local Button = {}

-- Corner, stroke, gradient, veil and gamepad ring on any GuiButton, plus hover and press. Shared
-- by every kind of button.
function Button.dress(button: GuiButton, radius: UDim, options: DressOptions?): Face
	local fixedColours = options ~= nil and options.fixedColours == true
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
			stroke.Thickness = if look.strong then Tokens.Stroke.Strong else Tokens.Stroke.Normal
		end
		local snow = (options ~= nil and options.snow == true) or (not fixedColours and look.face == "Snow")
		gradient.Color = if look.lip
			then if snow then Style.Sequence.SnowLip else Style.Sequence.Lip
			elseif pressed and ButtonState.accepts(state) then if snow
				then Style.Sequence.SnowPressed
				else Style.Sequence.Pressed
			else Style.Sequence.Panel
		local shade = look.shade and Tokens.Shade[look.shade]
		-- The veil has to stay faint for the text's contrast, so the stroke carries the hover.
		local strokeKey = if shade and shade.Stroke and not look.strong then shade.Stroke else look.stroke
		stroke.Color = Theme.Colours[if fixedColours and strokeKey == look.stroke then "Outline" else strokeKey]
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
	root.ZIndex = z
	local face = Button.dress(root, UDim.new(0, Tokens.Radius.Normal))

	local label = Style.label("Label", spec.text, spec.textSize or Ui.TextSize.Button, z + 1, {
		display = true,
		autoLocalize = spec.autoLocalize,
	})
	label.Parent = root

	local priceLabel = Style.label("Price", "", Ui.TextSize.KeyValue, z + 1, { display = true, autoLocalize = false })
	priceLabel.Visible = false
	priceLabel.Parent = root

	local iconSlot = Style.frame("IconSlot", nil, z + 1)
	iconSlot.Parent = root
	local icon = Icon.new("Waiting", z + 1)
	icon.root.Parent = iconSlot

	local variant: string = spec.variant or "Secondary"
	-- What the caller set. A request in flight shows as Waiting on top of it, so a refresh by the
	-- caller (e.g. the balance changed) does not make a waiting button look ready again.
	local state: ButtonState.State = "Normal"
	local pending = false
	local text = spec.text
	local price: string? = spec.price and spec.price.text
	local reason: string? = nil
	local localizeReason = true
	local message: { text: string, isReason: boolean, localize: boolean }? = nil
	local messageToken = 0
	local stopSpin: (() -> ())? = nil

	local function effective(): ButtonState.State
		return if pending then "Waiting" else state
	end

	local function place()
		local width, height = root.AbsoluteSize.X, root.AbsoluteSize.Y
		if width <= 0 or height <= 0 then
			return -- not laid out yet
		end
		if priceLabel.Visible then
			local maximum = priceLabel:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
			local spot = Placement.priced(
				width,
				height,
				math.ceil(height * Tokens.Gradient.LipFraction),
				maximum.MaxTextSize,
				label.TextBounds.X,
				priceLabel.TextBounds.X,
				Tokens.Price
			)
			label.Visible = true
			Style.place(label, spot.label)
			Style.place(priceLabel, spot.price)
			Style.place(iconSlot, spot.icon)
			return
		end
		local spinnerOnly = effective() == "Waiting" and width < Tokens.Button.SpinnerOnlyWidth
		label.Visible = not spinnerOnly
		local hasIcon = iconSlot.Visible and not spinnerOnly
		local spot = Placement.plain(width, height, hasIcon, label.TextBounds.X, Tokens.Button)
		Style.place(label, spot.label)
		Style.place(iconSlot, spot.icon)
	end

	local function render()
		local current = effective()
		local waiting = current == "Waiting"
		local shown: string? = nil
		local localize = true
		if message and not waiting then
			shown, localize = message.text, message.localize
		elseif current == "Disabled" and spec.reasonAlways then
			shown, localize = reason, localizeReason
		end
		if shown then
			-- Amber needs a dark face to be readable on, whatever the variant.
			face.apply(variant, "Disabled")
			label.Text = shown
			label.TextColor3 = Theme.Colours.Warning
			label.AutoLocalize = localize
		else
			face.apply(variant, current)
			label.Text = if waiting then Tokens.Text.Waiting else text
			label.TextColor3 = root.TextColor3
			label.AutoLocalize = waiting or spec.autoLocalize ~= false
		end
		local priced = price ~= nil and not shown and (current == "Normal" or current == "Disabled")
		priceLabel.Visible = priced
		priceLabel.Text = if priced then price :: string else ""
		priceLabel.TextColor3 = root.TextColor3
		-- With a message the icon matters: the frame colour alone would be the only cue.
		local iconName = if waiting
			then "Waiting"
			elseif shown then "Warning"
			elseif current == "Selected" then "Check"
			elseif priced and spec.price then spec.price.icon
			else spec.icon
		iconSlot.Visible = iconName ~= nil
		if iconName then
			icon.set(iconName)
		end
		place()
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

	local function setState(nextState: ButtonState.State, nextReason: string?, autoLocalize: boolean?)
		state = nextState
		reason = nextReason
		localizeReason = autoLocalize ~= false
		-- A shown reason follows the state: new text, or gone once it no longer holds.
		if message and message.isReason then
			message = if nextState == "Disabled" and nextReason
				then { text = nextReason, isReason = true, localize = localizeReason }
				else nil
		end
		render()
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	-- The icon stands next to the text, whose width changes with translation and scale.
	label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	priceLabel:GetPropertyChangedSignal("TextBounds"):Connect(place)
	root.Activated:Connect(function()
		if effective() == "Disabled" and reason and not spec.reasonAlways then
			show(reason, Tokens.Request.MessageSeconds, true, localizeReason)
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
		setPrice = function(nextPrice: string?)
			assert(spec.price, `Button {spec.name}: setPrice needs spec.price with the currency icon`)
			price = nextPrice
			render()
		end,
		state = effective,
		showMessage = function(nextText: string, seconds: number?, autoLocalize: boolean?)
			show(nextText, seconds or Tokens.Request.MessageSeconds, false, autoLocalize ~= false)
		end,
		onActivated = function(callback: () -> ())
			root.Activated:Connect(function()
				if ButtonState.accepts(effective()) then
					callback()
				end
			end)
		end,
		setPending = function(nextPending: boolean)
			pending = nextPending
			-- A retry, or a late answer, ends the message of the attempt before. The reason of a
			-- disabled button is not about a request and stays.
			if message and (pending or not message.isReason) then
				message = nil
			end
			render()
		end,
	}
	return table.freeze(self) :: any
end

return table.freeze(Button)
