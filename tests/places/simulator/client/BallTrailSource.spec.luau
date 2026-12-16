--!strict
-- Wiring checks of the visible track and snow dust (#236 AC2, AC7, AC8, AC9, AC10, ADR 0019),
-- read as text because the Roblox-facing modules cannot load under Lune: display only, no
-- remote, nothing saved, one TrackGrid for server and client, the lifetime from Config.Ball,
-- colours and numbers from Config/BallTrail, diagnostics Studio-only, Studio switches bound.

local fs = require("@lune/fs")
local T = require("../../../TestKit")
local SourceSection = require("../../../helpers/SourceSection")
local BallConfig = require("../../../../src/shared/Config/Ball")
local TrailConfig = require("../../../../src/shared/Config/BallTrail")

local DIR = "src/places/simulator/client/BallTrailController"
local SWITCHES = "src/places/simulator/server/BallService/StudioSwitches.luau"
local BALL_SERVICE = "src/places/simulator/server/BallService/init.luau"
local SURFACE_SERVICE = "src/places/simulator/server/SurfaceService/init.luau"
local BALL_STEP = "src/places/simulator/server/BallService/BallStep.luau"

-- Source without comments, so a comment may name what the code does not do.
local function code(path: string): string
	local lines = {}
	for line in string.gmatch(fs.readFile(path) .. "\n", "([^\n]*)\n") do
		table.insert(lines, (string.gsub(line, "%-%-.*$", "")))
	end
	return table.concat(lines, "\n")
end

local function files(): { string }
	local out = {}
	for _, entry in fs.readDir(DIR) do
		table.insert(out, `{DIR}/{entry}`)
	end
	table.sort(out)
	return out
end

local function count(text: string, plain: string): number
	local n, from = 0, 1
	while true do
		local at = string.find(text, plain, from, true)
		if at == nil then
			return n
		end
		n += 1
		from = at + #plain
	end
end

return T.suite("Ball track and dust wiring (#236)", function(test)
	test("the controller and its modules exist and stay below 400 lines", function()
		local found = files()
		for _, name in { "init.luau", "TrailRules.luau", "TrackPath.luau", "TrackPieces.luau", "DustEmitters.luau" } do
			T.isTrue(table.find(found, `{DIR}/{name}`) ~= nil, name)
		end
		for _, path in found do
			local _, lines = string.gsub(fs.readFile(path), "\n", "")
			T.isTrue(lines <= 400, `{path} has {lines} lines`)
		end
	end)

	test("AC8: display only: no remote, no Net, no DataStore, no save path", function()
		for _, path in files() do
			local source = code(path)
			for _, pattern in
				{
					"FireServer",
					"InvokeServer",
					"OnClientEvent",
					"OnClientInvoke",
					"RemoteEvent",
					"RemoteFunction",
					"UnreliableRemoteEvent",
					"waitForRemote",
					'"Net"',
					"DataStore",
					"DataService",
					"HttpService",
				}
			do
				T.equal(string.find(source, pattern, 1, true), nil, `{path}: {pattern}`)
			end
		end
	end)

	test("AC8: nothing of the track or the setting is in the save schema", function()
		local schema = code("src/server/Services/DataService/Schema.luau")
		for _, word in { "Trail", "Track", "Dust", TrailConfig.ReducedEffectsAttribute } do
			T.equal(string.find(schema, word, 1, true), nil, word)
		end
	end)

	test("AC3/AC7: one TrackGrid, shared by the server's growth and the client's track", function()
		T.isTrue(fs.isFile("src/shared/TrackGrid.luau"), "shared module")
		T.equal(fs.isFile("src/places/simulator/server/SurfaceService/TrackGrid.luau"), false, "no server copy")
		T.isTrue(string.find(code(SURFACE_SERVICE), 'require(Shared:WaitForChild("TrackGrid"))', 1, true) ~= nil)
		T.isTrue(string.find(code(`{DIR}/init.luau`), 'require(Shared:WaitForChild("TrackGrid"))', 1, true) ~= nil)
		-- The server's call is unchanged (growth AC7): contact x/z, distance, on snow.
		T.isTrue(
			string.find(
				code(BALL_STEP),
				"state.track.advance(position.X, position.Z, now, distance, multiplier > 0)",
				1,
				true
			) ~= nil,
			"BallStep feeds the grid as before"
		)
	end)

	test("AC2: the lifetime is Config.Ball.TrackRegrowTime, not a second copy", function()
		local path = code(`{DIR}/TrackPath.luau`)
		T.isTrue(string.find(path, "ball.TrackRegrowTime", 1, true) ~= nil, "TrackPath reads Config.Ball")
		for key in TrailConfig do
			T.equal(string.find(key, "Regrow", 1, true), nil, `Config.BallTrail.{key}`)
		end
		T.equal(BallConfig.TrackRegrowTime, 20, "the concept's 20 s")
	end)

	test("AC9: colours and numbers come from the config, not from the code", function()
		for _, path in files() do
			local source = code(path)
			T.equal(string.find(source, "Color3%.fromRGB%(%s*%d"), nil, `{path}: colour literal`)
			T.equal(string.find(source, "Color3%.new%(%s*%d"), nil, `{path}: colour literal`)
			T.equal(string.find(source, "rbxasset", 1, true), nil, `{path}: texture literal`)
		end
		local pieces = code(`{DIR}/TrackPieces.luau`)
		T.isTrue(string.find(pieces, "trail.TrackColorRGB", 1, true) ~= nil, "track colour from config")
		local dust = code(`{DIR}/DustEmitters.luau`)
		T.isTrue(string.find(dust, "trail.GlitterColorRGB", 1, true) ~= nil, "glitter colour from config")
	end)

	test("AC9: Instances only in the pools and the one ScreenGui", function()
		T.equal(count(code(`{DIR}/TrackPieces.luau`), "Instance.new("), 1, "one adornment kind")
		T.equal(count(code(`{DIR}/DustEmitters.luau`), "Instance.new("), 2, "attachment and emitter")
		T.equal(count(code(`{DIR}/init.luau`), "Instance.new("), 1, "the ScreenGui")
		local acquire =
			SourceSection.between(`{DIR}/TrackPieces.luau`, "local function acquire", "local function release")
		T.isTrue(string.find(acquire, "created >= cap", 1, true) ~= nil, "track pool capped")
		local pool =
			SourceSection.between(`{DIR}/DustEmitters.luau`, "local function acquire", "local function release")
		T.isTrue(string.find(pool, "created >= limit", 1, true) ~= nil, "emitter pool capped")
	end)

	test("diagnostics are written only in Studio at PlaceId 0", function()
		local source = code(`{DIR}/init.luau`)
		T.isTrue(string.find(source, "local studioTools = RunService:IsStudio() and game.PlaceId == 0", 1, true) ~= nil)
		T.equal(count(source, ":SetAttribute("), 1, "one write")
		local diagnose = SourceSection.between(`{DIR}/init.luau`, "local function diagnose", "local function round")
		T.isTrue(string.find(diagnose, "if studioTools and", 1, true) ~= nil, "gated")
		for _, path in files() do
			if path ~= `{DIR}/init.luau` then
				T.equal(string.find(code(path), "SetAttribute", 1, true), nil, path)
			end
		end
	end)

	test("AC10: the controller follows the ReducedEffects attribute of the local Player", function()
		local source = code(`{DIR}/init.luau`)
		T.isTrue(
			string.find(
				source,
				"localPlayer:GetAttributeChangedSignal(TrailConfig.ReducedEffectsAttribute):Connect(onReducedChanged)",
				1,
				true
			) ~= nil
		)
		T.equal(TrailConfig.ReducedEffectsAttribute, "ReducedEffects")
	end)

	test("AC6: server moves break the path", function()
		local source = code(`{DIR}/init.luau`)
		for _, attribute in { "RecoveriesAttribute", "PlacementsAttribute" } do
			T.isTrue(
				string.find(
					source,
					`child:GetAttributeChangedSignal(BallConfig.{attribute}):Connect(onServerMove)`,
					1,
					true
				) ~= nil,
				attribute
			)
		end
	end)

	test("Studio switches BallReducedEffects and BallRespawn are bound and Studio-only", function()
		local switches = code(SWITCHES)
		T.isTrue(string.find(switches, 'local REDUCED_EFFECTS_SWITCH = "BallReducedEffects"', 1, true) ~= nil)
		T.isTrue(string.find(switches, 'local RESPAWN_SWITCH = "BallRespawn"', 1, true) ~= nil)
		T.isTrue(string.find(switches, "hooks.setReducedEffects(state, enabled)", 1, true) ~= nil)
		T.isTrue(string.find(switches, "hooks.respawn(state)", 1, true) ~= nil)
		local service = code(BALL_SERVICE)
		T.isTrue(
			string.find(service, "local studioTools = RunService:IsStudio() and game.PlaceId == 0", 1, true) ~= nil
		)
		T.isTrue(string.find(service, "if studioTools then\n\t\tsetUpStudio()", 1, true) ~= nil, "bound only in Studio")
		local studio = SourceSection.between(BALL_SERVICE, "local function setUpStudio", "function BallService.Start")
		T.isTrue(string.find(studio, "BallTrailConfig.ReducedEffectsAttribute, enabled", 1, true) ~= nil)
		T.isTrue(string.find(studio, "state.player:LoadCharacter()", 1, true) ~= nil)
	end)
end)
