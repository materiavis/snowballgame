--!strict
-- Visible snowball track and snow dust (concept 7.4, 3.1, 10.3, issue #236, ADR 0024). Display
-- only, on the client. Startwerte: Development tunes them after the playtests (7.4 Spielraum).
-- Colours are owner decisions of 2026-12-16 (#236). Lifetime, cell size and the surface tags
-- of the track are NOT here: they come from Config/Ball (TrackRegrowTime, TrackCellSize,
-- Surfaces), so the visible track can never drift from the logical one.
-- Studs and seconds unless a name says otherwise.

local BallTrail = {
	-- Track (own ball only, owner decision Q1). One piece is a thin client-side Part along the
	-- contact path, in the Workspace folder TrackFolderName. Never on the square floor (#246 AC3).
	TrackFolderName = "BallTrack",
	TrackColorRGB = { 201, 210, 255 }, -- #C9D2FF, snow shadow (owner decision)
	TrackMaterial = "Snow", -- Enum.Material name; the zone ground is Snow too
	TrackTransparency = 0, -- opaque, so the small overlap between pieces shows no darker seam
	-- Width = diameter × TrackWidthPerDiameter, clamped. The maximum stays at or below
	-- Config.Ball.TrackCellSize (asserted on start): the logical track is one 4-stud cell wide
	-- around the contact line, and a wider stripe would show track where the ball still grows.
	TrackWidthPerDiameter = 0.4,
	TrackWidthMin = 0.6,
	TrackWidthMax = 4,
	TrackThickness = 0.05, -- box height
	TrackLift = 0.03, -- studs above the ground along its normal, so the ground does not flicker through
	-- Each piece is longer by this share of its width at both ends together, so no hairline
	-- seam shows between two pieces at a slight bend.
	TrackOverlapPerWidth = 0.1,
	-- A piece ends at a cell change, after TrackPieceMaxLength studs, at a bend of more than
	-- TrackPieceBendDegrees, or when the width changed by more than TrackPieceWidthStep of itself
	-- (the ball grows by ResizeStepFraction steps). Straight walking gives about one piece per cell.
	TrackPieceMaxLength = 8,
	TrackPieceBendDegrees = 8,
	TrackPieceWidthStep = 0.05,
	TrackPieceMinLength = 0.05, -- shorter pieces are kept but not drawn
	-- Hard caps of stored track pieces (visible and still waiting for their cell). Over the cap
	-- the oldest goes first. 16 studs/s for 20 s straight are about 80 pieces.
	TrackMaxPieces = 240,
	TrackMaxPiecesReduced = 80,
	-- A sample that moved faster than this is a server move (respawn, recovery, teleport), not
	-- rolling: the path breaks there, so no piece crosses the map. Above the fastest hold speed
	-- (HoldMaxSpeedFactor 3 × WalkSpeed 32 with the Walk speed upgrade = 96).
	TrackJumpSpeed = 120,
	TrackJumpMinStuds = 8,

	-- Snow dust (owner decision Q2/Q3): at the ball while it rolls on snow, more with glitter in
	-- deep snow, stopped while it stands; also on other players' balls, but weaker.
	DustColorRGB = { 245, 248, 255 }, -- the ball's snow white (Config.Ball.ColorRGB)
	GlitterColorRGB = { 189, 240, 255 }, -- #BDF0FF, deep-snow glitter (owner decision)
	-- Built-in engine textures (rbxasset://, shipped with the client): no upload, no asset id.
	DustTexture = "rbxasset://textures/particles/smoke_main.dds",
	GlitterTexture = "rbxasset://textures/particles/sparkles_main.dds",
	-- Below this horizontal speed (studs/s, measured over one sample) the ball stands: no dust.
	DustMinSpeed = 2,
	-- Particles per second on snow at WalkSpeed; scaled by speed / WalkSpeed up to
	-- DustSpeedFactorMax.
	DustRate = 18,
	DustSpeedFactorMax = 1.5,
	DeepSnowDustMultiplier = 2.5, -- "clearly stronger in deep snow" (AC4)
	GlitterRate = 12, -- deep snow only, at WalkSpeed, scaled like the dust
	ForeignDustFactor = 0.4, -- other players' balls: weaker (owner decision Q2)
	DustLifetimeMin = 0.5,
	DustLifetimeMax = 0.9,
	GlitterLifetimeMin = 0.6,
	GlitterLifetimeMax = 1.2,
	-- Particle size and launch speed grow with the visible ball (owner decision Q3).
	DustSizePerDiameter = 0.35,
	DustSizeMin = 0.4,
	DustSizeMax = 10,
	DustGrowth = 1.8, -- a puff ends this many times its start size
	GlitterSizeShare = 0.35, -- glitter size as a share of the dust size
	GlitterEndSizeShare = 0.5, -- a glint ends at this share of its start size
	GlitterLightEmission = 0.6, -- glints shine a little in shade
	-- Launch speed: between DustSpeedSlowestShare × and 1 × this; glitter up to GlitterSpeedFactor ×.
	DustSpeedPerDiameter = 0.6,
	DustSpeedMin = 1,
	DustSpeedMax = 12,
	DustSpeedSlowestShare = 0.5,
	GlitterSpeedFactor = 1.2,
	DustSpreadDegrees = 40,
	DustDrag = 3,
	DustGravity = 4, -- studs/s² downwards, so the puffs settle
	DustStartTransparency = 0.25,
	-- The emitter sits on the ground behind the ball, at this share of the diameter behind the
	-- contact point, so a big ball does not hide its own dust.
	DustBehindPerDiameter = 0.3,
	-- Hard cap of live particles, estimated as rate × maximum lifetime summed over every
	-- emitter. The own ball comes first; other balls share what is left (nearest first).
	DustMaxParticles = 160,
	DustMaxForeignBalls = 8, -- at most this many other balls get an emitter at all
	DustForeignRange = 200, -- studs from the camera; farther balls get no dust
	-- Reduced effects (AC10): the own dust times this, no glitter, no foreign dust, and the
	-- smaller track cap. A later "Reduced effects" setting sets ReducedEffectsAttribute.
	ReducedDustFactor = 0.35,
	ReducedEffectsAttribute = "ReducedEffects", -- bool on the local Player
	-- Dust size and speed are rewritten only when the diameter changed by this share, and rates
	-- are rounded to DustRateStep particles per second, so the properties are not rewritten
	-- every sample.
	DustResizeStep = 0.02,
	DustRateStep = 0.1,

	-- Read-only diagnostics on the local Player, written by the client only in Studio at
	-- PlaceId 0 and only on a change (ADR 0024 "Playtest hooks").
	DiagnosticAttributes = {
		Pieces = "BallTrailPieces", -- visible track pieces now
		Stored = "BallTrailStored", -- stored pieces, visible or waiting for their cell
		Parts = "BallTrailParts", -- Parts the pool created so far (never above MaxPieces)
		Cells = "BallTrailCells", -- cells the client's grid marks (compare the ball's TrackCells)
		Width = "BallTrailWidth", -- studs, track width for the own ball now
		OldestAge = "BallTrailOldestAge", -- seconds since the oldest visible piece was laid
		Longest = "BallTrailLongest", -- studs, the longest visible piece
		Breaks = "BallTrailBreaks", -- path breaks (server move, new ball part, jump)
		Laid = "BallTrailLaid", -- pieces started so far; stays put on ice, grass and the square floor
		Surface = "BallTrailSurface", -- the client's surface under the own ball
		OnTrack = "BallTrailOnTrack", -- the client's grid: own ball on its own track (server: GrowthBlock Track)
		OnFloor = "BallTrailOnFloor", -- own ball's contact point on the square floor
		Floors = "BallTrailFloors", -- square floors the client knows in Workspace.Map
		MaxPieces = "BallTrailMaxPieces", -- the piece cap in force
		Reduced = "BallTrailReduced", -- reduced effects in force
		DustState = "BallDustState", -- Off, Snow or DeepSnow (own ball)
		DustRate = "BallDustRate", -- own dust particles/s
		GlitterRate = "BallDustGlitterRate", -- own glitter particles/s
		DustSize = "BallDustSize", -- studs, own puff start size
		ForeignEmitting = "BallDustForeign", -- other balls emitting dust now
		ForeignRate = "BallDustForeignRate", -- their dust particles/s together
		Particles = "BallDustParticles", -- estimated live particles, at most DustMaxParticles
	},
}

table.freeze(BallTrail.TrackColorRGB)
table.freeze(BallTrail.DustColorRGB)
table.freeze(BallTrail.GlitterColorRGB)
table.freeze(BallTrail.DiagnosticAttributes)

return table.freeze(BallTrail)
