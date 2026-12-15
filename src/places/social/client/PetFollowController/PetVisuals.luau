--!strict
-- Which look a following pet gets (#172, ADR 0013): the uploaded mesh or the placeholder ball.
-- Pure: Config.Pets.Models in, a mesh spec or a reason out, so the choice is tested headless.
-- The template generator (tools/pets) uses the same choice, so the file holds a template exactly
-- for the pets the client expects one for.
--
-- A pet shows its mesh only when everything it needs is in Config: the mesh ID of the version
-- (own pet = Full, foreign pet = Light), the texture ID and the box data of that version. Anything
-- missing keeps the placeholder instead of an untextured or misplaced mesh, and never errors.

export type Spec = {
	version: string, -- "Full" | "Light"
	meshId: number,
	textureId: number,
	centre: { number }, -- box centre relative to the pet's origin (bottom centre of the body)
	size: { number }, -- box size petkit built: the Size of the template MeshPart
}

local PetVisuals = {}

-- Name of the generated template folder (child of the controller module) and of its file.
-- Inside: one Folder per catalogue key with the MeshParts `Full` and `Light`.
PetVisuals.TemplatesName = "PetTemplates"

-- Why a pet shows the placeholder (diagnostic attribute `VisualReason`).
PetVisuals.Reasons = table.freeze({
	NoModel = "NoModel", -- the kind has no entry in Config.Pets.Models.Kinds
	NoMesh = "NoMesh", -- the mesh ID of the needed version is missing
	NoTexture = "NoTexture", -- the texture ID is missing
	NoBox = "NoBox", -- centre or size of the needed version is missing
	NoTemplate = "NoTemplate", -- Config is complete, but the template file has no such MeshPart
})

-- Roblox asset IDs are positive whole numbers; anything else counts as missing.
function PetVisuals.isAssetId(value: any): boolean
	return type(value) == "number" and value > 0 and value % 1 == 0
end

local function isTriple(value: any): boolean
	if type(value) ~= "table" or #value ~= 3 then
		return false
	end
	for _, number in value do
		if type(number) ~= "number" or number ~= number then
			return false
		end
	end
	return true
end

function PetVisuals.versionFor(simplified: boolean): string
	return if simplified then "Light" else "Full"
end

-- The mesh spec of `kind`, or nil and the reason when the pet keeps its placeholder.
function PetVisuals.choose(models: any, kind: string, simplified: boolean): (Spec?, string)
	local reasons = PetVisuals.Reasons
	local entry = if type(models) == "table" and type(models.Kinds) == "table" then models.Kinds[kind] else nil
	if type(entry) ~= "table" then
		return nil, reasons.NoModel
	end
	local version = PetVisuals.versionFor(simplified)
	local meshId = if type(entry.MeshIds) == "table" then entry.MeshIds[version] else nil
	if not PetVisuals.isAssetId(meshId) then
		return nil, reasons.NoMesh
	end
	if not PetVisuals.isAssetId(entry.TextureId) then
		return nil, reasons.NoTexture
	end
	local box = entry[version]
	if type(box) ~= "table" or not isTriple(box.Centre) or not isTriple(box.Size) then
		return nil, reasons.NoBox
	end
	return {
		version = version,
		meshId = meshId,
		textureId = entry.TextureId,
		centre = box.Centre,
		size = box.Size,
	},
		""
end

return table.freeze(PetVisuals)
