--!strict
-- The own ball's visible track as data (#236, ADR 0024). Pure, so `lune run tests` loads it.
--
-- Every sample goes into a TrackGrid exactly as the server feeds its own (BallStep: contact
-- x/z, horizontal distance since the last sample, on snow or deep snow). The path is cut into
-- pieces, and each piece belongs to the grid cell the contact point was in. A piece is visible
-- only while the grid marks that cell as track AND for at most TrackRegrowTime after it was
-- laid, so the visible track is the logical track (AC2, AC3): the cell under the ball is never
-- shown, and nothing outlives the logical track. Nothing here creates an Instance.
--
-- At a cell change the path is split where it leaves the old cell and enters the new one, so a
-- piece lies inside its own cell. The only exception is the grid's hysteresis: a ball that dips
-- up to TrackCellHysteresis past a border and comes back stays in its cell, and so does its piece.
--
-- A sample with `draw` false (the ball is on the square floor, ADR 0024) still goes into the grid
-- as the server sees it, so the grid stays the server's, but nothing is drawn there.
--
-- Head (round 2): the current cell's pieces stay hidden until the grid marks it, so `head` gives
-- every frame one piece from where the path entered that cell to `gap` short of the contact
-- point. It ends behind the ball and shrinks with it when the ball turns back, so the ball never
-- rolls onto it (the server still grows the ball in this cell, AC3).

export type Piece = {
	key: number, -- TrackGrid cell key
	cellX: number, -- that cell's coordinates (cell size Config.Ball.TrackCellSize)
	cellZ: number,
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	nx: number, -- ground normal at the end point
	ny: number,
	nz: number,
	width: number,
	firstAt: number,
	lastAt: number, -- the piece disappears TrackRegrowTime after this
	dirty: boolean, -- geometry changed since the renderer last drew it
	handle: any, -- the renderer's object while drawn (TrackPieces), else nil
}

export type Head = {
	x0: number,
	y0: number,
	z0: number,
	x1: number,
	y1: number,
	z1: number,
	nx: number,
	ny: number,
	nz: number,
	width: number,
}

export type Sample = {
	x: number, -- ball centre x/z = contact point on the ground plane (BallStep uses the same)
	y: number, -- ground height at the contact point
	z: number,
	nx: number,
	ny: number,
	nz: number,
	now: number,
	onSnow: boolean, -- the server's surface rule: Snow or DeepSnow under the ball
	draw: boolean, -- false where the track is never shown (the square floor)
	width: number,
}

export type TrackPath = {
	-- Returns what the grid says for this sample: on the own track (the server's growth block
	-- `Track` for the same position, ADR 0002).
	sample: (s: Sample) -> boolean,
	breakPath: () -> (),
	clear: () -> (),
	isVisible: (piece: Piece, now: number) -> boolean,
	length: (piece: Piece) -> number,
	prune: (now: number, cap: number, onRemove: (piece: Piece) -> ()) -> (),
	pieces: () -> { Piece },
	breaks: () -> number,
	laid: () -> number, -- pieces started so far (only goes up)
	cellCount: () -> number, -- cells the grid marks as track
	-- The last sample was drawn and its cell is marked: the ball is on visible track (AC3 check).
	onVisibleTrack: (now: number) -> boolean,
	-- The head from the current cell's start to (x, y, z), `gap` short of it, or nil (no drawn
	-- path now, shorter than the gap, or longer than `maxLength`). Reuses one table.
	head: (x: number, y: number, z: number, gap: number, maxLength: number) -> Head?,
}

local EDGE = 1e-6 -- slack for points lying exactly on a cell border

local TrackPathModule = {}

-- Parameters [enter, leave] of the segment a -> b inside cell (cellX, cellZ), or nil when it
-- misses the cell (Liang-Barsky on the ground plane).
function TrackPathModule.clip(
	size: number,
	cellX: number,
	cellZ: number,
	ax: number,
	az: number,
	bx: number,
	bz: number
): (number?, number?)
	local minX, minZ = cellX * size - EDGE, cellZ * size - EDGE
	local maxX, maxZ = minX + size + 2 * EDGE, minZ + size + 2 * EDGE
	local dx, dz = bx - ax, bz - az
	local enter, leave = 0, 1
	for _, edge in { { -dx, ax - minX }, { dx, maxX - ax }, { -dz, az - minZ }, { dz, maxZ - az } } do
		local p, q = edge[1], edge[2]
		if p == 0 then
			if q < 0 then
				return nil, nil
			end
		else
			local r = q / p
			if p < 0 then
				enter = math.max(enter, r)
			else
				leave = math.min(leave, r)
			end
		end
	end
	if enter > leave then
		return nil, nil
	end
	return enter, leave
end

-- `grid` is a fresh TrackGrid.new(Config.Ball); `trail` Config/BallTrail; `ball` Config/Ball.
function TrackPathModule.new(
	grid: any,
	trail: any,
	ball: any,
	isJump: (distance: number, elapsed: number) -> boolean
): TrackPath
	local regrow = ball.TrackRegrowTime
	local size = ball.TrackCellSize
	local minStep = ball.MinDistancePerSample
	local bendCos = math.cos(math.rad(trail.TrackPieceBendDegrees))
	local clip = TrackPathModule.clip
	local list: { Piece } = {}
	local open: Piece? = nil
	local breakCount = 0
	local laidCount = 0

	-- Last sample, for the grid's rolled distance (the server's lastPosition).
	local lastX: number?, lastZ: number, lastAt: number = nil, 0, 0
	-- Last point the path recorded and the grid cell it was in; nil = the next piece starts
	-- fresh at the next sample.
	local pathX: number?, pathY: number, pathZ: number = nil, 0, 0
	local pathKey: number? = nil
	-- The grid's current cell and its coordinates: the grid enters the cell of the sample that
	-- moved it (TrackGrid.advance), so the coordinates are taken from that sample.
	local cellKey: number? = nil
	local cellX, cellZ = 0, 0
	-- Where the head starts: the point where the path entered the grid's current cell, or the
	-- first drawn point after a break. nil while nothing is drawn.
	local headX: number?, headY: number, headZ: number = nil, 0, 0
	local drawn = false -- the last sample was on snow, off the floor and in a cell
	local headPiece: Head = { x0 = 0, y0 = 0, z0 = 0, x1 = 0, y1 = 0, z1 = 0, nx = 0, ny = 1, nz = 0, width = 0 }

	local function breakPath()
		open = nil
		pathX = nil
		lastX = nil
		headX = nil
		breakCount += 1
	end

	local function startPiece(s: Sample, fromX: number, fromY: number, fromZ: number)
		local piece: Piece = {
			key = cellKey :: number,
			cellX = cellX,
			cellZ = cellZ,
			x0 = fromX,
			y0 = fromY,
			z0 = fromZ,
			x1 = s.x,
			y1 = s.y,
			z1 = s.z,
			nx = s.nx,
			ny = s.ny,
			nz = s.nz,
			width = s.width,
			firstAt = s.now,
			lastAt = s.now,
			dirty = true,
			handle = nil,
		}
		table.insert(list, piece)
		open = piece
		laidCount += 1
	end

	local function setEnd(piece: Piece, x: number, y: number, z: number)
		piece.x1, piece.y1, piece.z1 = x, y, z
		piece.dirty = true
	end

	local function canExtend(piece: Piece, s: Sample): boolean
		if piece.key ~= cellKey or math.abs(s.width - piece.width) > piece.width * trail.TrackPieceWidthStep then
			return false
		end
		local dx, dz = piece.x1 - piece.x0, piece.z1 - piece.z0
		local sx, sz = s.x - piece.x1, s.z - piece.z1
		if math.sqrt((s.x - piece.x0) ^ 2 + (s.z - piece.z0) ^ 2) > trail.TrackPieceMaxLength then
			return false
		end
		local pieceLength, stepLength = math.sqrt(dx * dx + dz * dz), math.sqrt(sx * sx + sz * sz)
		if pieceLength < minStep or stepLength < minStep then
			return true
		end
		return (dx * sx + dz * sz) / (pieceLength * stepLength) >= bendCos
	end

	-- The ball changed cell: end the open piece where the path leaves its cell, and return where
	-- the next piece starts, the point where the path enters the new cell.
	local function splitAtBorder(s: Sample): (number, number, number)
		local fromX, fromY, fromZ = pathX :: number, pathY, pathZ
		local piece = open
		if piece then
			-- A piece that ran into the hysteresis band is cut back to its cell's border.
			local _, leave = clip(size, piece.cellX, piece.cellZ, piece.x0, piece.z0, piece.x1, piece.z1)
			if leave and leave < 1 then
				local t = leave
				fromX = piece.x0 + (piece.x1 - piece.x0) * t
				fromY = piece.y0 + (piece.y1 - piece.y0) * t
				fromZ = piece.z0 + (piece.z1 - piece.z0) * t
				setEnd(piece, fromX, fromY, fromZ)
			else
				-- Otherwise the step from the last point leaves the old cell on its way.
				local _, out = clip(size, piece.cellX, piece.cellZ, fromX, fromZ, s.x, s.z)
				if out and out > 0 and out < 1 then
					fromX, fromY, fromZ =
						fromX + (s.x - fromX) * out, fromY + (s.y - fromY) * out, fromZ + (s.z - fromZ) * out
					setEnd(piece, fromX, fromY, fromZ)
				end
			end
		end
		-- Across a corner the step passes a third cell first; that bit is not drawn.
		local enter = clip(size, cellX, cellZ, fromX, fromZ, s.x, s.z)
		if enter and enter > 0 then
			fromX, fromY, fromZ =
				fromX + (s.x - fromX) * enter, fromY + (s.y - fromY) * enter, fromZ + (s.z - fromZ) * enter
		end
		return fromX, fromY, fromZ
	end

	local function sample(s: Sample): boolean
		local rolled = 0
		local previousX = lastX
		if previousX ~= nil then
			rolled = math.sqrt((s.x - previousX) ^ 2 + (s.z - lastZ) ^ 2)
			if isJump(rolled, s.now - lastAt) then
				-- A server move: the server reset its lastPosition there, so nothing was rolled.
				breakPath()
				rolled = 0
			end
		end
		lastX, lastZ, lastAt = s.x, s.z, s.now

		local onTrack = grid.advance(s.x, s.z, s.now, rolled, s.onSnow)
		local key = grid.currentCell()
		if key ~= cellKey then
			cellKey = key
			cellX, cellZ = math.floor(s.x / size), math.floor(s.z / size)
		end
		drawn = s.onSnow and s.draw and key ~= nil
		if not drawn then
			open = nil
			pathX = nil
			headX = nil
			return onTrack
		end
		if pathX == nil then
			-- First drawn point after a break, other ground or the start: nothing drawn yet.
			pathX, pathY, pathZ, pathKey = s.x, s.y, s.z, key
			headX, headY, headZ = s.x, s.y, s.z
			open = nil
			return onTrack
		end
		if math.sqrt((s.x - pathX :: number) ^ 2 + (s.z - pathZ) ^ 2) < minStep then
			return onTrack -- standing or solver jitter
		end
		local current = open
		if current and canExtend(current, s) then
			setEnd(current, s.x, s.y, s.z)
			current.nx, current.ny, current.nz = s.nx, s.ny, s.nz
			current.lastAt = s.now
		elseif pathKey ~= key then
			-- The step left the cell of the last point (with or without an open piece there):
			-- the new piece starts where the step enters the current cell.
			local fromX, fromY, fromZ = splitAtBorder(s)
			startPiece(s, fromX, fromY, fromZ)
			headX, headY, headZ = fromX, fromY, fromZ
		else
			startPiece(s, pathX :: number, pathY, pathZ)
		end
		pathX, pathY, pathZ, pathKey = s.x, s.y, s.z, key
		return onTrack
	end

	local function length(piece: Piece): number
		return math.sqrt((piece.x1 - piece.x0) ^ 2 + (piece.y1 - piece.y0) ^ 2 + (piece.z1 - piece.z0) ^ 2)
	end

	local function isVisible(piece: Piece, now: number): boolean
		if now >= piece.lastAt + regrow or length(piece) < trail.TrackPieceMinLength then
			return false
		end
		local backAt = grid.backAt(piece.key)
		return backAt ~= nil and backAt > now
	end

	-- Drops expired pieces, pieces whose cell was left without becoming track, and the oldest
	-- ones over `cap`. `onRemove` lets the renderer take its object back.
	local function prune(now: number, cap: number, onRemove: (piece: Piece) -> ())
		local current = grid.currentCell()
		local overflow = #list - cap
		local kept: { Piece } = {}
		for index, piece in list do
			local backAt = grid.backAt(piece.key)
			local waiting = piece.key == current
			local expired = now >= piece.lastAt + regrow
			local lost = not waiting and (backAt == nil or backAt <= now)
			if index <= overflow or expired or lost then
				if piece == open then
					open = nil
					pathX = nil
					headX = nil
				end
				onRemove(piece)
			else
				table.insert(kept, piece)
			end
		end
		if #kept ~= #list then
			table.clear(list)
			table.move(kept, 1, #kept, 1, list)
		end
	end

	local function clear()
		grid.clear()
		open = nil
		pathX = nil
		lastX = nil
		cellKey = nil
		headX = nil
		drawn = false
	end

	local function onVisibleTrack(now: number): boolean
		local key = grid.currentCell()
		local backAt = if key ~= nil then grid.backAt(key) else nil
		return drawn and backAt ~= nil and backAt > now
	end

	local function head(x: number, y: number, z: number, gap: number, maxLength: number): Head?
		local fromX = headX
		if fromX == nil then
			return nil
		end
		local dx, dy, dz = x - fromX, y - headY, z - headZ
		local flat = math.sqrt(dx * dx + dz * dz)
		if flat > maxLength or flat - gap < trail.TrackPieceMinLength then
			return nil
		end
		local t = (flat - gap) / flat
		headPiece.x0, headPiece.y0, headPiece.z0 = fromX, headY, headZ
		headPiece.x1, headPiece.y1, headPiece.z1 = fromX + dx * t, headY + dy * t, headZ + dz * t
		return headPiece
	end

	return table.freeze({
		sample = sample,
		breakPath = breakPath,
		clear = clear,
		isVisible = isVisible,
		length = length,
		prune = prune,
		pieces = function(): { Piece }
			return list
		end,
		breaks = function(): number
			return breakCount
		end,
		laid = function(): number
			return laidCount
		end,
		cellCount = function(): number
			return grid.cellCount()
		end,
		onVisibleTrack = onVisibleTrack,
		head = head,
	})
end

return table.freeze(TrackPathModule)
