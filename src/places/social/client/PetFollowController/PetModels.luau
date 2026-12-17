--!strict
-- The look of a following pet (ADR 0013, #172): a Clone of its template MeshPart from the
-- generated template folder (PetTemplates, built from Config.Pets.Models by tools/pets). A pet
-- without a template (IDs or box missing in Config, or the template missing in the file) shows
-- the placeholder instead, a ball in its rarity colour, and nothing errors. Client-only parts:
-- anchored, no collision, no touch, no queries and no shadow, so they never touch physics,
-- raycasts or the ball (ADR 0002) and stay cheap on phones.
--
-- Every part is placed relative to the pet's origin: on the ground, bottom centre of the body,
-- looking along -Z. Full and light mesh share that origin (petkit), so both stand at the same
-- height although their boxes differ (sparkles).
--
-- Own pets (detailed): the full mesh, or body and head, and a small name label with stars.
-- Foreign pets (simplified, ADR 0003 R2): the light mesh, or one part, no label.
-- Model attributes: Kind, Owner, Simplified; in Studio at PlaceId 0 also Visual, VisualReason,
-- MeshVersion and MeshId (playtest handles, ADR 0013).

export type Visual = {
	model: Model,
	parts: { BasePart }, -- moved together; parts[1] is the body
	offsets: { CFrame }, -- each part relative to the pet's origin
}

export type MeshSpec = {
	version: string,
	meshId: number,
	centre: { number },
}

local PetVisuals = require(script.Parent:WaitForChild("PetVisuals"))

local PetModels = {}

-- Reported when Config has everything for a mesh but the template folder has no such MeshPart.
local NO_TEMPLATE = PetVisuals.Reasons.NoTemplate

local function ball(name: string, size: number, colour: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size, size)
	part.Color = colour
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	return part
end

export type Options = {
	uid: string,
	kind: string,
	owner: number,
	simplified: boolean,
	colour: Color3, -- readable rarity tone, for the label
	fill: Color3, -- full rarity hue, for the placeholder body
	labelText: string?, -- own pets: "Snow Hare ★"
	follow: any, -- Config.Pets.Follow
	models: any, -- Config.Pets.Models
	templates: Instance?, -- the generated template folder
	mesh: MeshSpec?, -- what Config says this pet shows (PetVisuals.choose)
	reason: string, -- without `mesh`: why (PetVisuals.Reasons)
	diagnostics: boolean, -- Studio at PlaceId 0
}

-- The template MeshPart of a kind and version ("Full" / "Light"), if the folder has it.
function PetModels.template(templates: Instance?, kind: string, version: string): MeshPart?
	local folder = if templates then templates:FindFirstChild(kind) else nil
	local part = if folder then folder:FindFirstChild(version) else nil
	return if part and part:IsA("MeshPart") then part else nil
end

local function nameLabel(options: Options, adornee: BasePart, lift: number)
	if options.labelText == nil then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameLabel"
	gui.Adornee = adornee
	gui.Size = UDim2.fromOffset(120, 24)
	gui.StudsOffsetWorldSpace = Vector3.new(0, lift, 0)
	gui.MaxDistance = options.follow.LabelMaxDistance
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = options.labelText
	label.TextScaled = true
	label.TextColor3 = options.colour
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.Parent = gui
	gui.Parent = adornee.Parent
end

local function placeholder(options: Options, model: Model): Visual
	local follow = options.follow
	if options.simplified then
		local body = ball("Body", follow.ForeignBodySize, options.fill)
		body.Parent = model
		model.PrimaryPart = body
		return { model = model, parts = { body }, offsets = { CFrame.new(0, follow.ForeignBodySize / 2, 0) } }
	end

	local bodySize, headSize = follow.OwnBodySize, follow.OwnHeadSize
	local body = ball("Body", bodySize, options.fill)
	body.Parent = model
	local bodyOffset = CFrame.new(0, bodySize / 2, 0)
	local headOffset = bodyOffset * CFrame.new(0, (bodySize + headSize) * 0.4, -bodySize * 0.15)
	local head = ball("Head", headSize, options.fill:Lerp(Color3.new(1, 1, 1), 0.25))
	head.Parent = model
	model.PrimaryPart = body
	nameLabel(options, head, headSize)
	return { model = model, parts = { body, head }, offsets = { bodyOffset, headOffset } }
end

function PetModels.create(options: Options): Visual
	local model = Instance.new("Model")
	model.Name = options.uid
	model:SetAttribute("Kind", options.kind)
	model:SetAttribute("Owner", options.owner)
	model:SetAttribute("Simplified", options.simplified)

	local mesh = options.mesh
	local template = if mesh then PetModels.template(options.templates, options.kind, mesh.version) else nil
	if options.diagnostics then
		model:SetAttribute("Visual", if template then "Mesh" else "Placeholder")
		model:SetAttribute("VisualReason", if template then "" elseif mesh then NO_TEMPLATE else options.reason)
		model:SetAttribute("MeshVersion", if mesh then mesh.version else "")
		model:SetAttribute("MeshId", if mesh then mesh.meshId else 0)
	end
	if mesh == nil or template == nil then
		return placeholder(options, model)
	end

	local part = template:Clone()
	part.Name = "Body"
	part.Parent = model
	model.PrimaryPart = part
	nameLabel(options, part, part.Size.Y / 2 + options.models.LabelGap)
	-- A MeshPart sits at the centre of its box; the pet is placed by its origin. petkit's front is
	-- +Z and the pet looks along -Z, so the box centre is mirrored in X and Z (half a turn). The
	-- yaw then only turns the mesh on the spot: a wrong value shows a pet looking the wrong way,
	-- never a pet standing in the wrong place.
	local offset = CFrame.new(-mesh.centre[1], mesh.centre[2], -mesh.centre[3])
		* CFrame.Angles(0, math.rad(options.models.YawDegrees), 0)
	return { model = model, parts = { part }, offsets = { offset } }
end

return table.freeze(PetModels)
