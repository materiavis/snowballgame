--!strict
-- Lobby, portals and leaderboards (concept 7.1, 7.2). Startwerte. Seconds unless noted.
-- The group chest rewards and the group id are in Config/Economy, the VIP pass in
-- Config/Monetization, the map tag names in Config/Map (ADR 0009, ADR 0015).

local Lobby = {
	PortalCountdown = 3, -- walking out cancels
	PortalPlayerCountRefresh = 30, -- at most this long between player count updates

	-- How often the server checks which portal each character stands in (ADR 0015). The
	-- countdown ends at most this much after PortalCountdown. Technical, not a design value.
	PortalCheckInterval = 0.1,
	-- Portal modes that are visible but closed: no countdown, no teleport. Vertical Slice
	-- (owner decision 2026-11-10); #91 removes Multiplayer together with the mode window code.
	ClosedPortalModes = { Multiplayer = true },

	-- Group chest (7.1). Reach is the prompt distance (Config.Ui.Prompts.GroupChest) plus this
	-- slack, because the server sees the character a little later than the client.
	GroupChestReachSlack = 4, -- studs
	-- One open per player at most this often; a double tap is one open (concept 6.5).
	GroupChestCooldown = 1,
	-- A "not a member" answer is asked again after this long, so a player who joins the group
	-- during the session can open the chest without rejoining. A "member" answer is kept.
	GroupMembershipRecheck = 10,

	-- VIP corner (7.1, 9.2): non-VIP characters inside a VipCorner volume are moved out (ADR 0015).
	VipCheckInterval = 0.25,
	VipPushOutMargin = 3, -- studs outside the volume
	-- A "does not own the pass" answer is asked again after this long (a purchase mid-session).
	VipOwnershipRecheck = 30,

	-- News board (7.1): the last update and a countdown to the next. Humans fill these in with
	-- each update. NextUpdateAt is a Unix time in seconds (UTC); 0 means no date yet, and the
	-- board then says the next update is coming soon instead of counting down.
	News = {
		LastUpdate = "First Snow",
		NextUpdateAt = 0,
	},

	-- Leaderboards (7.2): entries, refresh and the automatic Server/Global switch in the Arena.
	LeaderboardEntries = 50, -- Global shows the top 50 (Spielraum)
	LeaderboardRefresh = 300, -- every board refreshes at least every 5 minutes
	ArenaBoardSwitch = 10,
	DefaultBoardFilter = "Global",

	-- Players per server (7.2, decision 15.10.).
	LobbyMaxPlayers = 20,
	SimulatorPlayers = 10,

	-- Look of the portal boards, the countdown, the news board and the first-join arrow (Spielraum
	-- 7.1: portal effects, shape of the arrow, size of the boards; ADR 0027). Studs unless noted,
	-- colours RGB 0-255 or keys of Config.Ui.Colours.
	Display = {
		-- Board above each portal, a BillboardGui. It stands on a point BottomOffset above the
		-- portal's LabelAnchor, or above OffsetStuds over the top of its PrimaryPart.
		Board = table.freeze({
			WidthStuds = 15.4,
			HeightStuds = 6.1,
			OffsetStuds = 2,
			BottomOffset = -1.5,
			MaxDistance = 250,
			-- The board scales with the world. Nearer than this it stops growing, and farther away it
			-- shrinks only until a stud is StudPixels on the screen, as the barrier sign does: its text
			-- then has 14 px. So a large screen does not show a large board from far away.
			DistanceLowerLimit = 25,
			StudPixels = 7.8,
			-- A board of a locked or closed portal shows up to this many times the distance from which
			-- boards keep their size. Two boards 28 studs apart touch at 28 / WidthStuds = 1.82 times.
			ShutReach = 1.8,
			-- Up to this many times its own reach a board counts in the check, so one that comes nearer is
			-- judged before it shows.
			CountReach = 1.1,
			-- Boards that would touch (BoardSight): studs of air round each, the air a hidden one needs
			-- to come back, how much nearer it has to be than an equal one, and seconds between checks.
			Air = 0.4,
			AirBack = 0.9,
			KeepOrder = 1.1,
			CheckSeconds = 0.1,

			Outline = 0.14, -- dark edge, then the snow edge, then the face
			Border = 0.28,
			Corner = 1.2,
			BandHeight = 2.7, -- the coloured band with the mode's name; the line takes the rest
			TitleSize = 1.95, -- text sizes
			LineSize = 1.8,
			PaddingX = 0.2,
			Icon = 1.9,
			IconGap = 0.25,
			LockedTitleWidth = 11.2, -- room for the mode beside the lock, with air to the border
			WordGap = 0.45, -- between the number and "playing"
			CountWidth = 5.1, -- the most the number takes: "99.9K" at full size
			MoveFrom = 0.15, -- smaller shifts are the font stepping in whole pixels: ignored
			BandBottom = 0.82, -- the band gets this much darker towards its lower edge
			Bands = table.freeze({ Singleplayer = "ProgressFill", Multiplayer = "Primary", Shut = "Secondary" }),
			Playing = "playing",
		}),

		-- Countdown ring. Where it stands follows from Layout (CountdownPlace): above the ball zone,
		-- or right of it where the HUD needs that place. Base pixels and shares of the ring's size.
		Countdown = table.freeze({
			Size = 120,
			MinSize = 90, -- three quarters; a place with less room than this is passed over
			LeastSize = 60, -- only where no place has room for MinSize
			NumberSize = 62,
			NumberHeight = 0.64,
			Ring = 0.77, -- inner diameter of the moving ring
			RingWidth = 0.09,
		}),

		-- News board, a SurfaceGui of CanvasHeight pixels whatever the board's real height, so the
		-- text grows with the board. All values are those pixels.
		NewsBoard = table.freeze({
			CanvasHeight = 288,
			Frame = 6, -- wooden edge, then the snow edge, then the face
			Border = 9,
			Corner = 17,
			Header = 50,
			PaddingX = 17,
			PaddingY = 8,
			TitleSize = 40, -- text sizes
			CaptionSize = 36,
			ValueSize = 47,
			LineOverlap = 7, -- caption and value: their boxes are higher than their letters
			FrameRGB = table.freeze({ 107, 74, 53 }),
			Text = table.freeze({
				LatestUpdate = "Latest update",
				NextUpdate = "Next update",
				ComingSoon = "Coming soon",
			}),
		}),
		-- Line height of the fonts in text sizes, so no letter is cut (Display, Regular and Bold).
		DisplayLine = 1.21,
		TextLine = 1.26,

		SingleplayerRGB = { 70, 150, 255 }, -- portals of the test layout
		MultiplayerRGB = { 230, 60, 60 },
		ArrowRGB = { 255, 220, 70 },
		ArrowSpacing = 6, -- studs between two chevrons
		ArrowSize = { 3, 0.2, 0.6 }, -- studs: length, thickness, width of one chevron arm
		ArrowHeight = 0.15, -- studs above the spawn's top surface
		ArrowStartGap = 5, -- studs kept free around the spawn point and the portal
		ArrowPulseSeconds = 1.2, -- the chevrons and the portal rim pulse with this period
	},

	-- Studio-only test layout (LobbyTestGeometry, ADR 0015). Positions are in the spawn's frame:
	-- x right, y up, -z ahead (where the spawn looks). Not design values; the real Plaza is
	-- human-built (world/lobby/Plaza.rbxmx) and needs the same AC1 camera check.
	Test = {
		Origin = { 0, 0, 0 }, -- world position of the spawn's foot
		FloorSize = { 200, 2, 200 },
		SpawnSize = { 6, 1, 6 },
		PortalOffsetX = 14, -- Singleplayer at -x (left), Multiplayer at +x (right)
		PortalDistance = 45,
		PortalSize = { 10, 10, 4 }, -- the walk-in volume
		PortalRingDiameter = 12,
		ChestOffset = { -30, 0, -15 },
		ChestSize = { 5, 4, 4 },
		NewsOffset = { 30, 0, -15 },
		NewsSize = { 10, 6, 1 },
		VipOffset = { 45, 0, -45 },
		VipSize = { 16, 10, 16 },
		-- The fake Simulator server of LobbyStudioSimulatorPlayers.
		SimulatorJobId = "studio-simulator",
	},
}

for _, key in { "ClosedPortalModes", "News", "Display", "Test" } do
	local section = (Lobby :: any)[key]
	for _, value in section do
		if type(value) == "table" and not table.isfrozen(value) then
			table.freeze(value)
		end
	end
	table.freeze(section)
end

return table.freeze(Lobby)
