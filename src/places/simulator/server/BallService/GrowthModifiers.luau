--!strict
-- The one seam between ball growth and what changes it from outside (concept 7.4, 7.8, 7.11).
-- Growth time and collision loss are upgrade effects, read through Formulas.Upgrades.effect.
-- BallService sets UpgradeService.GetLevel (#36) as the level source; without one every player
-- is at level 0. The event factor (Fresh Snow, #46) is EventService.GrowthMultiplier; without a
-- source it is 1.

export type LevelSource = (player: any, upgradeId: string) -> number
export type EventSource = () -> number

export type GrowthModifiers = {
	timeToMax: (player: any) -> number,
	collisionLoss: (player: any) -> number,
	-- Factor on the growth of every ball on this server (server events). 1 when none runs.
	eventMultiplier: () -> number,
	setLevelSource: (source: LevelSource) -> (),
	setEventSource: (source: EventSource) -> (),
}

local GROWTH_UPGRADE = "growth"
local STABILITY_UPGRADE = "stability"
local NO_UPGRADES = 0
local NO_EVENT = 1

local GrowthModifiersModule = {}

-- `effect(id, level)` is Formulas.Upgrades.effect. It errors on an invalid level.
function GrowthModifiersModule.new(effect: (id: string, level: number) -> number): GrowthModifiers
	local levelOf: LevelSource = function(_player: any, _upgradeId: string): number
		return NO_UPGRADES
	end
	local eventOf: EventSource = function(): number
		return NO_EVENT
	end

	local function timeToMax(player: any): number
		return effect(GROWTH_UPGRADE, levelOf(player, GROWTH_UPGRADE))
	end

	local function collisionLoss(player: any): number
		return effect(STABILITY_UPGRADE, levelOf(player, STABILITY_UPGRADE))
	end

	-- A broken source never stops or reverses growth: anything but a finite number >= 0 is 1.
	local function eventMultiplier(): number
		local value = eventOf()
		if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
			return NO_EVENT
		end
		return value
	end

	local function setLevelSource(source: LevelSource)
		levelOf = source
	end

	local function setEventSource(source: EventSource)
		eventOf = source
	end

	return table.freeze({
		timeToMax = timeToMax,
		collisionLoss = collisionLoss,
		eventMultiplier = eventMultiplier,
		setLevelSource = setLevelSource,
		setEventSource = setEventSource,
	})
end

return table.freeze(GrowthModifiersModule)
