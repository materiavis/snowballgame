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
	-- Head (correction round 2, ADR 0024): every frame one extra Part runs from where the track
	-- of the current cell starts to the contact point, ending this share of the diameter short of
	-- it (under the ball, so it is hidden), so the stripe follows the ball without waiting for the
	-- cell to be left. Longer than TrackHeadMaxLength it is a server move, not rolling: not drawn.
	TrackHeadGapPerDiameter = 0.25,
	TrackHeadMaxLength = 16,
	-- AC3 check (Studio diagnostics): growth seen by the client counts as "on track" only after
	-- the own ball was on visible track for this long before it, plus the server's sample and
	-- publish delay (Config.Ball SampleInterval × 2 + PublishInterval), so replication lag of the
	-- server's view and of the published size cannot count as a violation.
	TrackCheckLagAllowance = 0.3,

	-- Snow dust (owner decision Q2/Q3): at the ball while it rolls on snow, more with glitter in
	-- deep snow, stopped while it stands; also on other players' balls, but weaker.
	-- A cool snow-shadow white between the ball's snow white and the track colour: pure white
	-- puffs vanish on the bright, warm-lit snow of world1 (lighting of PR #200).
	DustColorRGB = { 214, 224, 250 },
	GlitterColorRGB = { 189, 240, 255 }, -- #BDF0FF, deep-snow glitter (owner decision)
	-- Built-in engine textures (rbxasset://, shipped with the client): no upload, no asset id.
	DustTexture = "rbxasset://textures/particles/smoke_main.dds",
	GlitterTexture = "rbxasset://textures/particles/sparkles_main.dds",
	-- Below this horizontal speed (studs/s, measured over one sample) the ball stands: no dust.
	DustMinSpeed = 2,
	-- Particles per second on snow at WalkSpeed; scaled by speed / WalkSpeed up to
	-- DustSpeedFactorMax. Round 2: 18 was measured on snow but not seen in zone 1 (F3).
	DustRate = 26,
	DustSpeedFactorMax = 1.5,
	DeepSnowDustMultiplier = 2.5, -- "clearly stronger in deep snow" (AC4)
	GlitterRate = 12, -- deep snow only, at WalkSpeed, scaled like the dust
	ForeignDustFactor = 0.4, -- other players' balls: weaker (owner decision Q2)
	DustLifetimeMin = 0.6,
	DustLifetimeMax = 1,
	GlitterLifetimeMin = 0.6,
	GlitterLifetimeMax = 1.2,
	-- Particle size and launch speed grow with the visible ball (owner decision Q3). Zone 1 plays
	-- with 1.6..4-stud balls, so the minimum is what most players see: 0.96 studs at 1.6.
	DustSizePerDiameter = 0.6,
	DustSizeMin = 0.9,
	DustSizeMax = 10,
	DustGrowth = 1.8, -- a puff ends this many times its start size
	GlitterSizeShare = 0.35, -- glitter size as a share of the dust size
	GlitterEndSizeShare = 0.5, -- a glint ends at this share of its start size
	GlitterLightEmission = 0.6, -- glints shine a little in shade
	-- 0 = lit like the scene, 1 = own colour only. Under the warm sun of world1 a fully lit puff
	-- turns yellow-white and disappears on the snow; half keeps its cool tint.
	DustLightInfluence = 0.5,
	DustZOffset = 0.4, -- studs towards the camera, so the ground does not cut puffs in half
	DustRotationDegrees = 180, -- random start rotation, so the puffs do not look stamped
	-- Launch speed: between DustSpeedSlowestShare × and 1 × this; glitter up to GlitterSpeedFactor ×.
	DustSpeedPerDiameter = 1,
	DustSpeedMin = 2.5,
	DustSpeedMax = 14,
	DustSpeedSlowestShare = 0.5,
	GlitterSpeedFactor = 1.2,
	DustSpreadDegrees = 55,
	DustDrag = 2,
	DustGravity = 2, -- studs/s² downwards, so the puffs settle after rising
	DustStartTransparency = 0.1,
	-- Puffs keep their start transparency for this share of their life, then fade out.
	DustHoldShare = 0.4,
	DustHoldTransparency = 0.3, -- transparency at the end of the hold
	-- The emitter sits behind the ball, at this share of the diameter behind the contact point
	-- (just past the ball's back, which hides the snow up to half a diameter), and this share of
	-- the diameter, at least DustLiftMin studs, above the ground, so puffs start above the snow.
	DustBehindPerDiameter = 0.55,
	DustLiftPerDiameter = 0.1,
	DustLiftMin = 0.25,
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
		-- AC3 check (ADR 0024 "Playtest hooks" step 3): the own ball's cell is a visible track cell,
		-- samples spent settled on it, and replicated SizeFraction increases seen settled on it
		-- (must stay 0) and elsewhere (shows that growth was on during the run).
		OnVisible = "BallTrailOnVisibleTrack",
		OnTrackSamples = "BallTrailOnTrackSamples",
		GrewOnTrack = "BallTrailGrewOnTrack",
		GrewOffTrack = "BallTrailGrewOffTrack",
		Head = "BallTrailHead", -- studs, length of the head piece now (0 = none)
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
