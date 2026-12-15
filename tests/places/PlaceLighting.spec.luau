--!strict
-- Lighting per Place (#141): World 1 brings its own Lighting, Atmosphere and Sky from its Rojo
-- project, while Lobby and Arena keep theirs (no Lighting node of their own). Checks the project
-- files only. Look values are tuning and stay out of this spec; only Technology, LightingStyle
-- and PrioritizeLightingQuality are pinned (see their test).

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local T = require("../TestKit")

-- Only what the look needs: no light sources (bulbs are baked into the textures) and no
-- other classes that could slip in unnoticed.
local ALLOWED_CHILDREN = {
	Atmosphere = true,
	Sky = true,
	ColorCorrectionEffect = true,
	BloomEffect = true,
	SunRaysEffect = true,
}

local function project(name: string): { [string]: any }
	return serde.decode("json", fs.readFile(`places/{name}.project.json`))
end

-- Every node below `node` whose key is "Lighting" or whose class is Atmosphere or Sky.
local function lightingNodes(node: { [string]: any }, path: string, out: { string })
	for key, child in node do
		if type(child) == "table" and string.sub(key, 1, 1) ~= "$" then
			local childPath = `{path}.{key}`
			if key == "Lighting" or child["$className"] == "Atmosphere" or child["$className"] == "Sky" then
				table.insert(out, childPath)
			end
			lightingNodes(child, childPath, out)
		end
	end
end

local function childClasses(node: { [string]: any }): { [string]: string }
	local classes = {}
	for key, child in node do
		if type(child) == "table" and string.sub(key, 1, 1) ~= "$" then
			classes[key] = child["$className"]
		end
	end
	return classes
end

return T.suite("PlaceLighting", function(test)
	test("World 1 defines Lighting with Atmosphere and Sky (#141 AC1)", function()
		local lighting = project("world1").tree.Lighting
		T.isTrue(type(lighting) == "table", "tree.Lighting in places/world1.project.json")
		T.isTrue(type(lighting["$properties"]) == "table", "Lighting $properties")

		local found: { [string]: number } = { Atmosphere = 0, Sky = 0 }
		for key, className in childClasses(lighting) do
			T.isTrue(className ~= nil and ALLOWED_CHILDREN[className] == true, `Lighting.{key} class {className}`)
			if className == "Atmosphere" or className == "Sky" then
				found[className] += 1
			end
		end
		T.equal(found.Atmosphere, 1, "Atmosphere count")
		T.equal(found.Sky, 1, "Sky count")
	end)

	-- With a legacy Technology (e.g. ShadowMap) Studio's Unified Lighting migration rewrites
	-- LightingStyle and PrioritizeLightingQuality on load, so the repo would stop being their
	-- source of truth. PrioritizeLightingQuality false is the mobile frame-time limit.
	-- The migration also loads Unified as LightingStyle Soft, so Soft is the value that actually
	-- runs; Soft is the owner's target value:
	-- https://github.com/materiavis/snowballgame/pull/200#issuecomment-7751460163
	test("World 1 Lighting is Unified, Soft, with PrioritizeLightingQuality off (#141 AC1)", function()
		local properties = project("world1").tree.Lighting["$properties"]
		T.equal(properties.Technology, "Unified", "Lighting.Technology")
		T.equal(properties.LightingStyle, "Soft", "Lighting.LightingStyle")
		T.equal(properties.PrioritizeLightingQuality, false, "Lighting.PrioritizeLightingQuality")
	end)

	test("World 1 Lighting uses no asset ids", function()
		local text = serde.encode("json", project("world1").tree.Lighting)
		T.isTrue(string.find(text, "rbxassetid", 1, true) == nil, "no rbxassetid in Lighting")
		T.isTrue(string.find(text, "http", 1, true) == nil, "no URL in Lighting")
	end)

	test("Lobby and Arena define no Lighting, Atmosphere or Sky (#141 AC2)", function()
		for _, name in { "lobby", "arena" } do
			local nodes = {}
			lightingNodes(project(name).tree, name, nodes)
			T.equal(table.concat(nodes, ", "), "", `{name} lighting nodes`)
		end
	end)

	test("default.project.json is still the World 1 alias", function()
		local alias = serde.decode("json", fs.readFile("default.project.json"))
		T.equal(alias.tree["$path"], "places/world1.project.json", "default alias")
	end)
end)
