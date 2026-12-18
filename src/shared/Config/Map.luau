--!strict
-- Map contract names used by code (ADR 0009 "Where the names live in code"). Pure data.
-- Names, not design values: no price, odds or zone name lives in the map. Created by the first
-- feature that binds a map station (#36, the upgrade stand); #38-#41 add their tags here.

local Map = {
	-- Code binds only to tagged instances below Workspace[FolderName].
	FolderName = "Map",
	-- Number attribute on a zone area root (a direct child of Workspace.Map).
	ZoneIndexAttribute = "ZoneIndex",
	-- Optional Attachment inside a station that marks where its label goes.
	LabelAnchorName = "LabelAnchor",
	-- Enum.ModelStreamingMode name every station Model must use.
	StationStreamingMode = "Atomic",

	Tags = table.freeze({
		UpgradeStand = "UpgradeStand",
		-- Zones and barriers (#39, ADR 0009, ADR 0014).
		ZoneStart = "ZoneStart",
		-- Lobby (ADR 0009 "Lobby (7.1)", bound by #37, ADR 0015).
		LobbySpawn = "LobbySpawn",
		Portal = "Portal",
		GroupChest = "GroupChest",
		NewsBoard = "NewsBoard",
		VipCorner = "VipCorner",
		-- Scale sell area (#38, ADR 0012): a BasePart in a zone area. A ball that touches it is sold.
		ScalePlate = "ScalePlate",
		-- Egg station and barrier (ADR 0009). Bound by #41 and #39; until then only the
		-- onboarding hints (#42, ADR 0017) read them, read-only.
		EggStation = "EggStation",
		Barrier = "Barrier",
		-- Find point (#40, ADR 0009, ADR 0016): an anchor in a zone area where finds lie.
		FindPoint = "FindPoint",
	}),

	-- The prompt the server puts on an egg station's PrimaryPart (Prompts preset "EggStation").
	-- The server writes the egg number and whether it is on sale on the prompt, so the client
	-- shows only stations the server bound (ADR 0009 "The client never validates").
	EggStation = table.freeze({
		PromptName = "EggStationPrompt",
		PromptTag = "EggStationPrompt",
		EggAttribute = "EggIndex", -- number
		OpenAttribute = "EggOpen", -- bool: false = "Coming soon", the prompt is disabled
	}),

	-- Portal station attributes (ADR 0009). PortalMode is set by builders; PlayerCount and
	-- PlayerCountAt are written by the server on every bound portal (PlayerCountAt: Unix time of
	-- the last refresh, the diagnostic of ADR 0015).
	PortalModeAttribute = "PortalMode",
	PortalModes = table.freeze({ "Singleplayer", "Multiplayer" }),
	PlayerCountAttribute = "PlayerCount",
	PlayerCountAtAttribute = "PlayerCountAt",

	-- The prompt the server puts on an upgrade stand's PrimaryPart. The client opens the Upgrades
	-- window when a prompt with PromptTag triggers. Spielraum (concept 7.8: look of the stand).
	UpgradeStand = table.freeze({
		PromptName = "UpgradeStandPrompt",
		PromptTag = "UpgradeStandPrompt",
		MaxActivationDistance = 10, -- studs
		HoldDuration = 0, -- seconds
		KeyboardKeyCode = "E", -- Enum.KeyCode name
		GamepadKeyCode = "ButtonX", -- Enum.KeyCode name
		-- false like Config.Ui.Prompts.Default (#202): the prompt sits on the low PrimaryPart and
		-- the stand's own roof and counter block the line from the fixed camera.
		RequiresLineOfSight = false,
	}),

	-- Barrier stations (#39, ADR 0014). The server writes the attributes on every bound barrier
	-- Model (builders never set them): the zone it ends and whether it can open in this Place
	-- (map and Config.Zones.HighestOpenZone). The client shows labels and prompts only for
	-- barriers with these attributes. ClosedReasonAttribute is Studio-only diagnostics.
	Barrier = table.freeze({
		ZoneAttribute = "BarrierZone",
		CanOpenAttribute = "BarrierCanOpen",
		ClosedReasonAttribute = "BarrierClosedReason",
		-- Tag of the client-made prompt, so the walk-in and the prompt share one path.
		PromptTag = "BarrierPrompt",
		-- A client puts the parts of a barrier it has unlocked into this group locally, so its
		-- own character and ball pass and everybody else's view is unchanged (collision group
		-- changes do not replicate). The server registers it next to the ball groups.
		OpenCollisionGroup = "OpenBarrier",
		OpenCollisionRules = table.freeze({
			table.freeze({ "OpenBarrier", "OwnCharacter", false }),
			table.freeze({ "OpenBarrier", "OwnBall", false }),
			table.freeze({ "OpenBarrier", "Balls", true }),
			table.freeze({ "OpenBarrier", "OtherCharacters", true }),
			table.freeze({ "OpenBarrier", "Default", true }),
		}),
	}),

	-- Which zone area a character stands in (ZoneService, ADR 0014). Technical, not design values.
	ZoneAreas = table.freeze({
		CheckInterval = 0.25, -- seconds between server checks per player
		-- An area's box is the box around its parts; a character counts as inside when it is
		-- within this many studs above or below it (the floor is thin, the root stands above it).
		VerticalMargin = 30,
		-- After the server returned a player to a zone start, the old position may still arrive
		-- for a moment; checks pause this many seconds.
		ReturnGrace = 1,
		-- The character's root is placed this many studs above a ZoneStart anchor.
		StartHeight = 3,
		-- Longest wait for the area around a teleport target to stream in for the player (s).
		StreamTimeout = 5,
	}),

	-- Studio-only test zones (ZoneTestGeometry, ADR 0014): areas ZoneTest01..ZoneTest06 in a row
	-- along +X beyond the +X edge of the Placeholder ground, so falling off the side is a real
	-- fall into the void. Test fixtures, not design values.
	ZoneTest = table.freeze({
		AreaPrefix = "ZoneTest",
		Count = 6,
		Origin = table.freeze({ 1100, 0, 0 }), -- start edge of zone 1, top of the floor
		Length = 120, -- studs along +X per zone
		Width = 80,
		FloorThickness = 2,
		StartInset = 12, -- ZoneStart distance from the start edge of its zone
		BarrierThickness = 2,
		BarrierHeight = 16,
		BarrierTransparency = 0.5,
		LabelHeight = 3, -- LabelAnchor above the top of the gate
	}),

	-- Studio-only test geometry for the stand (UpgradeStandTestGeometry, ADR 0010): how far in
	-- front of the target character the test stand stands, and its part size. Not design values.
	StandTest = table.freeze({
		Distance = 12, -- studs
		PartSize = table.freeze({ 4, 4, 4 }), -- studs
		Spacing = 8, -- studs between the test stands
	}),

	-- Village square floor (kit set deco01, #193): look-only, untagged, not queryable. Recognised
	-- by its kit template name (shared/SquareFloor, ADR 0024): no track and no snow dust on it
	-- (#236, owner decision on #246), and the ball neither grows nor shrinks on it (#246). Names,
	-- plus one geometric tolerance.
	SquareFloor = table.freeze({
		TemplatePrefix = "SquareFloor_", -- the template SquareFloor_1 and its placed copies
		FootName = "Foot", -- the template's base box; its width is the plate's diameter
		HeightMargin = 1, -- studs a contact point may lie below or above the plate and count
		-- What the server's ground check calls a contact point on the plate (#246): not a surface
		-- tag, so it has no growth multiplier and marks no track cell (ADR 0024).
		Surface = "SquareFloor",
	}),

	-- Studio-only test geometry of the track (BallTrailTestGeometry, ADR 0024): a row of flat
	-- patches along -Z from Origin on the open Placeholder ground, then a stand-in of the square
	-- floor; the target is moved to Origin. Simulator code never switches collision off (ADR
	-- 0002), so the patches are sunk into the ground like the zone builder's deep snow patches and
	-- stick out only PatchRise studs. The stand-in's Foot lies FloorSink below the ground top: a
	-- colliding part is hit by rays whatever its CanQuery (a Roblox rule), so a Foot above the
	-- ground turned the server's Surface to None (round 2, F5), unlike the kit's non-colliding
	-- plate. Its look is a disc adornment DiscRise above the ground, which no ray hits.
	-- Test fixtures, not design values.
	TrailTest = table.freeze({
		FolderName = "BallTrailTest",
		-- Start of the row on the Placeholder's Snow ground (2048 × 2048, top y 0): x 200 is clear
		-- of its fixtures (x -60..60) and of the recovery test geometry (x -320..-50).
		Origin = table.freeze({ 200, 0, 300 }),
		StreamTimeout = 5, -- seconds RequestStreamAroundAsync may take before the move
		Start = 10, -- studs from Origin to the first patch, along -Z
		PatchWidth = 16,
		PatchLength = 24,
		PatchGap = 12, -- plain snow between two patches
		PatchThickness = 0.2,
		PatchRise = 0.05, -- top above the ground, as the deep snow patches of Zone01.plan.json
		-- Surface tag and Enum.Material name of each patch, in walking order.
		Patches = table.freeze({
			table.freeze({ Tag = "Ice", Material = "Ice" }),
			table.freeze({ Tag = "Grass", Material = "Grass" }),
			table.freeze({ Tag = "DeepSnow", Material = "Snow" }),
		}),
		FloorName = "SquareFloor_1_Test", -- matches SquareFloor.TemplatePrefix
		FloorDiameter = 74, -- zone 1 places the floor at scale 0.74 (#243)
		FloorThickness = 0.148,
		FloorSink = 0.02, -- the Foot's top below the ground top: rays hit the snow first
		DiscRise = 0.02, -- the disc's top above the ground top (an adornment, never hit)
		FloorColorRGB = table.freeze({ 150, 150, 155 }),
	}),
}

return table.freeze(Map)
