--!strict
-- Tokens of the component set (ADR 0020): how Config.Ui's colours, fonts and sizes become
-- buttons, windows and motion. Pure data, tested headless. Colour values here are keys of
-- Config.Ui.Colours, pixels are base pixels (scaled with Layout.px), seconds are seconds.

local UiTheme = {
	Radius = table.freeze({ Small = 8, Normal = 12, Window = 18 }),
	Stroke = table.freeze({ Normal = 2, Strong = 3, Focus = 3 }),

	-- A gradient multiplies the colour under it (and a button's text), so 1 keeps it and lower
	-- values darken it. Runs top to bottom.
	Gradient = table.freeze({
		PanelBottom = 0.88,
		ButtonBottom = 0.92,
		-- The button's lip: a hard darker edge over this share of its height.
		Lip = 0.6,
		LipFraction = 0.08,
		PressedTop = 0.75,
		HeaderBottom = 0.75,
		SnowHold = 0.55, -- snow stays white down to here, then turns to Colours.Ice
		ProgressBottom = 0.82,
	}),

	-- Faces of a button at rest. Text on every face reaches 4.5:1 (Theme.spec).
	Buttons = table.freeze({
		Primary = table.freeze({ Face = "Primary", Text = "Text", Stroke = "Outline" }),
		Secondary = table.freeze({ Face = "Secondary", Text = "Text", Stroke = "Outline" }),
		Confirm = table.freeze({ Face = "Confirm", Text = "Text", Stroke = "Outline" }),
		-- Waiting and disabled buttons are flat and quiet, whatever their variant.
		Quiet = table.freeze({ Face = "SurfaceRaised", Text = "TextMuted", Stroke = "Edge" }),
		TabSelected = table.freeze({ Face = "Snow", Text = "Brand", Stroke = "Outline" }),
		Tab = table.freeze({ Face = "SurfaceRaised", Text = "TextMuted", Stroke = "Outline" }),
	}),
	-- A light veil and a light stroke on hover, a dark veil while pressed. Stronger ones would take white text on the
	-- Confirm face under 4.5:1.
	Shade = table.freeze({
		Hover = table.freeze({ Colour = "Snow", Transparency = 0.94, Stroke = "TextMuted" }),
		Press = table.freeze({ Colour = "Outline", Transparency = 0.86 }),
	}),

	-- Below SpinnerOnlyWidth px a waiting button shows only its spinner: the word would be too small.
	Button = table.freeze({ PaddingX = 10, IconFraction = 0.5, IconGap = 6, SpinnerOnlyWidth = 120 }),
	-- The price under the word on a buy button. LongestEms: width of "222.2Qa", the widest price up
	-- to 999.9Sx, in text sizes of the display font. LineHeight: the font's line in text sizes.
	Price = table.freeze({ LongestEms = 4.1, LineHeight = 1.21, PaddingX = 1, IconFraction = 0.8, IconGap = 4 }),
	IconButton = table.freeze({ IconFraction = 0.74, DisabledIconTransparency = 0.55 }),
	Badge = table.freeze({ Height = 20, Dot = 15, DigitWidth = 7, Overhang = 7, Max = 99 }),
	Tooltip = table.freeze({ Height = 32, Gap = 8, PaddingX = 10, KeyHeight = 22, KeyPaddingX = 5, ZIndex = 50 }),
	-- Names of the D-pad keys in a tooltip.
	DPadKeys = table.freeze({ Up = "D-pad ↑", Down = "D-pad ↓", Left = "D-pad ←", Right = "D-pad →" }),
	Toggle = table.freeze({ Width = 84, TrackHeight = 34, Knob = 26, Inset = 4 }),
	Card = table.freeze({ TintTransparency = 0.72, TintHeight = 0.45, MarkHeight = 24, MarkIcon = 16, MarkInset = 6 }),
	-- TakeBackShare: how far a gain may have counted up and still go back for an amount in the air.
	Currency = table.freeze({ TakeBackShare = 0.2, IconInset = 6, PaddingRight = 12 }),
	Scroll = table.freeze({ Thickness = 6, Gap = 6, Rail = 2 }),
	Message = table.freeze({ Icon = 20, Gap = 6, PaddingX = 10, PaddingY = 4 }),
	Tabs = table.freeze({ MarkerWidth = 0.4, MarkerHeight = 3, MarkerBottom = 0.86 }),
	State = table.freeze({ Icon = 34, Gap = 8, MeetFraction = 0.45 }),

	-- Red title band with a cap of snow. The cap hangs over the window by Overhang px per side;
	-- each drip is { x share, width share, height px }. Nothing of it takes input.
	Window = table.freeze({
		CapTop = -9, -- within Config.Ui.Margin, so the cap stays on the screen
		CapHeight = 14,
		CapOverhang = 5,
		DripTop = 1,
		-- Longest drip under a title with a second line; the title then starts higher.
		DripMaxWithLine = 17,
		TitleShare = 0.56, -- of the title row, the rest is the second line
		LineIconGap = 4,
		LineItemGap = 10,
		Drips = table.freeze({
			table.freeze({ 0, 0.08, 29 }),
			table.freeze({ 0.06, 0.09, 23 }),
			table.freeze({ 0.13, 0.06, 20 }),
			table.freeze({ 0.38, 0.08, 21 }),
			table.freeze({ 0.44, 0.09, 25 }),
			table.freeze({ 0.51, 0.06, 20 }),
			table.freeze({ 0.69, 0.07, 22 }),
		}),
		CloseCrossLength = 0.46, -- share of the close button
		CloseCrossThickness = 6,
	}),

	Motion = table.freeze({
		Hover = 0.08,
		Press = 0.06,
		WindowOpen = 0.18, -- 0.15 to 0.25 (UI standard)
		WindowClose = 0.15,
		WindowScale = 0.92, -- size a window opens from and closes to
		Toggle = 0.15,
		CountUp = 0.45, -- the real value is readable again within 0.5 s
		GainShow = 1, -- how long "+3.4K" stays next to a currency
		SpinPeriod = 1,
	}),

	-- Requests to the server (PendingRequest).
	Request = table.freeze({ TimeoutSeconds = 5, MessageSeconds = 2 }),

	-- Texts of the components themselves, without game meaning.
	Text = table.freeze({
		Waiting = "Wait…",
		Loading = "Loading…",
		Failed = "Did not work. Try again.",
		TimedOut = "No answer. Try again.",
		On = "On",
		Off = "Off",
	}),
}

return table.freeze(UiTheme)
