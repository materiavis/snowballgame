--!strict
-- TrailRules (#236, ADR 0024): track width and dust grow with the visible ball, dust only while
-- rolling on snow and clearly stronger in deep snow, other balls weaker, hard caps hold, and the
-- reduced-effects switch reduces everything. On the real Config/BallTrail and Config/Ball.

local T = require("../../../TestKit")
local BallConfig = require("../../../../src/shared/Config/Ball")
local TrailConfig = require("../../../../src/shared/Config/BallTrail")
local ZonesConfig = require("../../../../src/shared/Config/Zones")
local TrailRules = require("../../../../src/places/simulator/client/BallTrailController/TrailRules")

local rules = TrailRules.new(TrailConfig, BallConfig)
local SNOW = BallConfig.Surfaces.Snow
local DEEP = BallConfig.Surfaces.DeepSnow
local WALK = BallConfig.WalkSpeed

-- The three sizes of AC5: zone 1 start (OpticsStartFraction of OpticsBase, 1.6 studs), zone 1
-- MAX (4 studs) and the 50-stud Visual Cap ball of zone 50.
local SMALLEST = ZonesConfig.OpticsBase * ZonesConfig.OpticsStartFraction
local ZONE1_MAX = ZonesConfig.OpticsBase
local ZONE50 = ZonesConfig.VisualCap

local function withConfig(changes: { [string]: any }): any
	local copy = table.clone(TrailConfig) :: any
	for key, value in changes do
		copy[key] = value
	end
	return TrailRules.new(copy, BallConfig)
end

return T.suite("Simulator TrailRules (#236)", function(test)
	test("the shipped config passes its start checks", function()
		local ok, problem = rules.check()
		T.isTrue(ok, problem)
	end)

	test("AC5: track width grows with the ball and stays within the logical cell", function()
		local small, max, huge = rules.trackWidth(SMALLEST), rules.trackWidth(ZONE1_MAX), rules.trackWidth(ZONE50)
		T.near(SMALLEST, 1.6, 1e-9, "smallest ball")
		T.isTrue(small < max and max < huge, `{small} < {max} < {huge}`)
		T.isTrue(small <= SMALLEST and max <= ZONE1_MAX, "narrower than the ball")
		T.isTrue(huge <= BallConfig.TrackCellSize, "never wider than a track cell")
		T.isTrue(small >= TrailConfig.TrackWidthMin, "visible at the smallest ball")
	end)

	test("AC5: dust size and speed grow with the ball, within their bounds", function()
		local sizes = { rules.dustSize(SMALLEST), rules.dustSize(ZONE1_MAX), rules.dustSize(ZONE50) }
		T.isTrue(sizes[1] < sizes[2] and sizes[2] < sizes[3], "size grows")
		T.isTrue(sizes[3] <= TrailConfig.DustSizeMax and sizes[1] >= TrailConfig.DustSizeMin, "size bounds")
		T.isTrue(rules.dustSpeed(SMALLEST) < rules.dustSpeed(ZONE50), "speed grows")
		T.isTrue(rules.dustSpeed(ZONE50) <= TrailConfig.DustSpeedMax, "speed bound")
	end)

	test("F3: zone 1 dust is big, dense and above the snow at the small balls players roll", function()
		-- Round 2: 0.56-stud puffs at 18/s on the ground were measured but not seen in zone 1.
		for _, diameter in { SMALLEST, 2.5, ZONE1_MAX } do
			T.isTrue(rules.dustSize(diameter) >= 0.9, `{diameter}: puff {rules.dustSize(diameter)} studs`)
			T.isTrue(rules.dustSize(diameter) >= diameter * 0.5, `{diameter}: at least half the ball`)
			T.isTrue(rules.dustLift(diameter) >= 0.25, `{diameter}: starts above the snow`)
			T.isTrue(rules.dustSpeed(diameter) >= 2.5, `{diameter}: rises off the ground`)
		end
		-- The values the playtest reads (ADR 0024 step 5): 0.96 at 1.6, 2.4 at 4, 10 at 50.
		T.near(rules.dustSize(SMALLEST), 0.96, 1e-9)
		T.near(rules.dustSize(ZONE1_MAX), 2.4, 1e-9)
		T.near(rules.dustSize(ZONE50), 10, 1e-9)
		local snow = rules.dustRates(SNOW, WALK, true, false)
		T.isTrue(snow >= 25, `{snow} puffs/s on snow at walking speed`)
		T.isTrue(snow * TrailConfig.DustLifetimeMin >= 15, "at least 15 puffs in the air at once")
		-- Behind the ball's back edge (half a diameter behind the contact point), not under it.
		T.isTrue(TrailConfig.DustBehindPerDiameter > 0.5, "the ball does not hide its own dust")
		T.isTrue(TrailConfig.DustStartTransparency <= 0.2, "nearly opaque at the start")
		T.isTrue(TrailConfig.DustLightInfluence < 1, "keeps its cool tint under the warm sun")
		local c = TrailConfig.DustColorRGB
		T.isTrue(c[3] > c[1], "a cool white, not the ball's white that turns yellow in the sun")
	end)

	test("F2: the head ends under the ball", function()
		for _, diameter in { SMALLEST, ZONE1_MAX, ZONE50 } do
			local gap = rules.headGap(diameter)
			T.isTrue(gap > 0 and gap <= diameter / 2, `{diameter}: gap {gap} within the ball's radius`)
		end
		T.equal(withConfig({ TrackHeadGapPerDiameter = 0.6 }).check(), false, "a gap past the ball")
	end)

	test("AC1/AC4: surface filter is the server's (first tag in SurfacePriority)", function()
		local function tags(list: { string }): (tag: string) -> boolean
			return function(tag: string): boolean
				return table.find(list, tag) ~= nil
			end
		end
		T.equal(rules.classify(tags({ "Snow" })), SNOW)
		T.equal(rules.classify(tags({ "Snow", "DeepSnow" })), DEEP, "DeepSnow wins")
		T.equal(rules.classify(tags({ "Ice" })), "Ice")
		T.equal(rules.classify(tags({ "Grass", "Ice" })), "Ice")
		T.equal(rules.classify(tags({})), "None")
		T.near(
			rules.groundRayLength(50),
			25 + BallConfig.GroundCheckMargin + 25 * BallConfig.GroundCheckMarginPerRadius,
			1e-9
		)
	end)

	test("AC4: dust only while rolling on snow, clearly stronger in deep snow", function()
		-- "SquareFloor" is what the controller passes on the plate (#246 AC3): never dust.
		for _, surface in { "Ice", "Grass", "None", "Air", "SquareFloor" } do
			local dust, glitter = rules.dustRates(surface, WALK, true, false)
			T.equal(dust + glitter, 0, surface)
		end
		local standing = rules.dustRates(SNOW, TrailConfig.DustMinSpeed * 0.5, true, false)
		T.equal(standing, 0, "standing ball")
		local snow, snowGlitter = rules.dustRates(SNOW, WALK, true, false)
		local deep, deepGlitter = rules.dustRates(DEEP, WALK, true, false)
		T.isTrue(snow > 0, "snow dust")
		T.equal(snowGlitter, 0, "no glitter on normal snow")
		T.isTrue(deep >= 2 * snow, "deep snow at least twice the dust")
		T.isTrue(deepGlitter > 0, "glitter in deep snow")
		local fast = rules.dustRates(SNOW, WALK * 10, true, false)
		T.near(fast, snow * TrailConfig.DustSpeedFactorMax, 1e-9, "speed factor is capped")
	end)

	test("owner decision Q2: other players' balls dust weaker, never more than the own", function()
		for _, surface in { SNOW, DEEP } do
			local own, ownGlitter = rules.dustRates(surface, WALK, true, false)
			local other, otherGlitter = rules.dustRates(surface, WALK, false, false)
			T.isTrue(other > 0 and other < own, `{surface} dust weaker`)
			T.isTrue(otherGlitter <= ownGlitter, `{surface} glitter not stronger`)
		end
	end)

	test("AC9: hard caps: pieces and the particle budget", function()
		T.isTrue(rules.pieceCap(false) == TrailConfig.TrackMaxPieces)
		T.isTrue(rules.pieceCap(true) < rules.pieceCap(false), "reduced cap is smaller")
		T.isTrue(rules.worstOwnParticles() <= TrailConfig.DustMaxParticles, "own worst case fits the budget")
		T.equal(rules.budgetScale(0, 10), 1)
		T.equal(rules.budgetScale(200, 100), 0.5)
		T.equal(rules.budgetScale(50, 100), 1)
		T.equal(rules.budgetScale(50, -5), 0, "nothing left")
		-- Worst case with every foreign ball in deep snow: scaled into what the own ball leaves.
		local own = rules.particles(rules.dustRates(DEEP, WALK * 10, true, false))
		local one = rules.particles(rules.dustRates(DEEP, WALK * 10, false, false))
		local wanted = one * TrailConfig.DustMaxForeignBalls
		local total = own + wanted * rules.budgetScale(wanted, TrailConfig.DustMaxParticles - own)
		T.isTrue(total <= TrailConfig.DustMaxParticles + 1e-9, `{total} particles`)
	end)

	test("AC10: reduced effects: less own dust, no glitter, no foreign dust, smaller cap", function()
		local normal = rules.dustRates(DEEP, WALK, true, false)
		local dust, glitter = rules.dustRates(DEEP, WALK, true, true)
		T.isTrue(dust > 0 and dust < normal, "own dust reduced")
		T.equal(glitter, 0, "no glitter")
		local other, otherGlitter = rules.dustRates(DEEP, WALK, false, true)
		T.equal(other + otherGlitter, 0, "no dust on other balls")
	end)

	test("AC6: a server move is a jump, rolling at the fastest hold speed is not", function()
		local fastestHold = BallConfig.HoldMaxSpeedFactor * 32 -- Walk speed upgrade maximum (Config.Ball comment)
		local dt = BallConfig.SampleInterval
		T.equal(rules.isJump(fastestHold * dt, dt), false, "fast rolling")
		T.equal(rules.isJump(TrailConfig.TrackJumpMinStuds * 0.9, 0), false, "a frame hiccup")
		T.isTrue(rules.isJump(300, dt), "respawn across the map")
	end)

	test("start checks catch a track wider than a cell and an own dust above the budget", function()
		local ok = withConfig({ TrackWidthMax = BallConfig.TrackCellSize + 1 }).check()
		T.equal(ok, false, "too wide")
		local okBudget = withConfig({ DustMaxParticles = 1 }).check()
		T.equal(okBudget, false, "budget")
		local okColour = withConfig({ TrackColorRGB = { 300, 0, 0 } }).check()
		T.equal(okColour, false, "colour")
	end)

	test("AC9: colours are the owner's", function()
		local function hex(values: { number }): string
			return string.format("#%02X%02X%02X", values[1], values[2], values[3])
		end
		T.equal(hex(TrailConfig.TrackColorRGB), "#C9D2FF", "track, snow shadow")
		T.equal(hex(TrailConfig.GlitterColorRGB), "#BDF0FF", "deep-snow glitter")
	end)
end)
