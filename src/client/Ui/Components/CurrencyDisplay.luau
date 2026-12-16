--!strict
-- A currency with its icon and value (concept 10.2). Changes count up within half a second and
-- show "+3.4K" next to it. nil shows "–": no balance before the server has sent one.

local TweenService = game:GetService("TweenService")

local UiFolder = script.Parent.Parent
local DisplayMath = require(UiFolder:WaitForChild("DisplayMath"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local Icon = require(script.Parent:WaitForChild("Icon"))
local Style = require(script.Parent:WaitForChild("Style"))

local Ui = Theme.Config
local Tokens = Theme.Tokens

export type Spec = {
	name: string,
	icon: string, -- "Coins" or "SnowCoins" (Config.Images)
	zIndex: number,
	format: (value: number) -> string, -- NumberFormat.number
	formatGain: ((value: number) -> string)?, -- NumberFormat.signed; nil shows no "+X"
}
export type CurrencyDisplay = {
	root: Frame,
	value: TextLabel,
	set: (balance: number?) -> (),
	-- While held, a gain waits: the balance before it stays until release, then it counts up. For
	-- an amount that is still flying here. Less, or no balance, always shows at once. The flying
	-- amount was the "+X", so a gain that waited shows none of its own.
	hold: (held: boolean) -> (),
	-- Where "+X" stands, from the right edge, and how wide it may be. nil: no room, no "+X".
	placeGain: (offset: number, width: number?) -> (),
}

local CurrencyDisplay = {}

function CurrencyDisplay.new(spec: Spec): CurrencyDisplay
	local z = spec.zIndex
	local config = Tokens.Currency
	local root = Style.frame(spec.name, Theme.Surface, z)
	root.BackgroundTransparency = Ui.PanelTransparency
	Style.corner(root, Style.Round)
	Style.stroke(root, Theme.Colours.Outline, Tokens.Stroke.Normal)
	Style.gradient(root, Style.Sequence.Panel)

	local slot = Style.frame("IconSlot", nil, z + 1)
	slot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	slot.Position = UDim2.fromOffset(config.IconInset, config.IconInset)
	slot.Size = UDim2.new(1, -2 * config.IconInset, 1, -2 * config.IconInset)
	slot.Parent = root
	Icon.new(spec.icon, z + 1).root.Parent = slot

	local value = Style.label("Value", Ui.Text.Missing, Ui.TextSize.Value, z + 1, {
		display = true,
		autoLocalize = false,
	})
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Parent = root

	local gain = Style.label("Gain", "", Ui.TextSize.Button, z + 1, { display = true, autoLocalize = false })
	gain.TextColor3 = Theme.Colours.Success
	gain.TextXAlignment = Enum.TextXAlignment.Left
	gain.Position = UDim2.new(1, config.IconInset, 0, 0)
	gain.Size = UDim2.new(0, Ui.Hud.GainWidth, 1, 0)
	gain.Visible = false
	Style.worldText(gain)
	gain.Parent = root

	local function placeValue()
		local left = root.AbsoluteSize.Y + config.IconInset
		value.Position = UDim2.fromOffset(left, 0)
		value.Size = UDim2.new(1, -left - config.PaddingRight, 1, 0)
	end
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeValue)
	placeValue()

	-- TweenService moves this number; the label follows its Changed event.
	local counter = Instance.new("NumberValue")
	counter.Name = "Counter"
	counter.Parent = root
	local balance: number? = nil
	local from = 0
	local counting: Tween? = nil
	local gainToken = 0
	local hasGainRoom = true
	local held = false
	local waiting: number? = nil -- the balance that came while held

	counter.Changed:Connect(function(current: number)
		if counting and balance then
			value.Text = spec.format(DisplayMath.counted(current, from, balance))
		end
	end)

	local function stop()
		local tween = counting
		if tween then
			counting = nil
			tween:Cancel()
		end
	end

	local function showGain(amount: number)
		local formatGain = spec.formatGain
		if formatGain == nil or not hasGainRoom then
			return
		end
		gainToken += 1
		local token = gainToken
		gain.Text = formatGain(amount)
		gain.Visible = true
		task.delay(Tokens.Motion.GainShow, function()
			if token == gainToken then
				gain.Visible = false
			end
		end)
	end

	local function countTo(target: number)
		counter.Value = from
		local info = TweenInfo.new(Tokens.Motion.CountUp, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(counter, info, { Value = target })
		counting = tween
		tween.Completed:Connect(function()
			if counting == tween then
				counting = nil
				value.Text = spec.format(target)
			end
		end)
		tween:Play()
	end

	local function set(nextBalance: number?, quiet: boolean?)
		if held and nextBalance and balance and nextBalance > balance then
			waiting = nextBalance
			return
		end
		waiting = nil
		local previous = balance
		if nextBalance == previous then
			return
		end
		stop()
		balance = nextBalance
		if nextBalance == nil then
			value.Text = Ui.Text.Missing
		elseif DisplayMath.shouldCount(previous, nextBalance) then
			local grown = DisplayMath.gain(previous, nextBalance)
			if grown and not quiet then
				showGain(grown)
			end
			from = previous :: number
			countTo(nextBalance)
		else
			value.Text = spec.format(nextBalance)
		end
	end

	local function hold(nextHeld: boolean)
		if nextHeld == held then
			return
		end
		held = nextHeld
		if held then
			-- The balance may have arrived just before the sale was announced: back to its start.
			if counting and balance and balance > from then
				waiting = balance
				balance = from
				stop()
				gain.Visible = false
				value.Text = spec.format(from)
			end
		elseif waiting then
			set(waiting, true)
		end
	end

	local function placeGain(offset: number, width: number?)
		hasGainRoom = width ~= nil
		gain.Position = UDim2.new(1, offset, 0, 0)
		gain.Size = UDim2.new(0, width or 0, 1, 0)
		if width == nil then
			gain.Visible = false
		end
	end

	root.Destroying:Connect(stop)
	return table.freeze({
		root = root,
		value = value,
		set = function(nextBalance: number?)
			set(nextBalance)
		end,
		hold = hold,
		placeGain = placeGain,
	})
end

return table.freeze(CurrencyDisplay)
