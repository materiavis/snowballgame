--!strict
-- The Lobby's ground arrow has the guide yellow with a dark edge, like the trail of the Simulator
-- (ADR 0025). Headless, see RobloxHarness.

local T = require("../../../TestKit")
local RobloxHarness = require("../../../client/Ui/RobloxHarness")
local Tutorial = require("../../../../src/shared/Config/Tutorial") :: any
local roblox = require("@lune/roblox") :: any

return T.suite("Lobby guide arrow (ADR 0025)", function(test)
	test("every arm is yellow and lies on a larger dark arm", function()
		local h = RobloxHarness.new()
		local workspace = h.own(roblox.Instance.new("Folder"))
		h.services.Workspace = workspace
		local GuideArrow = h.load("Client/LobbyControllers/GuideArrowController/GuideArrow")
		local Theme = h.load("Client/Ui/Theme")
		local Vector3 = roblox.Vector3
		GuideArrow.ground("Arrow", Vector3.new(0, 0, 0), Vector3.new(0, 0, -45), GuideArrow.style())
		local arms, edges = {}, {}
		for _, part in workspace.Arrow:GetChildren() do
			table.insert(if part.Name == "Arm" then arms else edges, part)
		end
		T.isTrue(#arms > 0)
		T.equal(#arms, #edges)
		-- A Part rounds its colour.
		local function same(part: any, key: string)
			local want = Theme.Colours[Tutorial.Display[key]]
			for _, channel in { "R", "G", "B" } do
				T.near(part.Color[channel], want[channel], 1 / 255, `{key} {channel}`)
			end
		end
		same(arms[1], "Colour")
		same(edges[1], "EdgeColour")
		T.isTrue(edges[1].Size.X > arms[1].Size.X and edges[1].Size.Z > arms[1].Size.Z)
		T.isTrue(edges[1].CFrame.Position.Y < arms[1].CFrame.Position.Y, "under the arm")
	end)
end)
