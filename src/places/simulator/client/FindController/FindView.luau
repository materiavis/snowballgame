--!strict
-- Pure display rules for finds (concept 7.7, 8.5, ADR 0016): which update the client accepts,
-- where a find sticks in the ball and how large it is drawn. Config is passed in, so specs run
-- it headless with the real Config.Finds and Config.Net.

local FindView = {}

local GOLDEN_ANGLE = math.pi * (3 - math.sqrt(5))
-- Stride through the spiral, coprime to any MaxInBall that is not a multiple of 7, so the first
-- finds already spread round the ball instead of piling up at its top.
local STRIDE = 7

export type Vector = { x: number, y: number, z: number }

-- True for a find id of the catalogue.
function FindView.isFind(findsConfig: any, findId: any): boolean
	return type(findId) == "string" and findsConfig.Items[findId] ~= nil
end

-- True for a slot the server can send (whole number 1..MaxSlot).
function FindView.isSlot(netFinds: any, slot: any): boolean
	return type(slot) == "number" and slot == slot and slot >= 1 and slot <= netFinds.MaxSlot and slot % 1 == 0
end

-- Unit direction from the ball centre of the `index`-th find in the ball (1-based): points on a
-- Fibonacci sphere of `count` places, visited with a stride. Deterministic.
function FindView.inBallDirection(index: number, count: number): Vector
	local place = ((index - 1) * STRIDE) % count
	local y = 1 - (place + 0.5) * 2 / count
	local ring = math.sqrt(math.max(0, 1 - y * y))
	local angle = place * GOLDEN_ANGLE
	return { x = math.cos(angle) * ring, y = y, z = math.sin(angle) * ring }
end

-- How many of `count` finds in the ball are drawn.
function FindView.shownInBall(visual: any, count: number): number
	return math.clamp(count, 0, visual.MaxInBall)
end

-- Size in studs of a find stuck in a ball of `diameter` studs.
function FindView.inBallSize(visual: any, diameter: number): number
	return math.clamp(diameter * visual.InBallShare, visual.InBallMinStuds, visual.InBallMaxStuds)
end

-- Billboard height for a disc of `size` with the stars or crown under it.
function FindView.billboardHeight(visual: any, size: number): number
	return size / (1 - visual.SymbolHeightShare)
end

-- Height of the stars or crown alone, the same as under a placeholder disc of `size`, so a
-- model's marker reads as large as a placeholder's.
function FindView.markerHeight(visual: any, size: number): number
	return FindView.billboardHeight(visual, size) - size
end

-- Width / height of the plate behind `glyphs` stars or a crown over a model: the symbol plus
-- the same padding at the ends as above and below it, never narrower than a circle.
function FindView.plateAspect(visual: any, glyphs: number): number
	local share = visual.PlateSymbolShare
	return math.max(1, math.max(glyphs, 1) * visual.GlyphAspect * share + (1 - share))
end

-- Width of the symbol as a share of its plate's width.
function FindView.symbolWidthShare(visual: any, glyphs: number): number
	return math.max(glyphs, 1) * visual.GlyphAspect * visual.PlateSymbolShare / FindView.plateAspect(visual, glyphs)
end

-- Name of the kit template a find is drawn with, or nil: then it is drawn as the placeholder.
function FindView.templateName(visual: any, findId: any): string?
	local name = if type(findId) == "string" then visual.Templates[findId] else nil
	return if type(name) == "string" and name ~= "" then name else nil
end

-- Factor that scales a template whose largest dimension is `largest` studs to `size` studs, or
-- nil for a template without extent (drawn as the placeholder).
function FindView.modelScale(largest: number, size: number): number?
	if not (largest > 0 and largest < math.huge) then
		return nil
	end
	return size / largest
end

-- Distance from the ball centre to the bottom of a model of `height` studs stuck in a ball of
-- `diameter` studs: InBallSinkShare of its height lies under the surface.
function FindView.inBallBase(visual: any, diameter: number, height: number): number
	return math.max(0, diameter / 2 - height * visual.InBallSinkShare)
end

return table.freeze(FindView)
