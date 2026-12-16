--!strict
-- The look as numbers (ADR 0020): contrast of every text and surface pair the UI uses, size
-- floors at the smallest layout scale, and motion times.

local T = require("../../TestKit")
local roblox = require("@lune/roblox") :: any
local Layout = require("../../../src/client/Ui/Layout")
local ButtonState = require("../../../src/client/Ui/ButtonState")
local Rarity = require("../../../src/shared/Config/Rarity") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any
local UiTheme = require("../../../src/shared/Config/UiTheme") :: any

type Rgb = { number }

local WHITE: Rgb = { 255, 255, 255 }
local C = Ui.Colours

local function luminance(rgb: Rgb): number
	local function channel(value: number): number
		local c = value / 255
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(rgb[1]) + 0.7152 * channel(rgb[2]) + 0.0722 * channel(rgb[3])
end

local function contrast(a: Rgb, b: Rgb): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- `over` drawn with `transparency` on top of `under`.
local function blend(over: Rgb, under: Rgb, transparency: number): Rgb
	local out = {}
	for i = 1, 3 do
		out[i] = over[i] * (1 - transparency) + under[i] * transparency
	end
	return out
end

local function times(rgb: Rgb, factor: number): Rgb
	return { rgb[1] * factor, rgb[2] * factor, rgb[3] * factor }
end

-- The worst background of a HUD panel: white snow behind it.
local PANEL = blend(C.Surface, WHITE, Ui.PanelTransparency)

local function readable(text: Rgb, surface: Rgb, label: string)
	local ratio = contrast(text, surface)
	T.isTrue(ratio >= 4.5, string.format("%s is %.2f:1", label, ratio))
end

local function hue(rgb: Rgb): number?
	local r, g, b = rgb[1], rgb[2], rgb[3]
	local high, low = math.max(r, g, b), math.min(r, g, b)
	if high - low < 20 then
		return nil -- grey
	end
	local d = high - low
	local value = if high == r then (g - b) / d % 6 elseif high == g then (b - r) / d + 2 else (r - g) / d + 4
	return value * 60
end

local function deepFrozen(value: any, path: string)
	if type(value) == "table" then
		T.isTrue(table.isfrozen(value), `{path} is frozen`)
		for key, child in value do
			deepFrozen(child, `{path}.{key}`)
		end
	end
end

return T.suite("Ui Theme (ADR 0020)", function(test)
	test("text colours are readable on windows, cards and panels over snow", function()
		for _, key in { "Text", "TextMuted", "Max", "Warning", "Error", "Success", "Coins", "SnowCoins", "Select" } do
			readable(C[key], C.Surface, `{key} on Surface`)
			readable(C[key], C.SurfaceRaised, `{key} on SurfaceRaised`)
			readable(C[key], PANEL, `{key} on a panel over snow`)
		end
	end)

	test("other surfaces carry the text they are used with", function()
		readable(C.Text, C.Brand, "Text on Brand")
		readable(C.Text, C.Primary, "window title on the header")
		readable(C.Text, C.ProgressFill, "value on the progress fill")
		readable(C.Text, C.ProgressTrack, "value on the progress track")
		readable(C.Text, C.Confirm, "value on a full bar, On on a toggle")
		readable(C.TextMuted, C.ProgressTrack, "Off on a toggle")
		readable(C.TextDark, C.Snow, "key cap")
		readable(C.Text, C.Outline, "tooltip and card mark")
		readable(C.Text, C.Primary, "badge")
	end)

	test("the scrollbar thumb stands out from windows, cards and its rail (3:1)", function()
		for _, key in { "Surface", "SurfaceRaised", "Outline" } do
			local ratio = contrast(C.ScrollThumb, C[key])
			T.isTrue(ratio >= 3, string.format("thumb on %s is %.2f:1", key, ratio))
		end
	end)

	test("every button face carries its text in every state", function()
		local buttons = UiTheme.Buttons
		for variant, colours in buttons do
			readable(C[colours.Text], C[colours.Face], `{variant}`)
		end
		for _, state in { "Normal", "Selected", "Waiting", "Disabled" } do
			for _, hover in { false, true } do
				for _, pressed in { false, true } do
					for variant in buttons do
						local look = ButtonState.look(buttons, variant, state :: any, hover, pressed)
						local shade = look.shade and UiTheme.Shade[look.shade]
						local text, face = C[look.text], C[look.face]
						if shade then
							-- The veil lies over face and text.
							text = blend(C[shade.Colour], text, shade.Transparency)
							face = blend(C[shade.Colour], face, shade.Transparency)
						end
						readable(text, face, `{variant} {state} hover={hover} pressed={pressed}`)
					end
				end
			end
		end
	end)

	test("a button gradient that also darkens the text keeps it readable", function()
		-- Components.button has its text on the button itself.
		for _, face in { "Brand", "SurfaceRaised", "Surface" } do
			local factor = UiTheme.Gradient.ButtonBottom
			readable(times(C.Text, factor), times(C[face], factor), `Text on {face} at the bottom`)
		end
	end)

	test("rarity text is readable, the fill keeps the original hue", function()
		for id, tier in Rarity.Tiers do
			readable(tier.Color, C.Surface, `{id} on Surface`)
			readable(tier.Color, C.SurfaceRaised, `{id} on SurfaceRaised`)
			readable(tier.Color, PANEL, `{id} on a panel over snow`)
			local textHue, fillHue = hue(tier.Color), hue(tier.FillColor)
			if textHue and fillHue then
				local apart = math.abs(textHue - fillHue)
				T.isTrue(math.min(apart, 360 - apart) <= 15, `{id}: hue moved by {apart} degrees`)
			end
		end
	end)

	test("texts and targets keep their floors at the smallest scale", function()
		local px = function(base: number): number
			return Layout.px(base, Ui.MinScale)
		end
		local size = Ui.TextSize
		T.isTrue(px(size.Caption) >= 12, "caption")
		for _, key in { "Body", "Hint", "Button", "Title" } do
			T.isTrue(px(size[key]) >= 14, key)
		end
		T.isTrue(px(size.Value) >= 18, "currency")
		T.isTrue(px(size.KeyValue) >= 18, "price")
		T.isTrue(Ui.MinTouchTarget >= 44, "touch target")
		local small = { width = 568, height = 262, touch = true }
		T.isTrue(Layout.button(small, Ui) >= 44, "button on the smallest phone")
	end)

	test("fixed-size parts hold their text", function()
		-- These do not scale with the layout, so they must fit at the largest scale.
		local tooltip = UiTheme.Tooltip
		T.isTrue(tooltip.KeyHeight <= tooltip.Height, "key cap in the tooltip")
		T.isTrue(Ui.TextSize.Hint * 1.2 <= tooltip.KeyHeight, "tooltip text line")
		T.isTrue(Ui.TextSize.Caption <= UiTheme.Badge.Height, "badge number")
		T.isTrue(Ui.TextSize.Caption <= UiTheme.Card.MarkHeight, "card mark")
		T.isTrue(UiTheme.Toggle.Knob + 2 * UiTheme.Toggle.Inset <= UiTheme.Toggle.TrackHeight, "toggle knob")
	end)

	test("motion times follow the UI standard", function()
		local motion = UiTheme.Motion
		for _, key in { "WindowOpen", "WindowClose" } do
			T.isTrue(motion[key] >= 0.15 and motion[key] <= 0.25, key)
		end
		T.isTrue(motion.CountUp <= 0.5, "count-up")
		T.equal(UiTheme.Request.TimeoutSeconds, 5, "request timeout")
	end)

	test("fonts, key codes and colour names exist", function()
		for use, name in Ui.Fonts do
			T.isTrue(
				pcall(function()
					return roblox.Enum.Font[name]
				end),
				`Enum.Font.{name} for {use}`
			)
			T.isTrue(name ~= "Legacy" and name ~= "SourceSans", `{use} is not a Roblox default`)
		end
		T.isTrue(not pcall(function()
			return roblox.Enum.Font.NoSuchFont
		end), "unknown fonts are rejected")
		for variant, colours in UiTheme.Buttons do
			for part, key in colours do
				T.isTrue(C[key], `{variant}.{part} uses the unknown colour {key}`)
			end
		end
		for name, shade in UiTheme.Shade do
			T.isTrue(C[shade.Colour], `Shade.{name}`)
		end
	end)

	test("the tokens are frozen", function()
		deepFrozen(UiTheme, "UiTheme")
	end)
end)
