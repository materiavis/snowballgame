--!strict
-- A currency with its icon and value (concept 10.2). Changes count up within half a second and
-- show "+3.4K" next to it. nil shows "–": no balance before the server has sent one.

local TweenService = game:GetService("TweenService")

local UiFolder = script.Parent.Parent
local DisplayMath = require(UiFolder:WaitForChild("DisplayMath"))
local HeldBalance = require(UiFolder:WaitForChild("HeldBalance"))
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
	-- For an amount that is still flying here: holds it back from the balance until the returned
	-- function runs, then it counts up. Everything else shows at once (HeldBalance). The flying
	-- amount was the "+X", so a landing shows none of its own.
	hold: (amount: number) -> () -> (),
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

	local gain = Style.label("Gain", "", Ui.TextSize.KeyValue, z + 1, { display = true, autoLocalize = false })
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
	local balance: number? = nil -- shown, or counting towards it
	local real: number? = nil -- the last one from outside, with what is still in the air
	local from = 0
	local counting: Tween? = nil
	local gainToken = 0
	local hasGainRoom = true
	local held = HeldBalance.new()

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
				held.settle()
			end
		end)
		tween:Play()
	end

	local function show(nextBalance: number?, quiet: boolean?)
		local previous = balance
		if nextBalance == previous then
			return
		end
		stop()
		balance = nextBalance
		if nextBalance == nil then
			value.Text = Ui.Text.Missing
			gain.Visible = false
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

	-- A gain that only just began to count may go back to its start; later it stays, because the
	-- display must not jump back to an older balance.
	local function mayTakeBack(target: number): boolean
		if counting == nil or balance == nil then
			return false
		end
		return counter.Value - target <= (balance - target) * Tokens.Currency.TakeBackShare
	end

	local function hold(amount: number): () -> ()
		local release = held.hold(amount, mayTakeBack)
		local target = held.shown()
		if target ~= balance then
			stop()
			balance = target
			gain.Visible = false
			value.Text = if target then spec.format(target) else Ui.Text.Missing
		end
		return function()
			release()
			show(held.shown(), true)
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
			-- What is shown can also rise because a purchase spent an amount in the air. That is no gain.
			local grown = DisplayMath.gain(real, nextBalance) ~= nil
			real = nextBalance
			show(held.set(nextBalance), not grown)
		end,
		hold = hold,
		placeGain = placeGain,
	})
end

return table.freeze(CurrencyDisplay)
