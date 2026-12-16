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

	-- Egg station label (#41, ADR 0013): a BillboardGui at the station's LabelAnchor (or above its
	-- PrimaryPart) with the price and the chances of every pet (concept 7.9, 8.5: chances always
	-- visible before the purchase). Sizes in studs, so the label belongs to the station.
	EggStationLabel = table.freeze({
		SizeStuds = table.freeze({ 9, 8 }),
		-- Above the PrimaryPart when the station has no LabelAnchor.
		OffsetStuds = table.freeze({ 0, 6, 0 }),
		MaxDistance = 80,
		-- Lines: title, price, one per pet, the message line.
		TitleTextSize = 28,
		LineTextSize = 22,
		-- How long "Need … more" stays after a tap without enough coins.
		MissingMessageSeconds = 2,
	}),
}

return table.freeze(PetUi)
