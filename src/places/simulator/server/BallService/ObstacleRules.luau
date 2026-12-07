--!strict
-- Pure obstacle rules for BallService (concept 7.4, ADR 0002): whether a ball touches a box
-- and what a set of touches means. No Instances, so `lune run tests` loads it.
--
-- A collision is a new touch. Pressing against the same tree is one collision, not one every
-- second, because the protection time would otherwise turn holding W into a steady drain.
-- A rebound that touches the same obstacle again is not a new touch either (#97 D2): the
-- caller passes which obstacles still belong to the last hit (HitRules).

export type ObstacleConfig = {
	CollisionContactMargin: number,
}

-- `obstacle` is opaque here (a BasePart in the game, a string in tests). `unit` is what a
-- knock-over of it takes out of the world (its kit template, #166); nil means the box itself.
export type Contact = {
	obstacle: any,
	knockOverSize: any,
	unit: any?,
}

export type Outcome = {
	contacts: { [any]: boolean },
	knockOvers: { any },
	-- New touches that were not knocked over: counted, protected or the same hit again.
	touches: { any },
	-- The part of `touches` that belongs to the last hit and therefore cost nothing (#97).
	repeats: { any },
	hit: boolean,
}

export type ObstacleRules = {
	boxDistance: (x: number, y: number, z: number, halfX: number, halfY: number, halfZ: number) -> number,
	isTouching: (distance: number, radius: number) -> boolean,
	evaluate: (
		previous: { [any]: boolean }?,
		current: { Contact },
		protected: boolean,
		canKnockOver: (obstacleSize: any) -> boolean,
		isSameHit: ((obstacle: any) -> boolean)?
	) -> Outcome,
}

local ObstacleRulesModule = {}

local function unitOf(contact: Contact): any
	return if contact.unit ~= nil then contact.unit else contact.obstacle
end

function ObstacleRulesModule.new(config: ObstacleConfig): ObstacleRules
	-- Distance from a point in the box's own space to the box; 0 inside it.
	local function boxDistance(x: number, y: number, z: number, halfX: number, halfY: number, halfZ: number): number
		local dx = math.max(math.abs(x) - halfX, 0)
		local dy = math.max(math.abs(y) - halfY, 0)
		local dz = math.max(math.abs(z) - halfZ, 0)
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end

	local function isTouching(distance: number, radius: number): boolean
		return distance <= radius + config.CollisionContactMargin
	end

	-- `previous` is nil on the first sample after the ball was placed: whatever it touches
	-- then was not rolled into, so it is remembered without any effect.
	local function evaluate(
		previous: { [any]: boolean }?,
		current: { Contact },
		protected: boolean,
		canKnockOver: (obstacleSize: any) -> boolean,
		isSameHit: ((obstacle: any) -> boolean)?
	): Outcome
		local contacts: { [any]: boolean } = {}
		local knockOvers: { any } = {}
		local touches: { any } = {}
		local repeats: { any } = {}
		local hit = false
		-- A knock-over takes the whole unit out (#166): any other box of that unit touched in
		-- the same sample is gone with it, so it is neither a second knock-over nor a touch.
		local knockedUnits: { [any]: boolean } = {}
		if previous ~= nil then
			for _, contact in current do
				if not previous[contact.obstacle] and canKnockOver(contact.knockOverSize) then
					knockedUnits[unitOf(contact)] = false
				end
			end
		end
		for _, contact in current do
			contacts[contact.obstacle] = true
			if previous ~= nil and not previous[contact.obstacle] then
				local unit = unitOf(contact)
				local knocked = knockedUnits[unit]
				if knocked ~= nil then
					if not knocked and canKnockOver(contact.knockOverSize) then
						knockedUnits[unit] = true
						table.insert(knockOvers, contact.obstacle)
					end
				else
					table.insert(touches, contact.obstacle)
					if isSameHit ~= nil and isSameHit(contact.obstacle) then
						table.insert(repeats, contact.obstacle)
					elseif not protected then
						hit = true
					end
				end
			end
		end
		return { contacts = contacts, knockOvers = knockOvers, touches = touches, repeats = repeats, hit = hit }
	end

	return table.freeze({
		boxDistance = boxDistance,
		isTouching = isTouching,
		evaluate = evaluate,
	})
end

return table.freeze(ObstacleRulesModule)
