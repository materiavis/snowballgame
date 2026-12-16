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
export type Badge = { width: number, height: number, crown: number, gap: number }
export type InBallShape = { width: number, height: number, strip: number, offset: number }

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

-- The badge of a find in the world with `stars` stars (0: the crown), in pixels without its frames.
-- `px` scales base pixels (Layout.px).
function FindView.badge(config: any, px: (base: number) -> number, stars: number): Badge
	local starSize = px(config.StarSize)
	local content = if stars > 0 then math.ceil(stars * config.StarEms * starSize) else px(config.Crown)
	return {
		width = content + 2 * px(config.PaddingX),
		height = px(config.Height),
		crown = px(config.Crown),
		gap = px(config.Gap),
	}
end

-- A find in the ball as shares of its size: the whole marker, and the strip with the stars or the
-- crown. `offset` keeps the token's centre, not the marker's, on the ball's surface.
function FindView.inBallShape(config: any, stars: number): InBallShape
	local content = if stars > 0 then stars * config.StarWidth else config.Crown
	local strip = content + config.StripPadding
	local width = math.max(1, strip)
	local height = config.StripTop + config.StripHeight
	return { width = width, height = height, strip = strip, offset = (0.5 - height / 2) / height }
end

return table.freeze(FindView)
