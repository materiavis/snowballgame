--!strict
-- Writes world/kits/world1.rbxmx (asset round 2 of #142 and #144). Run from the repository root:
--   lune run tools/kit/world1/buildkit
-- Everything comes from two files: parts.json (the generator's templates, mesh sizes and boxes)
-- and upload-list.json (asset IDs a human uploaded). Nothing here is typed in by hand, so the kit
-- always matches the meshes and the upload. A template without an upload entry stays out of the
-- kit and is listed as waiting for upload; a template without a mesh (the find point marker) needs
-- no upload. The kit check runs before the file is written.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local KitContract = require("../KitContract")
local Rules = require("../../../src/shared/Config/WorldRules")

local Enum = (roblox :: any).Enum
local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local KIT = "world1"
local PARTS_FILE = `tools/kit/{KIT}/parts.json`
local UPLOAD_FILE = `tools/kit/{KIT}/upload-list.json`
local OUT_DIR = "world/kits"
local OUT_FILE = `{OUT_DIR}/{KIT}.rbxmx`

local function fail(text: string): never
	print(`buildkit: {text}`)
	process.exit(1)
	error(text)
end

local function vec3(value: any, what: string): any
	if type(value) ~= "table" or #value ~= 3 then
		fail(`{what} must be [x, y, z]`)
	end
	for _, n in value do
		if type(n) ~= "number" or n ~= n then
			fail(`{what} must hold numbers`)
		end
	end
	return Vector3.new(value[1], value[2], value[3])
end

-- Asset IDs are whole numbers up to 2^53; %d keeps all digits (tostring may not).
local function assetUri(id: number): string
	return string.format("rbxassetid://%d", id)
end

local parts = serde.decode("json", fs.readFile(PARTS_FILE))
local uploadList = serde.decode("json", fs.readFile(UPLOAD_FILE))
local uploads, uploadError = KitContract.uploadsFrom(uploadList)
if not uploads then
	fail(`{UPLOAD_FILE}: {uploadError}`)
end

local known: { [string]: boolean } = {}
for _, entry in parts.templates do
	known[entry.template] = true
end
for name in uploadList do
	if not known[name] then
		fail(`{UPLOAD_FILE}: {name} is not a template in {PARTS_FILE}`)
	end
end

local root = Instance.new("Folder")
root.Name = KIT

local waiting: { string } = {}
local built: { string } = {}

-- Collision and contact part: invisible, anchored box. It keeps the Part defaults CanCollide,
-- CanQuery and CanTouch on, because the game finds Obstacle parts by an overlap query and the
-- fixed obstacles must block. A box may turn them off (canCollide/canQuery/canTouch false): the
-- ScalePlate is a sell volume a ball enters, the find point foot is only a marker.
local function box(spec: any, template: string, parent: any): any
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Anchored = true
	part.Transparency = 1
	part.CastShadow = false
	part.Size = vec3(spec.size, `{template}.{spec.name}.size`)
	part.CFrame = CFrame.new(vec3(spec.position, `{template}.{spec.name}.position`))
	if spec.canCollide == false then
		part.CanCollide = false
	end
	if spec.canQuery == false then
		part.CanQuery = false
	end
	if spec.canTouch == false then
		part.CanTouch = false
	end
	for _, tag in spec.tags or {} do
		part:AddTag(tag)
	end
	-- Sorted, so the attribute order in the file never depends on table order.
	local names = {}
	for name in spec.attributes or {} do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		part:SetAttribute(name, spec.attributes[name])
	end
	part.Parent = parent
	return part
end

for _, entry in parts.templates do
	local name: string = entry.template
	local hasMesh = entry.mesh ~= nil
	local upload = uploadList[name]
	if hasMesh and upload == nil then
		table.insert(waiting, name)
		continue
	end
	if not hasMesh and upload ~= nil then
		fail(`{UPLOAD_FILE}: {name} has no mesh, so it needs no upload entry`)
	end

	local model = Instance.new("Model")
	model.Name = name
	if entry.scaleMin ~= nil or entry.scaleMax ~= nil then
		model:SetAttribute("ScaleMin", entry.scaleMin)
		model:SetAttribute("ScaleMax", entry.scaleMax)
	end
	-- Stations (ADR 0009): the tag on the Model, streamed in as one piece.
	for _, tag in entry.modelTags or {} do
		model:AddTag(tag)
	end
	if entry.streamingMode ~= nil then
		model.ModelStreamingMode = Enum.ModelStreamingMode[entry.streamingMode]
	end

	if hasMesh then
		-- The mesh is only the look. Roblox centres a mesh's bounding box on the MeshPart, so the
		-- part sits at the generator's bounding centre (origin bottom centre: the underside is y 0).
		local meshSize = vec3(entry.meshSize, `{name}.meshSize`)
		local mesh = Instance.new("MeshPart")
		mesh.Name = "Mesh"
		mesh.MeshId = assetUri(upload.meshId)
		if upload.textureId ~= nil then
			mesh.TextureID = assetUri(upload.textureId)
		end
		mesh.InitialSize = meshSize
		mesh.Size = meshSize
		mesh.CFrame = CFrame.new(vec3(entry.meshCentre, `{name}.meshCentre`))
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanQuery = false
		mesh.CanTouch = false
		-- The barrier's gate is half transparent (#144); the glow is in its texture.
		if entry.meshTransparency ~= nil then
			mesh.Transparency = entry.meshTransparency
		end
		mesh.Parent = model
	end

	local foot = nil
	local byName: { [string]: any } = {}
	for _, spec in entry.boxes do
		local part = box(spec, name, model)
		byName[spec.name] = part
		if spec.primaryPart then
			if foot ~= nil then
				fail(`{name} has two boxes marked primaryPart`)
			end
			foot = part
		end
	end
	if foot == nil then
		fail(`{name} has no box marked primaryPart (the foot)`)
	end
	model.PrimaryPart = foot

	-- Points the game reads (ScaleAnchor, FindPoint) and where code puts a label (LabelAnchor).
	for _, spec in entry.attachments or {} do
		local parent = byName[spec.box]
		if parent == nil then
			fail(`{name}.{spec.name} sits in {spec.box}, which is not a box of the template`)
		end
		local attachment = Instance.new("Attachment")
		attachment.Name = spec.name
		attachment.Position = vec3(spec.position, `{name}.{spec.name}.position`)
		for _, tag in spec.tags or {} do
			attachment:AddTag(tag)
		end
		attachment.Parent = parent
	end
	model.Parent = root
	table.insert(built, name)
end

if #built == 0 then
	fail("no template has an upload entry yet; nothing to write")
end

local problems = KitContract.check(root, Rules :: any, uploads :: KitContract.Uploads)
if #problems > 0 then
	fail(`kit check failed, nothing written:\n{table.concat(problems, "\n")}`)
end

if not fs.isDir(OUT_DIR) then
	fs.writeDir(OUT_DIR)
end
fs.writeFile(OUT_FILE, roblox.serializeModel({ root }, true))

print(`buildkit: wrote {OUT_FILE} with {#built} templates`)
for _, name in waiting do
	print(`buildkit: waiting for upload: {name}`)
end
