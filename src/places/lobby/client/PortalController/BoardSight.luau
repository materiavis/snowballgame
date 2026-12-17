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
	toCamera: (position: Vector3) -> Vector3, -- camera space: x right, y up, z backwards
}
export type Board = {
	key: any,
	state: string, -- of PortalText.Board
	position: Vector3, -- of the adornee
	offset: number, -- studs from there up to the lower edge (BillboardGui.StudsOffset.Y)
}

type Shape = { key: any, rank: number, near: number, x: number, y: number, width: number, height: number }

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

-- The keys of the boards that have to hide. `hidden` is the last answer: a board comes back only with
-- some air, and equals keep their order, so nothing flickers at the limit.
function BoardSight.hidden(view: View, boards: { Board }, hidden: { [any]: boolean }, config: any): { [any]: boolean }
	local scale = pixelsPerStud(view.height, view.fieldOfView)
	local limit = BoardSight.limit(view.height, view.fieldOfView, config)
	local shapes: { Shape } = {}
	for _, board in boards do
		local at = view.toCamera(board.position)
		local depth = -at.Z
		-- Behind the camera, or so far away that it is not drawn: it covers nothing.
		if depth > 0 and at.Magnitude <= BoardSight.maxDistance(board.state, limit, config) then
			local stud = scale / math.clamp(depth, config.DistanceLowerLimit, limit)
			local air = stud * (if hidden[board.key] then config.AirBack else config.Air)
			table.insert(shapes, {
				key = board.key,
				rank = RANK[board.state] or 1,
				near = if hidden[board.key] then at.Magnitude * config.KeepOrder else at.Magnitude,
				x = at.X * scale / depth - config.WidthStuds * stud / 2 - air,
				y = (at.Y + board.offset) * scale / depth - air,
				width = config.WidthStuds * stud + 2 * air,
				height = config.HeightStuds * stud + 2 * air,
			})
		end
	end
	table.sort(shapes, function(a: Shape, b: Shape): boolean
		return if a.rank ~= b.rank then a.rank < b.rank else a.near < b.near
	end)
	local result: { [any]: boolean } = {}
	local shown: { Shape } = {}
	for _, shape in shapes do
		for _, other in shown do
			if
				shape.x < other.x + other.width
				and other.x < shape.x + shape.width
				and shape.y < other.y + other.height
				and other.y < shape.y + shape.height
			then
				result[shape.key] = true
				break
			end
		end
		if not result[shape.key] then
			table.insert(shown, shape)
		end
	end
	return result
end

return table.freeze(BoardSight)
