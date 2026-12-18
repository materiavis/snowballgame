--!strict
-- Studio-only test geometry of the visible track (switch BallTrailTestGeometry, #236, ADR 0024).
-- Only bound in Studio at PlaceId 0; the map files stay as they are. World 1's zones have only
-- Snow and DeepSnow, and the Placeholder's ice and grass lie behind the zone walls, so AC1 (no
-- track on ice and grass) is not reachable by walking. The square floor of #243 is not on main
-- yet, so the owner rule "no track and no dust on the plate" is not reachable either. Zone 1
-- has no free straight lane of that length (scale, stations, rocks), so the row lies on the
-- open Placeholder ground and BallService moves the target there.
--
-- One folder below Workspace.Map (the scope of the floor index, ADR 0009), from
-- Config.Map.TrailTest.Origin along -Z: flat patches tagged Ice, Grass and DeepSnow, then
-- a stand-in of the square floor: a Model named like a placed copy of the kit template, with an
-- invisible Foot (what shared/SquareFloor measures) and a grey disc. Simulator code never
-- switches collision off (ADR 0002), so the patches are sunk into the ground and stick out
-- PatchRise studs like the zone builder's deep snow patches. The kit's plate does not collide,
-- so rays pass it to the snow; a colliding part is hit by rays whatever its CanQuery (a Roblox
-- rule), which turned the ball's Surface to None on the first stand-in (round 2, F5). So the
-- Foot lies FloorSink under the ground top, and the disc is a CylinderHandleAdornment DiscRise
-- above it, which no ray and no physics sees: the ball rolls on the snow and the ground ray hits
-- the snow, as on the real plate. Sizes come from Config.Map.TrailTest.

local CollectionService = game:GetService("CollectionService")

local TrailTestGeometry = {}

local GROUND_RAY = 100 -- studs, the ray starts half of it above Origin

local function flatPart(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildFloor(parent: Instance, layout: any, centre: CFrame): Model
	local model = Instance.new("Model")
	model.Name = layout.FloorName
	local diameter, thickness = layout.FloorDiameter, layout.FloorThickness
	local foot = flatPart(model, "Foot", Vector3.new(diameter, thickness, diameter), centre)
	foot.CanQuery = false
	foot.Transparency = 1
	-- The look: a flat disc whose top is DiscRise above the ground. A cylinder adornment's axis
	-- is its Z axis, so it is turned 90° about X to lie flat.
	local disc = Instance.new("CylinderHandleAdornment")
	disc.Name = "Mesh"
	disc.Adornee = foot
	disc.Radius = diameter / 2
	disc.Height = thickness
	disc.CFrame = CFrame.new(0, layout.FloorSink + layout.DiscRise, 0) * CFrame.Angles(math.rad(90), 0, 0)
	local rgb = layout.FloorColorRGB
	disc.Color3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	disc.AlwaysOnTop = false
	disc.Parent = model
	model.PrimaryPart = foot
	model.Parent = parent
	return model
end

local function vector(v: Vector3): string
	return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

-- Builds the row (replacing an earlier one). Returns a line for the log and the start: on the
-- ground at Origin, facing along the row (-Z). `groundParams` is BallService's ground filter
-- (every ball and every character excluded).
function TrailTestGeometry.create(map: Instance, layout: any, groundParams: RaycastParams): (string, CFrame)
	TrailTestGeometry.remove(map, layout)
	local o = layout.Origin
	local above = Vector3.new(o[1], o[2] + GROUND_RAY / 2, o[3])
	local hit = workspace:Raycast(above, Vector3.new(0, -GROUND_RAY, 0), groundParams)
	local origin = Vector3.new(o[1], if hit then hit.Position.Y else o[2], o[3])
	local forward = Vector3.new(0, 0, -1)
	-- Forward is -Z in this frame.
	local frame = CFrame.lookAt(origin, origin + forward)

	local folder = Instance.new("Folder")
	folder.Name = layout.FolderName
	local along = layout.Start
	local names: { string } = {}
	for _, patch in layout.Patches do
		local lift = layout.PatchRise - layout.PatchThickness / 2
		local cframe = frame * CFrame.new(0, lift, -(along + layout.PatchLength / 2))
		local part = flatPart(
			folder,
			`{patch.Tag}Patch`,
			Vector3.new(layout.PatchWidth, layout.PatchThickness, layout.PatchLength),
			cframe
		)
		part.Material = (Enum.Material :: any)[patch.Material]
		CollectionService:AddTag(part, patch.Tag)
		table.insert(names, `{patch.Tag} {along}..{along + layout.PatchLength}`)
		along += layout.PatchLength + layout.PatchGap
	end
	local lift = -layout.FloorSink - layout.FloorThickness / 2
	local centre = frame * CFrame.new(0, lift, -(along + layout.FloorDiameter / 2))
	buildFloor(folder, layout, centre)
	folder.Parent = map
	local line = `built from {vector(origin)} along {vector(forward)}: {table.concat(names, ", ")} studs, `
		.. `then {layout.FloorName} centre={vector(centre.Position)} diameter={layout.FloorDiameter}`
	return line, frame
end

function TrailTestGeometry.remove(map: Instance?, layout: any)
	local existing = map and map:FindFirstChild(layout.FolderName)
	if existing then
		existing:Destroy()
	end
end

return table.freeze(TrailTestGeometry)
