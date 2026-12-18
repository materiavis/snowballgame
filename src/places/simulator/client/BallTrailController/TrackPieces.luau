--!strict
-- Draws the visible pieces of a TrackPath (#236, ADR 0024). Each piece is a thin anchored Part
-- the client creates itself, so nothing replicates and only this player sees it (owner decision
-- Q1). CanTouch is off: no touch events. CanQuery is off too, but Roblox ignores CanQuery while
-- CanCollide is on, so rays and spatial queries still hit a piece; the track's own ground ray
-- excludes the folder (GroundProbe, correction round 2). Simulator code never switches
-- CanCollide off (ADR 0002); instead a piece is in the collision group `collisionGroup`
-- (Config.Ball.CollisionGroups.Balls), which collides only with Default, the anchored world. On
-- this client the own ball (OwnBall), the own character (OwnCharacter), other characters and
-- other balls never touch a piece.
-- A Part, not a HandleAdornment, so the scene lighting and fog apply (AC11, lighting of PR #200).
-- Parts are pooled: at most `cap` exist, and a hidden one (fully transparent) goes back to the
-- pool instead of being destroyed. One more Part, outside the pool, is the head (TrackPath.head),
-- redrawn every frame.

export type Stats = {
	visible: number,
	oldestAge: number, -- seconds since the oldest visible piece was last extended
	longest: number, -- studs, the longest visible piece (a streak across the map would show here)
}

export type TrackPieces = {
	sync: (path: any, now: number, cap: number) -> Stats,
	-- Draws the head (TrackPath.Head) or hides it (nil); returns its length.
	drawHead: (head: any?) -> number,
	release: (piece: any) -> (),
	created: () -> number,
}

local HIDDEN = 1 -- transparency of a pooled part

local TrackPiecesModule = {}

local function materialOf(name: any): Enum.Material
	local ok, material = pcall(function(): any
		return (Enum.Material :: any)[name]
	end)
	if ok and typeof(material) == "EnumItem" then
		return material
	end
	warn(`[BallTrailController] TrackMaterial {name} is no Enum.Material, using SmoothPlastic`)
	return Enum.Material.SmoothPlastic
end

function TrackPiecesModule.new(parent: Instance, trail: any, collisionGroup: string): TrackPieces
	local colour = Color3.fromRGB(trail.TrackColorRGB[1], trail.TrackColorRGB[2], trail.TrackColorRGB[3])
	local material = materialOf(trail.TrackMaterial)
	local free: { BasePart } = {}
	local created = 0
	local stats: Stats = { visible = 0, oldestAge = 0, longest = 0 }

	local headPart: BasePart? = nil

	local function newPart(): BasePart
		local piece = Instance.new("Part")
		piece.Name = "TrackPiece"
		piece.Anchored = true
		piece.CollisionGroup = collisionGroup
		piece.CanQuery = false
		piece.CanTouch = false
		piece.CastShadow = false
		piece.Material = material
		piece.Color = colour
		piece.TopSurface = Enum.SurfaceType.Smooth
		piece.BottomSurface = Enum.SurfaceType.Smooth
		piece.Transparency = HIDDEN
		piece.Parent = parent
		return piece
	end

	local function acquire(cap: number): BasePart?
		local part = table.remove(free)
		if part then
			return part
		end
		if created >= cap then
			return nil
		end
		created += 1
		return newPart()
	end

	local function release(piece: any)
		local part = piece.handle :: BasePart?
		if part then
			part.Transparency = HIDDEN
			piece.handle = nil
			table.insert(free, part)
		end
	end

	local function draw(part: BasePart, piece: any, length: number)
		local dx, dy, dz = piece.x1 - piece.x0, piece.y1 - piece.y0, piece.z1 - piece.z0
		local direction = Vector3.new(dx, dy, dz) / length
		local up = Vector3.new(piece.nx, piece.ny, piece.nz)
		if up.Magnitude < 1e-3 or math.abs(direction:Dot(up.Unit)) > 0.99 then
			up = Vector3.yAxis
		end
		up = up.Unit
		local lift = trail.TrackLift + trail.TrackThickness / 2
		local centre = Vector3.new(piece.x0 + dx / 2, piece.y0 + dy / 2, piece.z0 + dz / 2) + up * lift
		part.Size = Vector3.new(piece.width, trail.TrackThickness, length + piece.width * trail.TrackOverlapPerWidth)
		part.CFrame = CFrame.lookAt(centre, centre + direction, up)
	end

	-- Shows exactly the pieces the path calls visible now, hides the rest.
	local function sync(path: any, now: number, cap: number): Stats
		local visible, oldest, longest = 0, 0, 0
		for _, piece in path.pieces() do
			local show = path.isVisible(piece, now)
			local part = piece.handle :: BasePart?
			local fresh = false
			if show and part == nil then
				part = acquire(cap)
				piece.handle = part
				piece.dirty = true
				fresh = true
			end
			if show and part then
				local length = path.length(piece)
				if piece.dirty then
					draw(part, piece, length)
					piece.dirty = false
				end
				if fresh then
					part.Transparency = trail.TrackTransparency
				end
				visible += 1
				oldest = math.max(oldest, now - piece.lastAt)
				longest = math.max(longest, length)
			elseif not show and part then
				release(piece)
			end
		end
		stats.visible, stats.oldestAge, stats.longest = visible, oldest, longest
		return stats
	end

	local function drawHead(head: any?): number
		if head == nil then
			if headPart then
				headPart.Transparency = HIDDEN
			end
			return 0
		end
		local part = headPart or newPart()
		if headPart == nil then
			part.Name = "TrackHead"
			headPart = part
		end
		local length = math.sqrt((head.x1 - head.x0) ^ 2 + (head.y1 - head.y0) ^ 2 + (head.z1 - head.z0) ^ 2)
		draw(part, head, length)
		part.Transparency = trail.TrackTransparency
		return length
	end

	return table.freeze({
		sync = sync,
		drawHead = drawHead,
		release = release,
		created = function(): number
			return created
		end,
	})
end

return table.freeze(TrackPiecesModule)
