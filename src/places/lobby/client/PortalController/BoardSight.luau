--!strict
-- Which portal boards show, and up to which distance they shrink (ADR 0027). Pure.
--
-- Far away a board keeps a size its text can be read at, while the portals move together on the
-- screen. So boards would cover each other. The rule: no shown board touches another one. An open
-- portal wins over a locked one and that over a closed one; between equals the nearer one wins.
-- This holds for any number of portals, also with several open ones, and from any side.

export type View = {
	height: number, -- of the viewport, in pixels
	fieldOfView: number, -- vertical, in degrees
	position: Vector3, -- of the camera. Where it looks does not matter, see `meet`.
}
export type Board = {
	key: any,
	state: string, -- of PortalText.Board
	position: Vector3, -- of the adornee
	offset: number, -- studs from there up to the lower edge (BillboardGui.StudsOffset.Y)
}

type Seen = { board: Board, away: Vector3, distance: number, rank: number, near: number, air: number }

local RANK = table.freeze({ Open = 1, Loading = 1, Locked = 2, Closed = 3 }) :: { [string]: number }

local BoardSight = {}

local function pixelsPerStud(height: number, fieldOfView: number): number -- one stud from the camera
	return height / (2 * math.tan(math.rad(fieldOfView / 2)))
end

-- BillboardGui.DistanceUpperLimit: from here on a stud of the board is StudPixels on the screen.
function BoardSight.limit(height: number, fieldOfView: number, config: any): number
	return math.max(config.DistanceLowerLimit, pixelsPerStud(height, fieldOfView) / config.StudPixels)
end

-- BillboardGui.MaxDistance. A board of a portal that does not open goes before two boards side by
-- side can touch.
function BoardSight.maxDistance(state: string, limit: number, config: any): number
	return if (RANK[state] or 1) > 1 then math.min(config.MaxDistance, config.ShutReach * limit) else config.MaxDistance
end

-- Whether two boards touch in a view that looks at the middle between them. There they are closest
-- together on the screen; toward its edges the distances grow faster than the boards. So what does not
-- touch here does not touch on the screen after a turn either, and turning never switches a board.
local function meet(one: Seen, two: Seen, scale: number, limit: number, config: any): boolean
	-- The camera stands in one of the portals: that board is all around it.
	if math.min(one.distance - one.air, two.distance - two.air) < config.WidthStuds / 2 then
		return true
	end
	local look = one.away / one.distance + two.away / two.distance
	if look.Magnitude < 1 then
		return false -- more than 120 degrees apart, never close on one screen
	end
	look /= look.Magnitude
	local level = math.sqrt(look.X * look.X + look.Z * look.Z)
	-- Right and up of that view. Straight up or down, any right will do.
	local rightX, rightZ = 1, 0
	if level > 1e-3 then
		rightX, rightZ = -look.Z / level, look.X / level
	end
	local upX, upY, upZ = -rightZ * look.Y, rightZ * look.X - rightX * look.Z, rightX * look.Y

	local function box(seen: Seen): (number, number, number, number) -- left, right, bottom, top
		local away = seen.away
		local depth = away.X * look.X + away.Y * look.Y + away.Z * look.Z
		local stud = scale / math.clamp(depth, config.DistanceLowerLimit, limit)
		local x = (away.X * rightX + away.Z * rightZ) * scale / depth
		local y = (away.X * upX + away.Y * upY + away.Z * upZ + seen.board.offset) * scale / depth
		local half, air = config.WidthStuds * stud / 2, seen.air * stud
		return x - half - air, x + half + air, y - air, y + config.HeightStuds * stud + air
	end
	local left1, right1, bottom1, top1 = box(one)
	local left2, right2, bottom2, top2 = box(two)
	return left1 < right2 and left2 < right1 and bottom1 < top2 and bottom2 < top1
end

-- The keys of the boards that have to hide, and the MaxDistance of the others. The first board by the
-- rule keeps the full reach, so one shows from far away also when no portal is open.
-- `hidden` is the last answer: a board comes back only with some air, and equals keep their order, so
-- nothing flickers at the limit.
function BoardSight.check(
	view: View,
	boards: { Board },
	hidden: { [any]: boolean },
	config: any
): ({ [any]: boolean }, { [any]: number })
	local scale = pixelsPerStud(view.height, view.fieldOfView)
	local limit = BoardSight.limit(view.height, view.fieldOfView, config)
	local seen: { Seen } = {}
	for _, board in boards do
		local away = board.position - view.position
		local distance = math.max(away.Magnitude, 1e-3)
		local wasHidden = hidden[board.key]
		table.insert(seen, {
			board = board,
			away = away,
			distance = distance,
			rank = RANK[board.state] or 1,
			near = if wasHidden then distance * config.KeepOrder else distance,
			air = if wasHidden then config.AirBack else config.Air,
		})
	end
	table.sort(seen, function(a: Seen, b: Seen): boolean
		return if a.rank ~= b.rank then a.rank < b.rank else a.near < b.near
	end)

	local result: { [any]: boolean } = {}
	local reach: { [any]: number } = {}
	local shown: { Seen } = {}
	for index, entry in seen do
		local key = entry.board.key
		local max = if index == 1 then config.MaxDistance else BoardSight.maxDistance(entry.board.state, limit, config)
		reach[key] = max
		-- Off, not only out of reach: Roblox would draw it as soon as it comes into reach, before the
		-- next check knows whether it covers another one.
		local hide = entry.distance > max * config.CountReach
		for _, other in shown do
			hide = hide or meet(entry, other, scale, limit, config)
		end
		if hide then
			result[key] = true
		else
			table.insert(shown, entry)
		end
	end
	return result, reach
end

return table.freeze(BoardSight)
