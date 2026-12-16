--!strict
-- Draws the visible pieces of a TrackPath (#236, ADR 0019). Each piece is a flat
-- BoxHandleAdornment on the Terrain (identity frame, so its CFrame is a world CFrame): no
-- physics, no collision, not hit by any raycast, and nothing replicates. Adornments are pooled;
-- at most `cap` exist, and a hidden one goes back to the pool instead of being destroyed.

export type Stats = {
	visible: number,
	oldestAge: number, -- seconds since the oldest visible piece was last extended
	longest: number, -- studs, the longest visible piece (a streak across the map would show here)
}

export type TrackPieces = {
	sync: (path: any, now: number, cap: number) -> Stats,
	release: (piece: any) -> (),
}

local TrackPiecesModule = {}

function TrackPiecesModule.new(parent: Instance, trail: any): TrackPieces
	local colour = Color3.fromRGB(trail.TrackColorRGB[1], trail.TrackColorRGB[2], trail.TrackColorRGB[3])
	local free: { BoxHandleAdornment } = {}
	local created = 0
	local stats: Stats = { visible = 0, oldestAge = 0, longest = 0 }

	local function acquire(cap: number): BoxHandleAdornment?
		local adornment = table.remove(free)
		if adornment then
			return adornment
		end
		if created >= cap then
			return nil
		end
		created += 1
		local box = Instance.new("BoxHandleAdornment")
		box.Name = "TrackPiece"
		box.Adornee = workspace.Terrain
		box.AlwaysOnTop = false
		box.Color3 = colour
		box.Transparency = trail.TrackTransparency
		box.Visible = false
		box.Parent = parent
		return box
	end

	local function release(piece: any)
		local box = piece.handle :: BoxHandleAdornment?
		if box then
			box.Visible = false
			piece.handle = nil
			table.insert(free, box)
		end
	end

	local function draw(box: BoxHandleAdornment, piece: any, length: number)
		local dx, dy, dz = piece.x1 - piece.x0, piece.y1 - piece.y0, piece.z1 - piece.z0
		local direction = Vector3.new(dx, dy, dz) / length
		local up = Vector3.new(piece.nx, piece.ny, piece.nz)
		if up.Magnitude < 1e-3 or math.abs(direction:Dot(up.Unit)) > 0.99 then
			up = Vector3.yAxis
		end
		up = up.Unit
		local lift = trail.TrackLift + trail.TrackThickness / 2
		local centre = Vector3.new(piece.x0 + dx / 2, piece.y0 + dy / 2, piece.z0 + dz / 2) + up * lift
		box.CFrame = CFrame.lookAt(centre, centre + direction, up)
		box.Size = Vector3.new(piece.width, trail.TrackThickness, length + piece.width * trail.TrackOverlapPerWidth)
	end

	-- Shows exactly the pieces the path calls visible now, hides the rest.
	local function sync(path: any, now: number, cap: number): Stats
		local visible, oldest, longest = 0, 0, 0
		for _, piece in path.pieces() do
			local show = path.isVisible(piece, now)
			local box = piece.handle :: BoxHandleAdornment?
			local fresh = false
			if show and box == nil then
				box = acquire(cap)
				piece.handle = box
				piece.dirty = true
				fresh = true
			end
			if show and box then
				local length = path.length(piece)
				if piece.dirty then
					draw(box, piece, length)
					piece.dirty = false
				end
				if fresh then
					box.Visible = true
				end
				visible += 1
				oldest = math.max(oldest, now - piece.lastAt)
				longest = math.max(longest, length)
			elseif not show and box then
				release(piece)
			end
		end
		stats.visible, stats.oldestAge, stats.longest = visible, oldest, longest
		return stats
	end

	return table.freeze({
		sync = sync,
		release = release,
	})
end

return table.freeze(TrackPiecesModule)
