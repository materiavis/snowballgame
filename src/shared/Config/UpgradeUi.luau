--!strict
-- Look and feel of the Upgrades window (#36, #198, ADR 0010). Pure data. Shared tokens (colours,
-- fonts, text sizes, 44 px floor) and the existing texts stay in Config.Ui; new texts of this
-- screen go here. Sizes are base pixels, scaled with the layout scale.

local UpgradeUi = {
	-- Spielraum (concept 7.8: look of the menu). One card per upgrade: picture and level, name,
	-- effect now and after the next level with its unit, and the buy button with coin and price.
	UpgradesWindow = table.freeze({
		-- A list narrower than CompactBelow puts the unit on its own line. Where the texts still do
		-- not fit (TextFloor), the picture also moves in front of the name and the level in front of
		-- the unit.
		CompactBelow = 465,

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
		PictureColumnLeast = 41, -- px, not scaled: "100/100" has 12 px
		PictureSpare = 6,
		Picture = 34,
		NarrowPicture = 18, -- as high as the name beside it
		-- Width of the button in price sizes: just enough for the coin beside the price
		-- (Placement.priced). A row whose texts do not fit beside it takes the narrow one.
		BuyEms = 5.38,

		-- What the texts beside the button need, in text sizes: the widest effect "30.40 → 30.08", and
		-- one of the two lines of "Your progress is still loading…".
		EffectEms = 6.55,
		MessageEms = 7.35,
		NameEms = 5.55, -- "Walk Speed"; a narrow picture leaves it this much at TextFloor
		EffectShrink = 0.9, -- the effect may be this much smaller to keep the coin beside the price
		TextFloor = 14, -- px, not scaled: names, effects and messages never get smaller

		NarrowBuyWidth = 95,
		-- A narrow button gives way to the texts down to this: the widest price still has 18 px.
		NarrowBuyLeast = 77, -- px, not scaled
		LevelUnitEms = 9.45, -- "99/100" and "Coins per ball" on one line of narrow cards
		LevelDigitEms = 0.62, -- one digit more: "100/100"
		CaptionFloor = 12, -- px, not scaled
		-- "MAX" with its check mark instead of the button, at least this much beside the check mark (px,
		-- not scaled: the word has 18 px). What it leaves of the button's width goes to the unit.
		NarrowMaxWord = 49,
		LockedPictureTransparency = 0.5,

		-- Line of the text fonts in text sizes, so no line is too low for its letters.
		LineHeight = 1.26,
		-- From line to line in compact lists. The boxes keep LineHeight and overlap by their empty
		-- edges, so the card is lower and no letter is cut.
		LinePitch = 1.06,
		MessageDrop = 2, -- a message on compact cards, below the line of the effect
		TextGap = 3, -- between the effect now, after and its unit
		Dot = 2, -- between level and unit in narrow lists

		-- How long the "Need … more" message stays after a tap on a greyed buy button.
		MissingMessageSeconds = 2,
	}),

	-- Icon beside "MAX" and "Coming soon", like the parts of a button (Placement.plain). The lock is
	-- smaller, because its text is longer.
	Tag = table.freeze({ PaddingX = 1, IconFraction = 0.38, IconGap = 4 }),
	LockTag = table.freeze({ PaddingX = 1, IconFraction = 0.3, IconGap = 3 }),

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
