--!strict
-- Look and feel of the Upgrades window (#36, #198, ADR 0010). Pure data. Shared tokens (colours,
-- fonts, text sizes, 44 px floor) and the existing texts stay in Config.Ui; new texts of this
-- screen go here. Sizes are base pixels, scaled with the layout scale.

local UpgradeUi = {
	-- Spielraum (concept 7.8: look of the menu). One card per upgrade: picture and level, name,
	-- effect now and after the next level with its unit, and the buy button with coin and price.
	UpgradesWindow = table.freeze({
		-- A list narrower than CompactBelow puts the unit on its own line; below NarrowBelow the
		-- picture also moves in front of the name and the level in front of the unit.
		CompactBelow = 420,
		NarrowBelow = 270,

		RowGap = 8,
		CompactRowGap = 6, -- closer on phones, so the third card shows that the list goes on
		RowPadding = 3,
		ButtonInset = 4, -- between the button and the side of its card
		ColumnGap = 4,
		-- Not scaled: room for the gamepad ring of a row, and between the rows and the scrollbar.
		Edge = 3,
		ScrollGap = 5,
		-- A list that scrolls always ends inside a card: at least this much of it shows, and at least
		-- this much of it is missing. Otherwise the list would look finished.
		Peek = 10,

		-- Picture over the level. It grows by up to PictureSpare where the effect leaves room, so
		-- "100/100" stands clear of the texts beside it.
		PictureColumn = 46,
		PictureSpare = 6,
		Picture = 34,
		NarrowPicture = 18, -- as high as the name beside it
		-- Width of the button in price sizes: just enough for the coin beside the price
		-- (Placement.priced). A row that has no room for EffectEms beside it takes the narrow one.
		BuyEms = 5.38,
		EffectEms = 6.2, -- width of "×4.40 → ×4.45" in text sizes
		-- In narrow lists "99/100 · Coins per ball" needs the rest of the row at 12 px. The widest price
		-- is 78 px wide there, the button 81.
		NarrowBuyWidth = 95,
		NarrowMaxWidth = 84, -- "MAX" with its check mark instead of the button
		LockedPictureTransparency = 0.5,

		-- Line of the text fonts in text sizes, so no line is too low for its letters.
		LineHeight = 1.26,
		-- From line to line in compact lists. The boxes keep LineHeight and overlap by their empty
		-- edges, so the card is lower and no letter is cut.
		LinePitch = 1.06,
		MessageFloor = 14, -- px, not scaled: two lines of a message fit at least at this size
		TextGap = 3, -- between the effect now, after and its unit
		Dot = 2, -- between level and unit in narrow lists

		-- How long the "Need … more" message stays after a tap on a greyed buy button.
		MissingMessageSeconds = 2,
	}),

	-- Icon beside "MAX" and "Coming soon", like the parts of a button (Placement.plain).
	Tag = table.freeze({ PaddingX = 1, IconFraction = 0.38, IconGap = 4 }),

	-- How each upgrade reads in the window (Spielraum). The effect is shown as Prefix .. value with
	-- value = effect * Scale at Decimals decimals; Unit is its own label, so it can translate.
	-- Icon is a Config.Images name.
	UpgradeRows = table.freeze({
		growth = table.freeze({
			Name = "Growth",
			Icon = "Growth",
			Prefix = "",
			Unit = "s to MAX",
			Scale = 1,
			Decimals = 2,
		}),
		walkSpeed = table.freeze({
			Name = "Walk Speed",
			Icon = "WalkSpeed",
			Prefix = "",
			Unit = "studs/s",
			Scale = 1,
			Decimals = 2,
		}),
		magnet = table.freeze({
			Name = "Magnet",
			Icon = "Magnet",
			Prefix = "",
			Unit = "studs",
			Scale = 1,
			Decimals = 1,
		}),
		sellValue = table.freeze({
			Name = "Sell Value",
			Icon = "SellValue",
			Prefix = "×",
			Unit = "Coins per ball",
			Scale = 1,
			Decimals = 2,
		}),
		stability = table.freeze({
			Name = "Stability",
			Icon = "Stability",
			Prefix = "",
			Unit = "% lost per hit",
			Scale = 100,
			Decimals = 2,
		}),
	}),
}

return table.freeze(UpgradeUi)
