--!strict
-- The numbers of the visible track and the snow dust (#236, ADR 0024): widths, caps, surface
-- filter, dust rates and the particle budget. Pure, so `lune run tests` loads it with the real
-- Config/BallTrail and Config/Ball.

export type Rules = {
	trackWidth: (diameter: number) -> number,
	pieceCap: (reduced: boolean) -> number,
	classify: (hasTag: (tag: string) -> boolean) -> string,
	isSnow: (surface: string) -> boolean,
	isDeepSnow: (surface: string) -> boolean,
	groundRayLength: (diameter: number) -> number,
	isJump: (distance: number, elapsed: number) -> boolean,
	dustRates: (surface: string, speed: number, own: boolean, reduced: boolean) -> (number, number),
	particles: (dustRate: number, glitterRate: number) -> number,
	budgetScale: (wanted: number, available: number) -> number,
	dustSize: (diameter: number) -> number,
	dustSpeed: (diameter: number) -> number,
	dustLift: (diameter: number) -> number,
	headGap: (diameter: number) -> number,
	checkSettleTime: () -> number,
	needsResize: (current: number?, diameter: number) -> boolean,
	worstOwnParticles: () -> number,
	check: () -> (boolean, string),
}

local NO_SURFACE = "None"

local function isPositive(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value ~= math.huge
end

local function isColour(values: any): boolean
	if type(values) ~= "table" or #values ~= 3 then
		return false
	end
	for _, value in values do
		if type(value) ~= "number" or value < 0 or value > 255 or value % 1 ~= 0 then
			return false
		end
	end
	return true
end

local TrailRules = {}

function TrailRules.new(trail: any, ball: any): Rules
	local surfaces = ball.Surfaces

	-- Grows with the visible ball (owner decision Q3), never wider than one track cell.
	local function trackWidth(diameter: number): number
		return math.clamp(diameter * trail.TrackWidthPerDiameter, trail.TrackWidthMin, trail.TrackWidthMax)
	end

	local function pieceCap(reduced: boolean): number
		return if reduced then trail.TrackMaxPiecesReduced else trail.TrackMaxPieces
	end

	-- The server's SurfaceService.classify rule: the first tag in SurfacePriority on the part.
	local function classify(hasTag: (tag: string) -> boolean): string
		for _, tag in ball.SurfacePriority do
			if hasTag(tag) then
				return tag
			end
		end
		return NO_SURFACE
	end

	-- Growth surfaces (GrowthRules.surfaceMultiplier > 0): the only ones that get a track (AC1).
	local function isSnow(surface: string): boolean
		return surface == surfaces.Snow or surface == surfaces.DeepSnow
	end

	local function isDeepSnow(surface: string): boolean
		return surface == surfaces.DeepSnow
	end

	-- The server's ground ray (BallStep.groundHit), so client and server see the same surface.
	local function groundRayLength(diameter: number): number
		local radius = diameter / 2
		return radius + ball.GroundCheckMargin + radius * ball.GroundCheckMarginPerRadius
	end

	-- Faster than any held ball can roll: a server move, so the path breaks (AC6).
	local function isJump(distance: number, elapsed: number): boolean
		return distance > math.max(trail.TrackJumpMinStuds, trail.TrackJumpSpeed * math.max(elapsed, 0))
	end

	-- Particles per second for (dust, glitter). Only while rolling on snow (AC4).
	local function dustRates(surface: string, speed: number, own: boolean, reduced: boolean): (number, number)
		if not isSnow(surface) or not (speed >= trail.DustMinSpeed) then
			return 0, 0
		end
		if reduced and not own then
			return 0, 0
		end
		local factor = math.min(speed / ball.WalkSpeed, trail.DustSpeedFactorMax)
		local dust = trail.DustRate * factor
		local glitter = 0
		if isDeepSnow(surface) then
			dust *= trail.DeepSnowDustMultiplier
			glitter = trail.GlitterRate * factor
		end
		if not own then
			dust *= trail.ForeignDustFactor
			glitter *= trail.ForeignDustFactor
		end
		if reduced then
			dust *= trail.ReducedDustFactor
			glitter = 0
		end
		return dust, glitter
	end

	-- Live particles of one emitter pair, estimated with the longest lifetime.
	local function particles(dustRate: number, glitterRate: number): number
		return dustRate * trail.DustLifetimeMax + glitterRate * trail.GlitterLifetimeMax
	end

	-- Share of the wanted particles that fits into what is still available (0..1).
	local function budgetScale(wanted: number, available: number): number
		if wanted <= 0 then
			return 1
		end
		return math.clamp(available / wanted, 0, 1)
	end

	local function dustSize(diameter: number): number
		return math.clamp(diameter * trail.DustSizePerDiameter, trail.DustSizeMin, trail.DustSizeMax)
	end

	local function dustSpeed(diameter: number): number
		return math.clamp(diameter * trail.DustSpeedPerDiameter, trail.DustSpeedMin, trail.DustSpeedMax)
	end

	-- Height of the dust emitter above the ground: puffs start above the snow, not in it (F3).
	local function dustLift(diameter: number): number
		return math.max(diameter * trail.DustLiftPerDiameter, trail.DustLiftMin)
	end

	-- How far the head piece stops short of the contact point: under the ball, so hidden.
	local function headGap(diameter: number): number
		return diameter * trail.TrackHeadGapPerDiameter
	end

	-- AC3 check: the server samples, then publishes at most every PublishInterval, then the
	-- value replicates; a growth older than this cannot have been decided on the visible track.
	local function checkSettleTime(): number
		return ball.SampleInterval * 2 + ball.PublishInterval + trail.TrackCheckLagAllowance
	end

	local function needsResize(current: number?, diameter: number): boolean
		if current == nil then
			return true
		end
		return math.abs(diameter - current) > current * trail.DustResizeStep
	end

	local function worstOwnParticles(): number
		local factor = trail.DustSpeedFactorMax
		return particles(trail.DustRate * trail.DeepSnowDustMultiplier * factor, trail.GlitterRate * factor)
	end

	-- Start checks: the caps hold and the track cannot be wider than the logical track cell.
	local function check(): (boolean, string)
		for _, name in
			{
				"TrackWidthPerDiameter",
				"TrackWidthMin",
				"TrackWidthMax",
				"TrackThickness",
				"TrackPieceMaxLength",
				"TrackMaxPieces",
				"TrackMaxPiecesReduced",
				"TrackJumpSpeed",
				"DustRate",
				"DustLifetimeMax",
				"GlitterLifetimeMax",
				"DustMaxParticles",
				"DustSizeMax",
				"DustSizeMin",
				"TrackHeadMaxLength",
				"TrackCheckLagAllowance",
			}
		do
			if not isPositive(trail[name]) then
				return false, `{name} must be a positive number`
			end
		end
		for _, name in { "TrackMaterial", "TrackFolderName" } do
			if type(trail[name]) ~= "string" or trail[name] == "" then
				return false, `{name} must be a name`
			end
		end
		for _, name in { "TrackColorRGB", "DustColorRGB", "GlitterColorRGB" } do
			if not isColour(trail[name]) then
				return false, `{name} must be three whole numbers 0..255`
			end
		end
		if trail.TrackWidthMax > ball.TrackCellSize then
			return false, "TrackWidthMax must not exceed Config.Ball.TrackCellSize"
		end
		if not (trail.TrackHeadGapPerDiameter >= 0 and trail.TrackHeadGapPerDiameter <= 0.5) then
			return false, "TrackHeadGapPerDiameter must lie in 0..0.5 (the head ends under the ball)"
		end
		if trail.TrackWidthMin > trail.TrackWidthMax then
			return false, "TrackWidthMin must not exceed TrackWidthMax"
		end
		if trail.TrackMaxPiecesReduced > trail.TrackMaxPieces then
			return false, "TrackMaxPiecesReduced must not exceed TrackMaxPieces"
		end
		if worstOwnParticles() > trail.DustMaxParticles then
			return false, "the own ball's dust alone can exceed DustMaxParticles"
		end
		return true, "ok"
	end

	return table.freeze({
		trackWidth = trackWidth,
		pieceCap = pieceCap,
		classify = classify,
		isSnow = isSnow,
		isDeepSnow = isDeepSnow,
		groundRayLength = groundRayLength,
		isJump = isJump,
		dustRates = dustRates,
		particles = particles,
		budgetScale = budgetScale,
		dustSize = dustSize,
		dustSpeed = dustSpeed,
		dustLift = dustLift,
		headGap = headGap,
		checkSettleTime = checkSettleTime,
		needsResize = needsResize,
		worstOwnParticles = worstOwnParticles,
		check = check,
	})
end

return table.freeze(TrailRules)
