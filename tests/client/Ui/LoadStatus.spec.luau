--!strict
-- Load hint and balance text (issue #35 AC6, concept 6.5, owner decision 2026-11-06):
-- balances show only while DataLoadStatus is "Loaded", otherwise "–", never stale or 0.

local T = require("../../TestKit")
local LoadStatus = require("../../../src/client/Ui/LoadStatus")
local PetUi = require("../../../src/shared/Config/PetUi") :: any
local Ui = require("../../../src/shared/Config/Ui") :: any
local UpgradeUi = require("../../../src/shared/Config/UpgradeUi") :: any

local STATUSES = { "Loading", "Loaded", "Failed", "Lost", "Teleported", "Released" }

local function assertDeepFrozen(value: any, path: string)
	if type(value) ~= "table" then
		return
	end
	T.isTrue(table.isfrozen(value), `{path} is frozen`)
	for key, inner in value do
		assertDeepFrozen(inner, `{path}.{tostring(key)}`)
	end
end

return T.suite("Ui LoadStatus (6.5)", function(test)
	test("Config.Ui is frozen all the way down", function()
		assertDeepFrozen(Ui, "Ui")
		assertDeepFrozen(PetUi, "PetUi")
		assertDeepFrozen(UpgradeUi, "UpgradeUi")
	end)

	test("Loaded shows the balance, including a real 0", function()
		T.equal(LoadStatus.balance("Loaded", 3400), 3400)
		T.equal(LoadStatus.balance("Loaded", 0), 0)
	end)

	test("every other status shows no balance, whatever the stale attribute says", function()
		for _, status in STATUSES do
			if status ~= "Loaded" then
				T.equal(LoadStatus.balance(status, 12345), nil, status)
				T.equal(LoadStatus.balance(status, 0), nil, `{status} with 0`)
			end
		end
		T.equal(Ui.Text.Missing, "–")
	end)

	test("no status yet, an unknown status or a bad balance shows none", function()
		T.equal(LoadStatus.balance(nil, 50), nil)
		T.equal(LoadStatus.balance("loaded", 50), nil)
		T.equal(LoadStatus.balance("Loaded", nil), nil)
		T.equal(LoadStatus.balance("Loaded", "50"), nil)
		for _, invalid in { 0 / 0, math.huge, -math.huge } do
			T.equal(LoadStatus.balance("Loaded", invalid), nil, tostring(invalid))
		end
	end)

	test("the hint shows for Failed only; Loading shows no hint", function()
		T.equal(LoadStatus.hint("Failed", Ui), Ui.Text.LoadFailed)
		T.isTrue(type(Ui.Text.LoadFailed) == "string" and #Ui.Text.LoadFailed > 0)
		for _, status in STATUSES do
			if status ~= "Failed" then
				T.equal(LoadStatus.hint(status, Ui), nil, status)
			end
		end
		T.equal(LoadStatus.hint(nil, Ui), nil)
	end)

	test("every hint key points at a text", function()
		for status, key in Ui.LoadHints do
			T.isTrue(type(Ui.Text[key]) == "string", `{status} -> {key}`)
		end
	end)
end)
