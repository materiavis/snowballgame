--!strict
-- Look of the pop-ups (concept 7.7, 7.9, 10.2; ADR 0020 "Pop-ups"): one panel for every kind, a
-- banner for a Legendary or Secret moment. Which texts exist, their size limits, the normal time
-- and the queue length are in Config.Ui (PopupTexts, Popup). Pure data. Colours are keys of
-- Config.Ui.Colours, icons of Config.Images, pixels are base pixels, seconds are seconds.

local function kind(icon: string, text: string, stroke: string)
	return table.freeze({ Icon = icon, Text = text, Stroke = stroke })
end

local PopupUi = {
	-- Icon, text colour and stroke per kind. Waiting turns its icon.
	Kinds = table.freeze({
		Info = kind("Info", "Text", "Snow"),
		Success = kind("Check", "Success", "Snow"),
		Gain = kind("Coins", "Coins", "Snow"),
		Waiting = kind("Waiting", "Text", "Snow"),
		Cooldown = kind("Clock", "Text", "Snow"),
		Warning = kind("Warning", "Warning", "Warning"), -- the player can change it
		Failed = kind("Warning", "Warning", "Warning"), -- something did not work, as in MessageLine
	}),

	-- What a Config.Ui.PopupTexts key looks like: its kind, and an icon that fits the text better.
	-- SecondColour puts the part after the double space on its own line in that colour. A key that
	-- is not listed is Info. A find's pop-up takes its rarity from Config.Finds.
	Keys = table.freeze({
		PopupTestNumber = table.freeze({ Kind = "Gain" }),
		PromptTriggered = table.freeze({ Kind = "Success" }),
		PlaceholderButton = table.freeze({ Kind = "Info", Icon = "Lock" }),
		PetHatched = table.freeze({ Kind = "Success", Icon = "Pets" }),
		PetInventoryFull = table.freeze({ Kind = "Warning" }),
		BarrierNeedMore = table.freeze({ Kind = "Warning", Icon = "Coins" }),
		ZoneUnlocked = table.freeze({ Kind = "Success", Icon = "Unlock" }),
		ZoneTeleportWait = table.freeze({ Kind = "Cooldown" }),
		ZoneTeleportFailed = table.freeze({ Kind = "Failed" }),
		FindNewTitle = table.freeze({ Kind = "Success", Icon = "Crown" }),
		GroupChestOpened = table.freeze({ Kind = "Gain", SecondColour = "SnowCoins" }),
		GroupChestAlreadyOpened = table.freeze({ Kind = "Info", Icon = "Check" }),
		GroupChestJoinGroup = table.freeze({ Kind = "Info", Icon = "Player" }),
		GroupChestNoGroup = table.freeze({ Kind = "Info", Icon = "Lock" }),
		GroupChestTryLater = table.freeze({ Kind = "Cooldown" }),
		GroupChestNotReady = table.freeze({ Kind = "Waiting" }),
	}) :: { [string]: { Kind: string, Icon: string?, SecondColour: string? } },

	-- Rarities with a banner instead of the dark panel. Fill runs left to right,
	-- or top to bottom with Rotation 90; its text, stars
	-- and name are white or the rarity colour (Config.Rarity), 4.5:1 on every stop (tested).
	-- Every other rarity keeps the panel and gets a stroke in its colour.
	Banners = table.freeze({
		Legendary = table.freeze({
			-- Brand red, darker towards the bottom: lighter would cost the gold its contrast.
			Fill = table.freeze({ table.freeze({ 151, 0, 7 }), table.freeze({ 118, 0, 5 }) }),
			Rotation = 90,
			RarityText = true,
		}),
		Secret = table.freeze({
			Fill = table.freeze({
				table.freeze({ 138, 36, 56 }),
				table.freeze({ 122, 90, 18 }),
				table.freeze({ 31, 107, 64 }),
				table.freeze({ 31, 84, 144 }),
				table.freeze({ 91, 47, 140 }),
			}),
			Rotation = 0,
			RarityText = false,
		}),
	}) :: { [string]: { Fill: { { number } }, Rotation: number, RarityText: boolean } },
	BannerSeconds = 2.5,
	-- Shown instead of the rarity's own symbol where that is an emoji (Config.Rarity).
	SymbolIcons = table.freeze({ Secret = "Crown" }) :: { [string]: string },

	-- The pop-up follows its text. All base pixels.
	Shape = table.freeze({
		PaddingLeft = 10,
		PaddingRight = 16,
		PaddingY = 5,
		IconSize = 28,
		IconGap = 8,
		MinHeight = 40, -- one line
		Corner = 20,
		Shadow = 4, -- how far the dark edge shows under the panel
		HeadSize = 24, -- text size of the rarity name
		HeadIcon = 30,
		DetailSize = 20, -- text size under it, e.g. the name of a find
		BannerMinHeight = 48,
		RarityHeight = 66, -- rarity name and a text under it, both at full size
		SymbolShare = 0.44, -- of the row for the stars, so stars and name shrink alike
	}),
	ShadowTransparency = 0.45,
	LineHeight = 1.21, -- of the display font, in text sizes

	-- It slides down by Slide pixels while it fades in, and back up while it fades out.
	Motion = table.freeze({ In = 0.18, Out = 0.15, Slide = 10 }),

	-- The ScreenGui of a message in a Place without a HUD (Arena).
	FallbackGuiName = "PopupHud",
}

return table.freeze(PopupUi)
