--!strict
-- HUD and window tuning (concept 3.2, 10.2, 10.3; ADR 0008). Pure data, so the layout math in
-- src/client/Ui can be tested headless with these exact values.
-- Fixed by the concept: buttons at least 44 px, windows at most two thirds of the screen on
-- phones, nothing over the joystick or the ball, close via X / menu key / B, Upgrades on U or
-- D-pad right (7.8). Everything else here is Spielraum (sizes, colours, fonts, texts).
-- Pixels are ScreenGui pixels (points on phones). Colours are RGB 0-255 and fonts are
-- Enum.Font names, because Color3 and Enum do not exist outside Roblox.

local Ui = {
	-- Concept 3.2 / 10.2: the hard floor for every button, after any scaling.
	MinTouchTarget = 44,
	-- Concept 10.2: a window never exceeds this share of the screen width or height.
	WindowMaxFraction = 2 / 3,

	-- A "phone" is a touch screen whose short side is below this. iPhone SE landscape is about
	-- 667 x 375 points, large phones about 932 x 430, the smallest iPad about 1024 x 744.
	PhoneMaxShortSide = 500,

	-- Sizes below are for a short side of ScaleReferenceShortSide and scale with the screen,
	-- clamped to [MinScale, MaxScale]. MinTouchTarget is applied after scaling.
	ScaleReferenceShortSide = 400,
	MinScale = 0.85,
	MaxScale = 1.25,

	Margin = 10, -- screen edge to HUD
	Gap = 8, -- between HUD elements
	ButtonBase = 52, -- square button side and HUD row height before the 44 px floor
	CornerRadius = 12,
	StrokeThickness = 2,

	Hud = {
		CoinsWidth = 168, -- "999.9Qa" beside the icon at 18 px or more
		GainWidth = 90, -- "+3.4K" right of Coins, less where there is less room
		GainMinWidth = 40, -- with less room than this there is no "+X"
		-- Ball size panel: caption and value, the bar under them. Between these widths it makes room
		-- for what stands left of it, else it goes into the second row (narrow portrait screens).
		BallSizeWidth = 172,
		BallSizeMinWidth = 150,
		BallPanel = table.freeze({ PaddingX = 8, Top = 3, Value = 30, Bar = 19, Bottom = 8, CaptionShare = 0.4 }),
		ZoneNameHeight = 22, -- hangs from the ball size panel
		ZoneNameInset = 10,
		-- Where only one row of menu buttons fits above the joystick (568 x 262), this many stand in
		-- it and the next one beside Coins. That leaves the pop-up the middle.
		MenuRowMax = 3,
		-- The load hint: top row, right of the ball size in the Simulator, centred in the Lobby.
		HintWidth = 300,
		-- Room kept for features that do not exist yet (Layout.hud, `reserved`): event and boost rows
		-- top right, in the place #46 uses, and the Rebirth button at the bottom centre.
		Reserved = table.freeze({ EventWidth = 170, EventRowGap = 6, EventRows = 3, RebirthWidth = 220 }),
		-- Caption ("Coins") share of a HUD panel's height; the value takes the rest.
		CaptionFraction = 0.35,
	},

	-- Left-edge menu buttons (concept 10.2, #90), top to bottom. A button other than Upgrades is
	-- hidden until its feature registers it (owner decision 2026-11-16): Pets with #41, Zonen-
	-- Teleport with #39, Lobby with the Travel follow-up. Each id has a Text entry (label) and a
	-- Keybinds entry. When the column would reach the joystick, the buttons wrap into columns.
	LeftButtons = { "Upgrades", "Pets", "ZoneTeleport", "Lobby" },

	-- Short centre pop-ups (concept 10.2, #90). A pop-up shows for DurationSeconds; pop-ups that
	-- arrive meanwhile wait, at most MaxQueued of them (the oldest waiting one is dropped).
	-- The most a pop-up may take; it is as large as its text (ADR 0020). Less (down to the minimums)
	-- beside the joystick, the HUD or a window. Height: two lines, or three at the 14 px floor.
	Popup = {
		Width = 420,
		Height = 72,
		LineHeight = 40, -- a pop-up with one line (PopupUi.Shape.MinHeight)
		MinWidth = 90,
		MinHeight = 28,
		DurationSeconds = 1.5,
		MaxQueued = 3,
		-- How many numbers a pop-up may carry and how large they may be: Config.Net.Popup.
	},
	-- Text keys (in Text) the server may send in a pop-up. Features add theirs here ("MAX!",
	-- "+3.4K" and "New Pet!" come with #109, #38 and #41). {1} and {2} are numbers, formatted
	-- with NumberFormat.number (K, M, B ...).
	PopupTexts = {
		"PopupTest",
		"PopupTestNumber",
		"PromptTriggered",
		"PlaceholderButton",
		-- Pets and eggs (#41).
		"PetHatched",
		"PetInventoryFull",
		-- Zones and barriers (#39, ADR 0014).
		"BarrierNeedMore",
		"ZoneUnlocked",
		"ZoneTeleportWait",
		"ZoneTeleportFailed",
		-- Finds (#40, ADR 0016): very rare finds and the secret find's title.
		"FindRockCrystal",
		"FindGoldenCowbell",
		"FindYetiFootprint",
		"FindNewTitle",
		-- Group chest (#37, ADR 0015).
		"GroupChestOpened",
		"GroupChestAlreadyOpened",
		"GroupChestJoinGroup",
		"GroupChestNoGroup",
		"GroupChestTryLater",
		"GroupChestNotReady",
	},

	-- ProximityPrompt presets for Prompts.create (#90). Roblox's default prompt style shows the
	-- key of the last used device by itself (concept 3.2 glossary). A preset overrides Default.
	-- ActionText and ObjectText are keys in Text; key codes are Enum.KeyCode names. Spielraum:
	-- features add their presets (#37, #38, #39, #41).
	Prompts = {
		Default = table.freeze({
			KeyboardKeyCode = "E",
			GamepadKeyCode = "ButtonX",
			HoldDuration = 0, -- seconds
			MaxActivationDistance = 10, -- studs
			RequiresLineOfSight = false,
		}),
		-- Studio-only placeholder prompt (HudTestPrompt, ADR 0008 "Studio switches").
		Placeholder = table.freeze({
			ActionText = "PromptTestAction",
			ObjectText = "PromptTestObject",
		}),
		-- Egg station (#41, ADR 0013): E / tap hatches one egg (concept 7.9 "Schlüpfen").
		EggStation = table.freeze({
			ActionText = "EggStationAction",
			ObjectText = "EggStationObject",
		}),
		-- Barrier (#39, ADR 0014): the client puts it on a barrier this player can buy; it opens
		-- the same unlock window (or missing amount) as walking into the barrier.
		Barrier = table.freeze({
			ActionText = "BarrierPromptAction",
			ObjectText = "BarrierPromptObject",
		}),
		-- Lobby group chest (#37, ADR 0015). The server checks the reach again on trigger.
		GroupChest = table.freeze({
			ActionText = "GroupChestAction",
			ObjectText = "GroupChestObject",
		}),
	},

	-- Studio-only test geometry (HudTestPrompt): the placeholder part stands this far in front of
	-- and above the first SpawnLocation (studs, in the spawn's frame). Not design values.
	StudioTest = {
		PromptOffset = table.freeze({ 0, 2, -10 }),
		PromptPartSize = table.freeze({ 2, 2, 2 }),
	},

	Window = {
		MaxWidth = 520,
		MaxHeight = 420,
		-- If avoiding the ball would make a phone window narrower than this, the window keeps
		-- this width and may overlap the ball area (ADR 0008 open question).
		MinWidth = 200,
		MinHeight = 160,
		Padding = 12,
	},

	-- Areas that HUD and windows keep clear on touch screens (concept 10.2). Each side is
	-- max(fraction of the screen, minimum px). They approximate Roblox's default touch
	-- controls and the third-person ball; the playtest on a small phone checks them.
	ClearZones = {
		-- Bottom-left, where the dynamic thumbstick appears.
		Joystick = table.freeze({ WidthFraction = 0.4, HeightFraction = 0.5, MinWidth = 200, MinHeight = 130 }),
		-- Bottom-right, Roblox's jump button. Not named by the concept; kept clear so an open
		-- window does not block jumping.
		Jump = table.freeze({ SizeFraction = 0.3, MinSize = 110 }),
		-- Around the screen centre, where the third-person camera shows the ball.
		Ball = table.freeze({ CentreX = 0.5, CentreY = 0.5, WidthFraction = 0.2, HeightFraction = 0.3 }),
	},

	TextSize = {
		Caption = 14,
		Value = 24,
		KeyValue = 22, -- prices: 19 px at the smallest scale (floor 18)
		Button = 20,
		Title = 24,
		Body = 18,
		Hint = 16,
		Popup = 22,
	},

	-- Enum.Font names. Display is for titles, numbers and the buttons of the component set;
	-- Regular and Bold are the readable pair for everything else (ADR 0020).
	Fonts = {
		Regular = "BuilderSansMedium",
		Bold = "BuilderSansBold",
		Display = "FredokaOne",
	},

	-- Theme colours (concept section 11). One meaning
	-- has one colour, and never colour alone. tests/client/Ui/Theme.spec checks the contrast of
	-- every text and surface pair, panels also over white snow.
	Colours = {
		Brand = table.freeze({ 151, 0, 7 }),
		-- Primary action: a lighter step of the brand red, so the button gradient ends near it.
		Primary = table.freeze({ 184, 20, 28 }),
		Secondary = table.freeze({ 74, 82, 102 }), -- every other button
		Confirm = table.freeze({ 27, 127, 58 }), -- yes, on, full
		Surface = table.freeze({ 43, 48, 59 }),
		SurfaceRaised = table.freeze({ 60, 67, 82 }),
		Outline = table.freeze({ 26, 29, 37 }), -- stroke round panels and buttons
		Edge = table.freeze({ 86, 96, 118 }), -- quiet stroke on cards
		ScrollThumb = table.freeze({ 138, 149, 171 }), -- 3:1 on windows, cards and its rail
		Snow = table.freeze({ 255, 255, 255 }),
		Ice = table.freeze({ 213, 230, 243 }), -- the shaded side of snow
		Text = table.freeze({ 255, 255, 255 }),
		TextMuted = table.freeze({ 201, 209, 222 }),
		TextDark = table.freeze({ 26, 29, 37 }), -- on Snow
		Coins = table.freeze({ 255, 210, 60 }),
		SnowCoins = table.freeze({ 155, 225, 255 }),
		Success = table.freeze({ 123, 228, 149 }),
		Warning = table.freeze({ 255, 184, 77 }), -- missing amount, full
		Error = table.freeze({ 255, 168, 163 }), -- rejected, failed
		Select = table.freeze({ 155, 225, 255 }), -- selected, gamepad selection
		-- The ball-size caption while the ball is at MAX (same yellow as the MAX arrow, 7.4).
		Max = table.freeze({ 255, 210, 60 }),
		-- Progress bar to the zone maximum (#90): track and fill. The bar also carries its value
		-- as text, so the fill colour is never the only cue.
		ProgressTrack = table.freeze({ 26, 29, 37 }),
		ProgressFill = table.freeze({ 43, 111, 184 }),
	},
	PanelTransparency = 0.1,

	-- Enum.KeyCode names. Keyboard and gamepad keys of one window share a list.
	Keybinds = {
		-- Closes the top window. Bound only while a window is open, so B is never taken from
		-- gameplay otherwise.
		CloseTop = table.freeze({ "ButtonB" }),
		Upgrades = table.freeze({
			Toggle = table.freeze({ "U" }), -- opens, or closes when open
			Open = table.freeze({ "DPadRight" }), -- opens; passes through while a GUI is selected
		}),
		-- Left-edge buttons of #90 (owner decision 2026-11-16). Bound only while registered.
		Pets = table.freeze({
			Toggle = table.freeze({ "P" }),
			Open = table.freeze({ "DPadLeft" }),
		}),
		ZoneTeleport = table.freeze({
			Toggle = table.freeze({ "T" }),
			Open = table.freeze({ "DPadUp" }),
		}),
		-- No D-pad: all four directions are taken. Controllers reach it by GUI selection.
		Lobby = table.freeze({
			Toggle = table.freeze({ "L" }),
			Open = table.freeze({}),
		}),
	},
	-- ContextActionService priority (Enum.ContextActionPriority.High), above default gameplay binds.
	ActionPriority = 3000,

	DisplayOrder = {
		Hud = 10,
		-- Pets window (#41): its own ScreenGui, above the HUD so the window covers HUD parts.
		PetsHud = 11,
	},
	ZIndex = {
		Hud = 1,
		Window = 10,
		-- Above the HUD, below windows: a pop-up never hides an open window's buttons.
		Popup = 5,
	},

	-- English source strings; Roblox automatic translation picks up the static ones. Numbers are
	-- separate labels so a translated caption never contains a changing value.
	Text = {
		Coins = "Coins",
		BallSize = "Size",
		Upgrades = "Upgrades",
		-- Left-edge buttons (#90). "Teleport" is the zone teleport (concept: Zonen-Teleport).
		Pets = "Pets",
		ZoneTeleport = "Teleport",
		Lobby = "Lobby",
		-- Lobby HUD (#90).
		SnowCoins = "Snow Coins",
		-- Zone name and zone maximum (#90): shown while the zone or the size is unknown.
		ZoneNamePlaceholder = "–",
		ProgressPlaceholder = "–",
		-- Pop-ups (#90). Test texts for the Studio switches; features add their own.
		PopupTest = "Test popup",
		PopupTestNumber = "+{1}",
		PromptTriggered = "Prompt used!",
		PlaceholderButton = "Coming soon",
		-- Studio placeholder prompt (HudTestPrompt).
		PromptTestAction = "Test",
		PromptTestObject = "Placeholder prompt",
		-- Upgrades window (#36). The values next to them are separate, unlocalised labels.
		UpgradeBuy = "Buy",
		-- Shown briefly when a greyed buy button is tapped; {amount} is the missing price, e.g.
		-- "Need 1.2K more" (owner decision 2026-11-12, like the barrier in 7.6).
		UpgradeNeedMore = "Need {amount} more",
		-- Locked upgrades (Config.Upgrades.Locked, owner decision 2026-11-12).
		UpgradeComingSoon = "Coming soon",
		UpgradeMax = "MAX",
		-- Between the effect now and after the next level.
		UpgradeArrow = " → ",
		-- Upgrade stand prompt (ProximityPrompt texts).
		UpgradeStandAction = "Upgrades",
		UpgradeStandObject = "Upgrade stand",
		-- Shown instead of a balance while the profile is not loaded (owner decision on #35).
		Missing = "–",
		-- The one sentence for "not loaded yet" in windows and on signs.
		StillLoading = "Your progress is still loading…",
		-- Ball size before the server has published one (BallSizeMetres, #34).
		BallSizePlaceholder = "– m",
		-- Interim: replaces the "Size" caption while the ball is at MAX. Where and how long MAX!
		-- shows for good is an open owner question (follow-up issue to #35).
		BallSizeMax = "MAX!",
		LoadFailed = "Progress not loaded. Trying again…",
		-- Pets and eggs (#41, ADR 0013). Templates with {…} are filled into unlocalised labels.
		PetHatched = "New Pet!",
		PetInventoryFull = "Inventory full!",
		EggStationAction = "Hatch",
		EggStationObject = "Egg Station",
		EggPrice = "{price} Coins",
		EggComingSoon = "Coming soon",
		-- Like the upgrade decision of 2026-11-12: the missing price, rounded up ("Need 1.2K more").
		EggNeedMore = "Need {amount} more",
		EggHatching = "Hatching…",
		PetsEquip = "Equip",
		PetsUnequip = "Unequip",
		PetsSlotsFull = "Slots full",
		PetsEmpty = "No pets yet. Hatch an egg at the Egg Station!",
		PetsSlots = "Equipped {used}/{total}",
		PetsMultiplier = "Coins ×{value}",
		PetsCount = "{count}/{size} pets",
		-- A pet's bonus as a multiplier, "×1.1" (concept 7.9 writes it this way).
		PetsBonus = "×{value}",
		-- Zones and barriers (#39, ADR 0014, concept 7.6). {zone}, {price} and {name} are filled
		-- by the client (value labels, AutoLocalize off); {1} in pop-ups by PopupController.
		BarrierLabel = "Zone {zone} · {price}",
		-- A barrier that cannot open in this Place yet (map or Config.Zones.HighestOpenZone).
		BarrierClosed = "Zone {zone} · Coming soon",
		BarrierPromptAction = "Unlock",
		BarrierPromptObject = "Barrier",
		ZoneUnlockTitle = "Unlock zone",
		ZoneUnlockQuestion = "Unlock Zone {zone} for {price}?",
		ZoneUnlockYes = "Yes",
		ZoneUnlockNo = "No",
		ZoneTeleportTitle = "Zone teleport",
		ZoneTeleportRow = "Zone {zone} · {name}",
		-- Pop-ups. BarrierNeedMore is the missing amount, rounded up like a price (ADR 0014).
		BarrierNeedMore = "Need {1} more",
		ZoneUnlocked = "Zone {1} unlocked!",
		ZoneTeleportWait = "Teleport ready in {1} s",
		ZoneTeleportFailed = "Teleport failed",
		-- Finds (#40, concept 7.7 "Sehr seltene Funde lösen eine kurze Einblendung aus"). The
		-- rarity is in words and stars, never colour alone (8.5).
		FindRockCrystal = "★★★★ Epic: Rock Crystal!",
		FindGoldenCowbell = "★★★★★ Legendary: Golden Cowbell!",
		FindYetiFootprint = "👑 Secret: Yeti Footprint!",
		FindNewTitle = "New title: Yeti Tracker",
		-- Lobby portals (#37, ADR 0015). Mode names from the concept's English names appendix.
		-- {count} is the number of players in the mode, formatted with NumberFormat.number.
		PortalSingleplayer = "Singleplayer",
		PortalMultiplayer = "Multiplayer",
		PortalPlayers = "{count} playing",
		PortalClosed = "Coming soon",
		PortalLocked = "Your progress is still loading…",
		PortalTravelling = "Teleporting…",
		-- Group chest prompt and pop-ups (#37). {1} Coins, {2} Snow Coins.
		GroupChestAction = "Open",
		GroupChestObject = "Group chest",
		GroupChestOpened = "+{1} Coins  +{2} Snow Coins",
		GroupChestAlreadyOpened = "Already opened",
		GroupChestJoinGroup = "Join the Materiavis group",
		GroupChestNoGroup = "Opens soon",
		GroupChestTryLater = "Try again in a moment",
		GroupChestNotReady = "Still loading…",
		-- News board (#37). {title} is Config.Lobby.News.LastUpdate, {time} the countdown.
		NewsTitle = "News",
		NewsLastUpdate = "Latest update: {title}",
		NewsNextUpdate = "Next update in {time}",
		NewsNextUpdateSoon = "Next update: coming soon",
		-- VIP corner sign (#37).
		VipCornerSign = "VIP",
	},

	-- DataLoadStatus (ADR 0006) -> key in Text for the load hint. A status not listed shows no
	-- hint. Balances show Text.Missing for every status except "Loaded".
	LoadHints = {
		Failed = "LoadFailed",
	},
}

for _, key in
	{
		"Hud",
		"LeftButtons",
		"Popup",
		"PopupTexts",
		"Prompts",
		"StudioTest",
		"Window",
		"ClearZones",
		"TextSize",
		"Fonts",
		"Colours",
		"Keybinds",
		"DisplayOrder",
		"ZIndex",
		"Text",
		"LoadHints",
	}
do
	table.freeze((Ui :: any)[key])
end

return table.freeze(Ui)
