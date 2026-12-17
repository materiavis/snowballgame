--!strict
-- TrackPath (#236, ADR 0024): the own ball's visible track is the logical one. Runs the client
-- path next to an independent TrackGrid fed like the server's (BallStep), on the real Config.

local T = require("../../../TestKit")
local BallConfig = require("../../../../src/shared/Config/Ball")
local TrailConfig = require("../../../../src/shared/Config/BallTrail")
local TrackGrid = require("../../../../src/shared/TrackGrid")
local TrailRules = require("../../../../src/places/simulator/client/BallTrailController/TrailRules")
local TrackPath = require("../../../../src/places/simulator/client/BallTrailController/TrackPath")

local DT = BallConfig.SampleInterval
local STEP = BallConfig.WalkSpeed * DT
local REGROW = BallConfig.TrackRegrowTime
local rules = TrailRules.new(TrailConfig, BallConfig)
local ON_PIECE = 0.02 -- studs from a piece's centre line

type Run = {
	path: any,
	server: any, -- the server's grid, fed exactly as BallStep feeds it
	now: number,
	x: number,
	z: number,
	serverX: number?,
	serverZ: number,
	-- Server answers of the last `go`: was the sample on the own track, was the ball on a visible piece.
	onTrack: { boolean },
	onVisible: { boolean },
	drawing: boolean, -- false while the ball is on the square floor (ADR 0024)
}

local function newRun(x: number, z: number): Run
	return {
		path = TrackPath.new(TrackGrid.new(BallConfig :: any), TrailConfig, BallConfig, rules.isJump),
		server = TrackGrid.new(BallConfig :: any),
		now = 0,
		x = x,
		z = z,
		serverX = nil,
		serverZ = 0,
		onTrack = {},
		onVisible = {},
		drawing = true,
	}
end

local function distanceToPiece(piece: any, x: number, z: number): number
	local dx, dz = piece.x1 - piece.x0, piece.z1 - piece.z0
	local lengthSquared = dx * dx + dz * dz
	local t = if lengthSquared > 0
		then math.clamp(((x - piece.x0) * dx + (z - piece.z0) * dz) / lengthSquared, 0, 1)
		else 0
	local px, pz = piece.x0 + dx * t, piece.z0 + dz * t
	return math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
end

local function onVisiblePiece(run: Run, x: number, z: number): boolean
	for _, piece in run.path.pieces() do
		-- Pieces end exactly on cell borders, so "on the piece" must be closer than a ball could
		-- be on the far side of that border without being in another cell.
		if run.path.isVisible(piece, run.now) and distanceToPiece(piece, x, z) < ON_PIECE then
			return true
		end
	end
	return false
end

-- One sample at (x, z): first the server's view of what is on screen now, then both advance.
local function step(run: Run, x: number, z: number, onSnow: boolean, width: number?)
	local visibleHere = onVisiblePiece(run, x, z)
	local rolled = 0
	if run.serverX ~= nil then
		rolled = math.sqrt((x - run.serverX :: number) ^ 2 + (z - run.serverZ) ^ 2)
	end
	local onTrack = run.server.advance(x, z, run.now, rolled, onSnow)
	table.insert(run.onTrack, onTrack)
	table.insert(run.onVisible, visibleHere)
	run.serverX, run.serverZ = x, z
	local clientOnTrack = run.path.sample({
		x = x,
		y = 0,
		z = z,
		nx = 0,
		ny = 1,
		nz = 0,
		now = run.now,
		onSnow = onSnow,
		draw = run.drawing,
		width = width or 1,
	})
	-- The client grid is fed like the server's, so it answers the same on every sample
	-- (the Studio diagnostic BallTrailOnTrack against the ball's GrowthBlock Track).
	T.equal(clientOnTrack, onTrack, `client and server grid disagree at ({x}, {z})`)
	run.path.prune(run.now, TrailConfig.TrackMaxPieces, function() end)
	run.x, run.z = x, z
	run.now += DT
end

local function go(run: Run, dx: number, dz: number, steps: number, onSnow: boolean?)
	table.clear(run.onTrack)
	table.clear(run.onVisible)
	for _ = 1, steps do
		step(run, run.x + dx, run.z + dz, onSnow ~= false)
	end
end

-- Frames between two samples (F2): the head is asked every frame for the contact point now.
local FRAMES = 6
local DIAMETER = 1.6 -- the smallest ball, where the old track lagged most
local GAP = rules.headGap(DIAMETER)
local MAX_HEAD = TrailConfig.TrackHeadMaxLength

-- Rolls `steps` samples by (dx, dz) each, asking for the head at every frame in between;
-- `check(head, x, z)` sees every frame's head and contact point.
local function roll(run: Run, dx: number, dz: number, steps: number, check: (head: any, x: number, z: number) -> ())
	for _ = 1, steps do
		local fromX, fromZ = run.x, run.z
		for frame = 1, FRAMES do
			local t = frame / FRAMES
			local x, z = fromX + dx * t, fromZ + dz * t
			check(run.path.head(x, 0, z, GAP, MAX_HEAD), x, z)
		end
		step(run, fromX + dx, fromZ + dz, true)
	end
end

local function visibleCount(run: Run): number
	local count = 0
	for _, piece in run.path.pieces() do
		if run.path.isVisible(piece, run.now) then
			count += 1
		end
	end
	return count
end

return T.suite("Simulator TrackPath (#236)", function(test)
	test("AC1: a straight run on snow leaves visible pieces behind the ball", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 50)
		T.isTrue(visibleCount(run) >= 10, `{visibleCount(run)} visible pieces`)
		-- The cell under the ball is never shown: no visible piece reaches the ball.
		for _, piece in run.path.pieces() do
			if run.path.isVisible(piece, run.now) then
				T.isTrue(math.min(piece.z0, piece.z1) > run.z, "visible pieces lie behind the ball")
			end
		end
	end)

	test("AC1: deep snow is snow, ice and grass leave nothing", function()
		local run = newRun(1, 1)
		go(run, STEP, 0, 60, false)
		T.equal(#run.path.pieces(), 0, "no piece on ice or grass")
		T.equal(run.path.laid(), 0, "none laid (BallTrailLaid)")
		T.equal(run.path.cellCount(), 0, "and no track cell")
		go(run, STEP, 0, 30, true)
		T.isTrue(visibleCount(run) > 0, "snow after ice draws again")
		T.isTrue(rules.isSnow(BallConfig.Surfaces.DeepSnow) and rules.isSnow(BallConfig.Surfaces.Snow), "both snows")
		T.equal(rules.isSnow(BallConfig.Surfaces.Ice), false, "ice")
		T.equal(rules.isSnow(BallConfig.Surfaces.Grass), false, "grass")
		T.equal(rules.isSnow("None"), false, "untagged ground")
		T.equal(rules.isSnow("Air"), false, "airborne")
	end)

	test("AC2: every piece disappears TrackRegrowTime after it was laid", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 50)
		local laid = {}
		for _, piece in run.path.pieces() do
			table.insert(laid, piece)
		end
		T.isTrue(#laid > 0)
		local walkedAt = run.now
		-- Stand still on fresh snow far away: the pieces only age. The server resets its last
		-- position at a placement (BallStep), so its grid rolls nothing across the move.
		run.path.breakPath()
		run.serverX = nil
		run.x, run.z = 500, 500
		local seenVisibleTooOld = false
		while run.now < walkedAt + REGROW + 1 do
			step(run, run.x, run.z, true)
			for _, piece in laid do
				if run.path.isVisible(piece, run.now) and run.now - piece.lastAt >= REGROW then
					seenVisibleTooOld = true
				end
			end
		end
		T.equal(seenVisibleTooOld, false, "no piece older than TrackRegrowTime was visible")
		T.equal(visibleCount(run), 0, "all gone")
		T.equal(#run.path.pieces(), 0, "and dropped from the store")
	end)

	test("AC2: a piece is still there just before TrackRegrowTime", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 30)
		local piece = run.path.pieces()[1]
		T.isTrue(run.path.isVisible(piece, piece.lastAt + REGROW - 0.2), "visible 0.2 s before")
		T.equal(run.path.isVisible(piece, piece.lastAt + REGROW), false, "gone at TrackRegrowTime")
	end)

	test("AC3: where the track is visible, the server's grid says track (straight and back)", function()
		local run = newRun(1, 1)
		go(run, STEP, 0, 40)
		go(run, -STEP, 0, 40)
		local checked = 0
		for index, visible in run.onVisible do
			if visible then
				checked += 1
				T.isTrue(run.onTrack[index], `sample {index} on a visible piece grew`)
			end
		end
		T.isTrue(checked >= 25, `only {checked} samples on visible pieces`)
	end)

	test("AC3: a curved walk with turns, along a cell border and over own track", function()
		local run = newRun(0.05, 0) -- the spawn line x = 0 is a cell border
		local checked = 0
		local function count()
			for index, visible in run.onVisible do
				if visible then
					checked += 1
					T.isTrue(run.onTrack[index], `sample {index} on a visible piece grew`)
				end
			end
		end
		for i = 1, 300 do
			local angle = i * 0.035
			local jitter = if i % 2 == 0 then 0.04 else -0.04
			table.clear(run.onTrack)
			table.clear(run.onVisible)
			step(run, run.x + math.sin(angle) * STEP + jitter, run.z - math.cos(angle) * STEP, true)
			count()
		end
		T.isTrue(checked >= 3, `the loop crossed its own visible track only {checked} times`)
		-- Every visible piece is in a cell the server marks now.
		for _, piece in run.path.pieces() do
			if run.path.isVisible(piece, run.now) then
				local backAt = run.server.backAt(piece.key)
				T.isTrue(backAt ~= nil and backAt > run.now, "visible piece in a server track cell")
			end
		end
	end)

	test("F2: the head follows every frame, gap short of the contact point, never ahead of it", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 2)
		local frames, drawn = 0, 0
		roll(run, 0, -STEP, 60, function(head, x, z)
			frames += 1
			if head == nil then
				return
			end
			drawn += 1
			-- Rolling along -Z: the head's end lies behind the contact point by exactly the gap.
			T.near(head.x1, x, 1e-9, "on the contact line")
			T.near(head.z1 - z, GAP, 1e-6, "gap short of the contact point")
			T.isTrue(head.z0 >= head.z1, "starts behind its end")
			-- It joins the visible track: its start is where the visible track of the cell
			-- behind ends (or the start of the run), so no gap opens between them.
			local frontmost = math.huge
			for _, piece in run.path.pieces() do
				if run.path.isVisible(piece, run.now) then
					frontmost = math.min(frontmost, piece.z0, piece.z1)
				end
			end
			if frontmost < math.huge then
				T.near(head.z0, frontmost, 1e-6, "head starts where the visible track ends")
			end
			T.isTrue(head.z0 - z <= BallConfig.TrackCellSize + BallConfig.TrackCellHysteresis + STEP + 1e-6, "short")
		end)
		T.isTrue(drawn >= frames * 0.9, `head drawn in {drawn} of {frames} frames`)
	end)

	test("F2: turning back inside a cell trims the head, the ball never rolls onto it", function()
		local size = BallConfig.TrackCellSize
		local run = newRun(1, size * 10 - 0.1) -- just inside a cell, rolling -Z into it
		go(run, 0, -0.2, 2)
		local longest = 0
		local function check(head: any, x: number, z: number)
			if head == nil then
				return
			end
			-- Distance from the contact point to the head's centre line: never on it.
			local dx, dz = head.x1 - head.x0, head.z1 - head.z0
			local lengthSquared = dx * dx + dz * dz
			local t = math.clamp(((x - head.x0) * dx + (z - head.z0) * dz) / lengthSquared, 0, 1)
			local distance = math.sqrt((x - head.x0 - dx * t) ^ 2 + (z - head.z0 - dz * t) ^ 2)
			T.isTrue(distance >= GAP - 1e-6, `contact point {distance} from the head`)
			longest = math.sqrt(lengthSquared)
		end
		roll(run, 0, -0.5, 6, check) -- 3 studs into the cell
		local before = longest
		roll(run, 0, 0.4, 4, check) -- back 1.6 studs on the same line
		T.isTrue(longest < before - 1, `trimmed from {before} to {longest}`)
		-- Still in the same cell, still growing on the server: no visible piece under the ball.
		T.equal(run.onTrack[#run.onTrack], false, "the server still grows here")
		T.equal(onVisiblePiece(run, run.x, run.z), false, "no visible piece under the ball")
	end)

	test("F2: no head off snow, on the floor, after a break or over its maximum length", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 10)
		T.isTrue(run.path.head(run.x, 0, run.z - 1, GAP, MAX_HEAD) ~= nil, "head on snow")
		run.path.breakPath()
		T.equal(run.path.head(run.x, 0, run.z - 1, GAP, MAX_HEAD), nil, "after a break")
		go(run, 0, -STEP, 3)
		T.equal(run.path.head(run.x + 300, 0, run.z, GAP, MAX_HEAD), nil, "a server move is no head")
		go(run, 0, -STEP, 3, false)
		T.equal(run.path.head(run.x, 0, run.z - 1, GAP, MAX_HEAD), nil, "on ice")
		go(run, 0, -STEP, 3)
		run.drawing = false
		go(run, 0, -STEP, 1)
		T.equal(run.path.head(run.x, 0, run.z - 1, GAP, MAX_HEAD), nil, "on the square floor")
	end)

	test("F4: onVisibleTrack is the client grid's marked cell, only where it is drawn", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 30)
		T.equal(run.path.onVisibleTrack(run.now), false, "fresh snow ahead")
		go(run, 0, STEP, 10)
		T.isTrue(run.path.onVisibleTrack(run.now), "back on the own track")
		T.isTrue(run.onTrack[#run.onTrack], "and the server's grid says track")
		run.drawing = false
		go(run, 0, STEP, 1)
		T.equal(run.path.onVisibleTrack(run.now), false, "nothing is drawn on the floor")
	end)

	test("AC6: a server move breaks the path, no piece crosses the map", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 30)
		local breaks = run.path.breaks()
		-- Respawn far away without breaking explicitly: the jump alone must break it. The
		-- server reset its last position at the placement.
		run.serverX = nil
		step(run, 400, 300, true)
		T.equal(run.path.breaks(), breaks + 1, "the jump broke the path")
		go(run, 0, -STEP, 30)
		local longest = 0
		for _, piece in run.path.pieces() do
			longest = math.max(longest, run.path.length(piece))
		end
		T.isTrue(longest <= TrailConfig.TrackPieceMaxLength + STEP, `longest piece {longest}`)
		-- The server reset its lastPosition at the move, so nothing was rolled: the cell at the new
		-- place is not track at once, on both grids.
		T.equal(run.onTrack[1], false, "first samples after the move are fresh snow")
	end)

	test("AC6: an explicit break (Placements, Recoveries, new part) starts fresh", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 10)
		local before = #run.path.pieces()
		run.path.breakPath()
		step(run, run.x + 0.5, run.z - 0.5, true)
		T.equal(#run.path.pieces(), before, "no piece from the old point to the new one")
	end)

	test("square floor (#246 AC3): nothing drawn on the plate, the grid stays the server's", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 20)
		local before = #run.path.pieces()
		T.isTrue(before > 0, "track on the snow before the plate")
		local plateFrom = run.z
		run.drawing = false
		local laid = run.path.laid()
		go(run, 0, -STEP, 40) -- 64 studs across the plate, the grid still marks cells
		T.equal(run.path.laid(), laid, "no piece laid on the plate (BallTrailLaid)")
		local plateTo = run.z
		T.isTrue(run.path.cellCount() > 0, "the grid keeps the server's cells on the plate")
		run.drawing = true
		go(run, 0, -STEP, 20)
		go(run, 0, -STEP, 5) -- leave the cell after the plate, so its piece shows
		for _, piece in run.path.pieces() do
			for _, z in { piece.z0, piece.z1 } do
				T.isTrue(z >= plateFrom - 1e-6 or z <= plateTo + 1e-6, `piece end z={z} on the plate`)
				T.isTrue(not (z < plateFrom - 1e-6 and z > plateTo + 1e-6), `piece end z={z} on the plate`)
			end
		end
		local after = 0
		for _, piece in run.path.pieces() do
			if run.path.isVisible(piece, run.now) and math.max(piece.z0, piece.z1) <= plateTo then
				after += 1
			end
		end
		T.isTrue(after > 0, "the track shows again on the snow after the plate")
	end)

	test("every piece lies in its own cell, also when a fresh start is next to a border", function()
		local size = BallConfig.TrackCellSize
		local slack = BallConfig.TrackCellHysteresis + 1e-6
		local run = newRun(1, 1)
		for i = 1, 40 do
			-- Break, then start just short of a border and cross it on the next sample.
			run.path.breakPath()
			run.serverX = nil
			local x = math.floor(run.x / size) * size + size - 0.1
			step(run, x, run.z - 0.3 * i, true)
			go(run, STEP * 0.9, -0.2, 3)
		end
		for _, piece in run.path.pieces() do
			local minX, minZ = piece.cellX * size - slack, piece.cellZ * size - slack
			local maxX, maxZ = (piece.cellX + 1) * size + slack, (piece.cellZ + 1) * size + slack
			for _, point in { { piece.x0, piece.z0 }, { piece.x1, piece.z1 } } do
				T.isTrue(
					point[1] >= minX and point[1] <= maxX and point[2] >= minZ and point[2] <= maxZ,
					`piece end ({point[1]}, {point[2]}) outside its cell ({piece.cellX}, {piece.cellZ})`
				)
			end
		end
	end)

	test("AC9: the store never holds more than the cap, oldest first", function()
		local run = newRun(1, 1)
		local cap = TrailConfig.TrackMaxPiecesReduced
		local removed = 0
		for i = 1, 600 do
			local angle = i * 0.5 -- zigzag: a new piece every sample
			step(run, run.x + math.sin(angle) * STEP, run.z - STEP, true)
			run.path.prune(run.now, cap, function()
				removed += 1
			end)
			T.isTrue(#run.path.pieces() <= cap, "within the cap")
		end
		T.isTrue(removed > 0, "pieces were dropped")
		local pieces = run.path.pieces()
		for index = 2, #pieces do
			T.isTrue(pieces[index].firstAt >= pieces[index - 1].firstAt, "kept in laying order")
		end
	end)

	test("standing still with solver jitter lays no pieces", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 20)
		local before = #run.path.pieces()
		for i = 1, 100 do
			local jitter = if i % 2 == 0 then 0.01 else -0.01
			step(run, run.x + jitter, run.z, true)
		end
		T.equal(#run.path.pieces(), before)
	end)

	test("straight walking gives about one piece per cell, a growing ball splits by width", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 100) -- 160 studs, 40 cells
		local count = #run.path.pieces()
		T.isTrue(count <= 45 and count >= 38, `{count} pieces for 40 cells`)
		local growing = newRun(1, 1)
		for i = 1, 20 do
			step(growing, growing.x, growing.z - 0.4, true, 1 + i * 0.1)
		end
		T.isTrue(#growing.path.pieces() >= 5, "width steps start new pieces")
	end)

	test("clear (Studio BallClearTrack) drops every piece on the next prune", function()
		local run = newRun(1, 1)
		go(run, 0, -STEP, 30)
		T.isTrue(#run.path.pieces() > 0)
		run.path.clear()
		local removed = 0
		run.path.prune(run.now, TrailConfig.TrackMaxPieces, function()
			removed += 1
		end)
		T.equal(#run.path.pieces(), 0)
		T.isTrue(removed > 0)
	end)
end)
