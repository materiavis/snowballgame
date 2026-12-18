--!strict
-- Look and feel of the pets window and the egg station label (#41, ADR 0013), moved out of
-- Config.Ui with #196 so the screens' lane can tune them alone. Pure data. Shared tokens
-- (colours, fonts, text sizes, 44 px floor) and the existing texts stay in Config.Ui; new texts
-- of the pet, egg and find screens go here.

local PetUi = {
	-- Pets window (#41, #197). Spielraum (concept 7.9: look of the inventory). A grid of cells, and a
	-- bar for the chosen pet with the one Equip button. Pixels are base pixels, scaled with
	-- Layout.px. "Wide" is the PC window, the rest are phones and tablets.
	PetsWindow = table.freeze({
		-- "×1.15": at most this many decimals, trailing zeros dropped (concept writes ×1.1, ×4.4).
		MultiplierDecimals = 2,
		Grid = table.freeze({
			WideFrom = 400, -- content width from which the cells also carry the pet's name
			CellMinWidth = 60, -- real pixels: five stars at the caption floor of 12 px just fit
			Columns = 4, -- at most; fewer when a cell would get narrower than CellMinWidth
			CellHeight = 72,
			WideCellMinWidth = 84,
			WideColumns = 5,
			WideCellHeight = 100,
			-- These three are real pixels, not scaled, because the frames outside a cell are not either.
			-- A chosen, equipped pet has 6 px of frame (two strong strokes), its neighbour up to 3 px.
			Gap = 10,
			Inset = 6, -- round the cells, so the list does not cut off that frame
			BarGap = 3, -- between that frame and the scrollbar
			-- Rows kept ready above and below the visible ones, for gamepad selection and scrolling.
			BufferRows = 1,
		}),
		Cell = table.freeze({
			-- Share of the rarity's fill colour in the cell, the rest is Colours.Outline.
			TintTop = 0.46, -- white text keeps 4.5:1 on Legendary, also under the hover veil
			TintBottom = 0.22,
			StripTint = 0.04, -- behind the stars
			StripHeight = 19,
			Padding = 3,
			BonusHeight = 18,
			NameHeight = 20, -- wide cells only
			Picture = 32,
			WidePicture = 40,
			Badge = 21, -- the check mark of an equipped pet, with its outline
			BadgeInset = 0, -- from the outline to the cell's edge
			BadgeGap = 2, -- real pixels between the bonus and the outline
			BadgeIcon = 0.9, -- share of the white disc inside the outline
			-- The stars get smaller rather than closer than this to the frame, down to 12 px. One star
			-- is about 0.8 of the text size wide.
			StarMargin = 3,
			StarEms = 0.8,
			MostStars = 5,
			StarMinSize = 12,
			FocusLine = 2, -- white, inside the cell: only the controller's cell has it, not the chosen one
			Crown = 17, -- stands where the stars are, for the Secret rarity
			WaitingTransparency = 0.65, -- the picture under the spinner
		}),
		Detail = table.freeze({
			ButtonWidth = 100,
			WideButtonWidth = 136, -- "Slots full" on one line
			Gap = 8,
			Picture = 38, -- wide window only
			NameShare = 0.5, -- of the bar's height
			StarGap = 5,
			-- A message shorter than this (real pixels) takes two lines and the name's place, so it
			-- keeps 14 px. "No answer. Try again." with its icon needs 185 px.
			MessageOneLineWidth = 185,
			LoadingWidth = 190,
		}),
		Header = table.freeze({
			-- A value gets at least this many text sizes per character, else the coin multiplier
			-- moves up beside the title.
			EmsPerCharacter = 0.6,
			MinTextSize = 14,
			MinCharacters = 5, -- "50/50": "–" while loading must not move the values about
		}),
		CountIcon = "Pets", -- Config.Images: beside the pet count, and for the empty window
		-- The picture of every pet until the pet pictures exist (open question in #195): four toes
		-- and a pad as { x, y, width, height }, shares of a square.
		Paw = table.freeze({
			table.freeze({ 0.12, 0.32, 0.19, 0.27 }),
			table.freeze({ 0.31, 0.09, 0.19, 0.30 }),
			table.freeze({ 0.53, 0.09, 0.19, 0.30 }),
			table.freeze({ 0.72, 0.32, 0.19, 0.27 }),
			table.freeze({ 0.28, 0.54, 0.47, 0.39 }),
		}),
		-- The window's other words are in Config.Ui.Text.
		Text = table.freeze({
			-- Values, never translated.
			Slots = "{used}/{total}",
			Count = "{count}/{size}",
			-- Words, translated.
			SlotsFullHint = "Unequip a pet first",
			Loading = "Loading your pets…",
		}),
	}),

	-- Egg station (#41, #197; concept 7.9, 8.5: the chances always show before the purchase). Away from
	-- the prompt a price pill and the chances hang at the station. At the prompt the same card stands
	-- at a fixed place on the screen. Base pixels, so text never depends on the distance.
	EggStation = table.freeze({
		-- Above the PrimaryPart when the station has no LabelAnchor, in studs.
		OffsetStuds = table.freeze({ 0, 6, 0 }),
		-- Studs from the camera.
		PillDistance = 80,
		ChancesDistance = 40,

		Card = table.freeze({
			PaddingX = 9,
			PaddingY = 5,
			HeaderHeight = 30,
			HeaderIcon = 24,
			Gap = 5,
			RowHeight = 22,
			WideRowHeight = 26,
			-- Small phones: lower rows, and the message takes the place of the name.
			CompactRowHeight = 21,
			MessageHeight = 27,
			Paw = 16,
			StarsWidth = 48, -- five stars at the caption size
			StarsLeast = 51, -- real pixels: the caption size does not shrink with the screen
			Crown = 18,
			ChanceWidth = 50, -- "59.99%"
			ChanceLeast = 47, -- real pixels, 14 px text
			RarityWidth = 88, -- the word, only on the wide world card
			WorldWidth = 280,
			WideWorldWidth = 372,
			NameSize = 19,
			ChanceSize = 18,
			StarSize = 14,
		}),
		-- The price with its coin, red while the egg can be bought.
		Price = table.freeze({ Height = 27, Icon = 20, Gap = 4, PaddingX = 8, LongestEms = 4.1 }),
		Pill = table.freeze({
			Height = 38,
			PaddingX = 12,
			Gap = 10,
			Icon = 24,
			CheckIcon = 18, -- "enough coins", behind the price
			NameWidth = 120, -- "Egg Station", an egg without a name
			TextWidth = 130, -- "Coming soon"
			Pointer = 12,
			MaxWidth = 320,
		}),

		Dock = table.freeze({
			TouchWidth = 280,
			MinWidth = 240, -- where the ball area leaves less room
			LeastWidth = 236, -- and where that would still reach into it
			Width = 330,
			-- The boosts and events at the top right (#46, PR #165): as many rows of this size as can
			-- run, under the top row. The card moves below them. Where there is no room for that
			-- (phones), these ScreenGuis step aside while the player stands at the egg.
			EventRows = 3,
			EventWidth = 170,
			EventRowGap = 6,
			YieldingGuis = table.freeze({ "EventHud" }),
		}),
		-- After a request the card waits this long for the prompt to come back, then it closes.
		PinSeconds = 0.4,
		NudgeScale = 1.06, -- the card answers a press that cannot buy
		NudgeSeconds = 0.15,

		Text = table.freeze({
			-- Not "Try again": the answer can still come, and a second request would buy a second egg.
			TimedOut = "No answer yet…",
		}),
	}),

	-- Hatch reveal at the station (concept 7.9: an effect of its own per rarity). Times are in
	-- Config.Eggs.Reveal. Base pixels round the point between picture and card.
	EggReveal = table.freeze({
		-- Until there is a "Fewer Effects" setting (#91). Roblox's own "Reduce motion" also counts.
		FewerEffects = false,
		Size = 340,
		CentreY = 200, -- of Size
		Egg = 92,
		EggY = -6,
		Circle = 92, -- plus a white ring
		CircleY = -42,
		Paw = 0.62,
		Edge = 5, -- white and dark edge round circle and card, in real pixels
		CardWidth = 184,
		CardTop = 5,
		CardPaddingX = 8,
		CardPaddingY = 6,
		Lines = table.freeze({ New = 22, Name = 28, Rarity = 22, Bonus = 24 }), -- heights
		NameSize = 22,
		BonusSize = 19,
		LineIcon = 18,
		LineGap = 5,
		-- The running reveal keeps the server's "New Pet!" pop-up away this long at a time.
		MuteSeconds = 0.3,
		PopScale = 0.6,
		PulseScale = 1.08, -- with fewer effects, instead of the wobble
		-- Soft light behind the cracked egg: many faint circles from the smallest to the largest, so
		-- no single edge shows.
		GlowFrom = 96,
		GlowTo = 214,
		GlowSteps = 14,
		GlowTransparency = 0.93, -- of one circle
		-- The crack: points from left to right, shares of the egg picture.
		Crack = table.freeze({
			table.freeze({ 0.17, 0.47 }),
			table.freeze({ 0.30, 0.40 }),
			table.freeze({ 0.41, 0.51 }),
			table.freeze({ 0.53, 0.39 }),
			table.freeze({ 0.65, 0.52 }),
			table.freeze({ 0.83, 0.42 }),
		}),
		CrackThickness = 4,
		-- Flecks are round snow puffs for Common and stars for the rest. Bars cross the centre, so one
		-- bar is two rays. Banner and Tint mark the two big moments.
		Effects = table.freeze({
			Common = table.freeze({ Flecks = 14, Rings = 0, Bars = 0 }),
			Uncommon = table.freeze({ Flecks = 14, Rings = 1, Bars = 0 }),
			Rare = table.freeze({ Flecks = 18, Rings = 2, Bars = 0 }),
			Epic = table.freeze({ Flecks = 18, Rings = 1, Bars = 5 }),
			Legendary = table.freeze({ Flecks = 24, Rings = 2, Bars = 8, Big = true }),
			Secret = table.freeze({ Flecks = 26, Rings = 2, Bars = 10, Big = true }),
		}) :: { [string]: { Flecks: number, Rings: number, Bars: number, Big: boolean? } },
		FleckOutline = 1, -- finer than other world text, or small stars look black
		FleckSizes = table.freeze({ 12, 16, 20 }),
		FleckInner = 0.46, -- distance from the centre, shares of half the Size
		FleckStep = 0.11,
		FleckSteps = 5,
		FleckArc = 230, -- degrees round the top, so no fleck sticks out under the card
		BurstFrom = 0.55, -- the flecks start at this share of their distance
		RingFrom = 100,
		RingTo = 224,
		RingStep = 52,
		RingThickness = 4,
		RingEnd = 0.6, -- transparency the rings fade to
		BarLength = 300,
		BarWidth = 14,
		BarTransparency = 0.35,
		BarTurn = 8, -- degrees
		Rainbow = table.freeze({
			table.freeze({ 255, 91, 110 }),
			table.freeze({ 255, 184, 77 }),
			table.freeze({ 255, 233, 92 }),
			table.freeze({ 111, 220, 124 }),
			table.freeze({ 108, 196, 255 }),
			table.freeze({ 192, 139, 255 }),
		}),
		-- Card of a Secret pet. White text and the rarity colour keep 4.5:1 on every stop (tested).
		RainbowCard = table.freeze({
			table.freeze({ 80, 30, 44 }),
			table.freeze({ 78, 62, 26 }),
			table.freeze({ 29, 72, 50 }),
			table.freeze({ 30, 60, 98 }),
			table.freeze({ 66, 38, 94 }),
		}),
		-- Soft colour along the four screen edges, never in the middle.
		TintWidth = 95,
		TintTransparency = 0.6,
		TintSeconds = 0.25,
		-- Room the banner takes, to see whether it would meet the pet (the pop-up follows its text).
		BannerWidth = 250,
		BannerHeight = 48,
	}),

	-- Find markers (#40, #197, #232; concept 7.7, 8.5, ADR 0026). Models, stud sizes, distances and
	-- the plate's proportions are in Config.Finds.Visual.
	FindMarker = table.freeze({
		-- The plate over a find in the world, base pixels: the same size at every distance.
		Plate = table.freeze({
			Height = 18, -- inside the rarity line and the dark edge
			StarSize = 14, -- 12 px on the smallest phones, the floor for captions
			Crown = 15,
			Gap = 2, -- to a token
		}),
		-- What stands for a find without a model: a dark edge, a white ring, the disc and a neutral
		-- shape. Shares of the token's diameter, so a small token does not drown in its edge.
		Token = table.freeze({
			Pixels = 6, -- on top of its studs, so it stays a coloured dot at the last stud
			Ring = 0.88,
			Disc = 0.72,
			Gem = 0.3, -- side of the shape
		}),
		InBall = table.freeze({
			MaxShare = 0.16, -- of the ball's diameter, with the edge
			-- Share of the token it stands out of the snow. At 3 studs that is 1 stud; the character
			-- holds the ball at 1.5.
			Lift = 0.33,
			Disc = 0.8, -- of the token; no white ring here, it would be about 1 px
			-- Height of a plate. Its proportions are those of the plates in the world and its own dark
			-- colour is the edge. The stars carry the rarity colour; a line would be under 1 px.
			Plate = 0.5, -- of a model's size
			TokenPlate = 0.65, -- of the token, which is about 0.73 of a model's size
			Overlap = 0.12, -- of the token, under its plate
			-- The crown is gold for everyone, so its plate is in the rarity colour, with a dark face.
			CrownFace = 0.72, -- of the plate; the rest is the rim
			Crown = 0.64, -- of the plate
		}),
	}),
}

return table.freeze(PetUi)
