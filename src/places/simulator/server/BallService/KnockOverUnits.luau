--!strict
-- Pure knock-over units for BallService (ADR 0002 "Knock-over", issue #166). No Instances, so
-- `lune run tests` loads it; Obstacles passes the Roblox tree in.
--
-- The `Obstacle` tag sits on a box. In a kit template (tools/world/README.md "Kit") the box is
-- an invisible part and the visible mesh is its sibling in the template Model, so knocking over
-- only the box would leave the mesh standing. The unit a knock-over takes out of the world is
-- therefore the box's template: its direct parent when that is a Model (never the Workspace,
-- which is a Model too). A box directly in a Folder (zone root, `Placeholder`) is its own unit.
-- Direct parent, not the nearest Model ancestor: kit boxes are direct children of their
-- template, and a template placed inside a larger Model must not take that Model with it.

export type Tree = {
	parentOf: (node: any) -> any?,
	-- A Model that is not a WorldRoot (Workspace).
	isTemplate: (node: any) -> boolean,
	-- Every `Obstacle` box inside the unit, also while it is out of the world.
	boxesIn: (unit: any) -> { any },
}

export type Tracker = {
	-- Marks the unit out. False when it already is (a second box of the same template, or a
	-- second ball in the same frame): the caller must not take it out or count it again.
	take: (unit: any) -> boolean,
	isOut: (unit: any) -> boolean,
	release: (unit: any) -> (),
}

local KnockOverUnits = {}

function KnockOverUnits.unitOf(tree: Tree, box: any): any
	local parent = tree.parentOf(box)
	if parent ~= nil and tree.isTemplate(parent) then
		return parent
	end
	return box
end

-- The boxes that must be clear of every ball before the unit may return (AC2): all of a
-- template's boxes, or the single box.
function KnockOverUnits.boxesToClear(tree: Tree, unit: any, box: any): { any }
	if unit == box then
		return { box }
	end
	local boxes = tree.boxesIn(unit)
	if #boxes == 0 then
		-- The tag was removed while the template was out: still keep the knocked box clear.
		return { box }
	end
	return boxes
end

function KnockOverUnits.newTracker(): Tracker
	local out: { [any]: boolean } = {}
	return table.freeze({
		take = function(unit: any): boolean
			if out[unit] then
				return false
			end
			out[unit] = true
			return true
		end,
		isOut = function(unit: any): boolean
			return out[unit] == true
		end,
		release = function(unit: any)
			out[unit] = nil
		end,
	})
end

return table.freeze(KnockOverUnits)
