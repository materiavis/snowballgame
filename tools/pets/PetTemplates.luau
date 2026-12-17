--!strict
-- Builds the pet template file from Config.Pets.Models (#172, ADR 0013): per pet kind a `Full`
-- and a `Light` MeshPart with mesh, texture and size, ready to be cloned by the client. The pet
-- assets are restricted group assets; a script cannot load them at runtime in a local playtest,
-- finished MeshParts in the Place file load like the kit parts do.
--
-- Nothing here is typed in by hand: asset IDs and box sizes come from Config, and which kinds and
-- versions have everything they need is decided by the same PetVisuals.choose the client uses.
-- A kind or version with a missing mesh ID, texture ID or box gets no template; the client then
-- shows the placeholder.
--
-- Order in the file, fixed so the same Config always gives the same bytes: kinds by name (byte
-- order), then Full before Light.

local roblox = require("@lune/roblox")

local PetVisuals = require("../../src/places/social/client/PetFollowController/PetVisuals")

local Enum = (roblox :: any).Enum
local Instance = roblox.Instance
local Vector3 = roblox.Vector3

local PetTemplates = {}

-- The generated file sits in the controller's folder, so Rojo mounts it as a child of the
-- controller module in every Place that mounts the social client; no Place project names it.
PetTemplates.OutFile = `src/places/social/client/PetFollowController/{PetVisuals.TemplatesName}.rbxmx`
PetTemplates.Command = "lune run tools/pets/buildtemplates"

export type Result = {
	contents: string, -- the file, exactly as it belongs in OutFile
	built: { string }, -- "<Kind>.<Version>" in file order
	skipped: { string }, -- "<Kind>.<Version>: <reason>"
}

-- Asset IDs are whole numbers up to 2^53; %d keeps all digits (tostring may not).
local function assetUri(id: number): string
	return string.format("rbxassetid://%d", id)
end

-- Box collision fidelity: the parts never collide, so the cheapest shape is right and no
-- collision data of the mesh is needed. Lune 0.11 cannot write this one property to the XML
-- format ("Properties of type EnumItem cannot be encoded yet"), though it reads it. So it is
-- added to the serialised text, one line after CanTouch in every MeshPart, and the result is
-- read back: a Lune that writes the file differently fails here instead of writing a file
-- without the property.
local function withBoxFidelity(xml: string, meshParts: number): string
	local box = Enum.CollisionFidelity.Box
	local patched, count = string.gsub(
		xml,
		'(\n([ \t]*)<bool name="CanTouch">false</bool>)',
		`%1\n%2<token name="CollisionFidelity">{box.Value}</token>`
	)
	assert(count == meshParts, `expected {meshParts} MeshParts to patch, found {count}`)
	local read = 0
	for _, descendant in roblox.deserializeModel(patched)[1]:GetDescendants() do
		if descendant.ClassName == "MeshPart" then
			assert((descendant :: any).CollisionFidelity == box, `{descendant.Name}: collision fidelity not read back`)
			read += 1
		end
	end
	assert(read == meshParts, `expected {meshParts} MeshParts in the file, read {read}`)
	return patched
end

-- `models` is Config.Pets.Models.
function PetTemplates.make(models: any): Result
	local root = Instance.new("Folder")
	root.Name = PetVisuals.TemplatesName

	local kinds: { string } = {}
	for kind in models.Kinds do
		table.insert(kinds, kind)
	end
	table.sort(kinds)

	local built: { string } = {}
	local skipped: { string } = {}
	for _, kind in kinds do
		local folder = Instance.new("Folder")
		folder.Name = kind
		for _, simplified in { false, true } do
			local version = PetVisuals.versionFor(simplified)
			local spec, reason = PetVisuals.choose(models, kind, simplified)
			if spec == nil then
				table.insert(skipped, `{kind}.{version}: {reason}`)
				continue
			end
			local size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
			local part = Instance.new("MeshPart")
			part.Name = version
			part.MeshId = assetUri(spec.meshId)
			part.TextureID = assetUri(spec.textureId)
			-- The box petkit built: at this size the mesh is shown unscaled.
			part.InitialSize = size
			part.Size = size
			-- Client-only look (ADR 0013): never part of physics, raycasts or touches, no shadow.
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Massless = true
			part.Parent = folder
			table.insert(built, `{kind}.{version}`)
		end
		-- A kind without any template gets no empty folder.
		if #folder:GetChildren() > 0 then
			folder.Parent = root
		end
	end

	return {
		contents = withBoxFidelity(roblox.serializeModel({ root }, true), #built),
		built = built,
		skipped = skipped,
	}
end

return table.freeze(PetTemplates)
