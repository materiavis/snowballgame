--!strict
-- Look and feel of the barrier sign, the unlock window and the zone teleport window (#39, #198,
-- ADR 0014). Spielraum (concept 7.6: look of the barrier). Pure data. Shared tokens and the older
-- texts stay in Config.Ui; new texts of these screens go here. Studs and seconds in the first part,
-- base pixels (scaled with the layout scale) in the windows.

local ZoneUi = {
	-- The character "walks into" a barrier when its root is inside the barrier's box grown by
	-- this many studs (the blocking parts stop it at the face). Checked on the client every
	-- WalkInInterval seconds; leaving the grown box arms it again.
	WalkInMargin = 3,
	WalkInInterval = 0.1,

	-- Sign above a barrier: a BillboardGui at the barrier's LabelAnchor, else OffsetStuds above the
	-- top of its PrimaryPart. All in studs. WidthStuds is the most it takes; the sign itself is as
	-- wide as its text.
	Label = table.freeze({
		WidthStuds = 24,
		HeightStuds = 5.8,
		OffsetStuds = 3,
		MaxDistance = 200,
		-- Between these distances the sign scales with the world. Nearer it stops growing, farther
		-- away it shrinks only until a stud is StudPixels on the screen: its zone then has 14 px and its
		-- price 18 px. So a large screen does not show a large sign from far away.
		DistanceLowerLimit = 25,
		StudPixels = 7.8,

		Outline = 0.14, -- dark edge, then the border, then the face
		Border = 0.28,
		Corner = 1.2,
		PaddingX = 0.9,
		Gap = 0.5,
		Icon = 2.9,
		CoinIcon = 2.2,
		CoinGap = 0.3,
		TitleSize = 1.85, -- text sizes
		PriceSize = 2.35,
		SoonSize = 1.8,
		LineOverlap = 0.25, -- the two lines' boxes are higher than their letters
		-- The sign gets narrower only if at least this share of it would go: the font steps in whole
		-- pixels while the camera moves.
		ShrinkFrom = 0.12,
	}),

	-- Both windows: the round snow badge with the zone number, and the lines of the fonts in text
	-- sizes, so no letter is cut.
	DisplayLine = 1.21,
	TextLine = 1.26,

	-- Width of "No answer. Try again." in text sizes, and of its sign with the gap (UiTheme.Message).
	-- With less room the message takes the place of the number badge too (teleport), or of the
	-- price (unlock).
	MessageEms = 10.2,
	MessageSign = 26,

	UnlockWindow = table.freeze({
		Badge = 46,
		BadgeGap = 12,
		LineOverlap = 3, -- between question and name
		-- Between the parts, and above and below the price in its pill. Both shrink together on short
		-- screens, so "Yes" and "No" always end inside the window.
		Gap = 10,
		-- With less than this for all gaps, badge and zone name go.
		MinSpare = 12,
		PillPadding = 4,
		PillPaddingX = 12,
		PriceIcon = 26,
		PriceGap = 6,
		ButtonGap = 8,
	}),
	TeleportWindow = table.freeze({
		-- Not scaled: room for a row's gamepad ring, which the list would cut off.
		Edge = 6,
		Gap = 10,
		-- A list that scrolls ends inside a row: at least Peek of it shows and Peek is missing.
		-- Where it would not, the gap goes down to MinGap (not scaled: the ring of the marked row
		-- and the edge of the next one need it), then the rows get higher.
		Peek = 12,
		MinGap = 8,
		-- How far a list with a scrollbar reaches into the window's padding on the right (not
		-- scaled). Less than Edge, so that the bar's end stays off the window's round corner.
		BarEdge = 2,
		TwoColumnsFrom = 420, -- width of the list in pixels
		StateHeight = 130, -- loading, empty and error on screens where the window follows its content

		PaddingX = 7,
		Badge = 32,
		PartGap = 6,
		Pin = 22,
		-- Pixels (not scaled) the longest zone name needs. With less beside the pin, the row has no
		-- pin, and the spinner stands on the number badge.
		NameWidth = 116,
		HereIcon = 16,
		HereGap = 3,
	}),

	Text = table.freeze({
		Zone = "Zone {zone}",
		Question = "Unlock Zone {zone}?",
		ComingSoon = "Coming soon",
		YouAreHere = "You are here",
		NoZones = "No zones to show yet.",
	}),
}

return table.freeze(ZoneUi)
