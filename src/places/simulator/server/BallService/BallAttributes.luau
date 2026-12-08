--!strict
-- Publishes the server-decided ball size as attributes (concept 7.4, ADR 0002): on the ball and
-- on the Player, so a HUD reads it without finding the ball. Clients only ever read these.
-- Diagnostics for the read-only playtester are written only in Studio at PlaceId 0.

local CollectionService = game:GetService("CollectionService")

export type Published = {
	publish: (state: any, now: number, force: boolean) -> (),
}

local BallAttributesModule = {}

local function anchorPosition(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

-- `mapFolderName` is Config.Map.FolderName: only anchors below Workspace[mapFolderName] count
-- (ADR 0009 "Scope", #38), so a tagged template in ServerStorage never becomes the MAX target.
function BallAttributesModule.new(config: any, rules: any, diagnostics: boolean, mapFolderName: string): Published
	local names = config.DiagnosticAttributes

	local function setOn(instance: Instance, sent: { [string]: any }, name: string, value: any)
		if sent[name] ~= value then
			sent[name] = value
			instance:SetAttribute(name, value)
		end
	end

	local function nearestAnchor(position: Vector3): Vector3?
		local best: Vector3? = nil
		local bestDistance = math.huge
		local map = workspace:FindFirstChild(mapFolderName)
		if map == nil then
			return nil
		end
		for _, instance in CollectionService:GetTagged(config.ScaleAnchorTag) do
			local candidate = if instance:IsDescendantOf(map) then anchorPosition(instance) else nil
			if candidate then
				local distance = (candidate - position).Magnitude
				if distance < bestDistance then
					best, bestDistance = candidate, distance
				end
			end
		end
		return best
	end

	local function publishDiagnostics(state: any, part: BasePart)
		local sent = state.sentPart
		setOn(part, sent, names.Surface, state.surface)
		setOn(part, sent, names.GrowthCounts, state.growthBlock == nil)
		setOn(part, sent, names.GrowthBlock, state.growthBlock or "")
		setOn(part, sent, names.LastCollisionLoss, math.round(state.lastCollisionLoss * 1000) / 1000)
		setOn(part, sent, names.Collisions, state.collisions)
		setOn(part, sent, names.KnockOvers, state.knockOvers)
		setOn(part, sent, names.TrackCells, state.track.cellCount())
		setOn(part, sent, names.RolledStuds, math.round(state.rolledStuds * 10) / 10)
		setOn(part, sent, names.CountedStuds, math.round(state.countedStuds * 10) / 10)
		setOn(part, sent, names.GrowthSeconds, math.round(state.growthSeconds * 10) / 10)
		local measured = state.measuredTimeToMax
		setOn(part, sent, names.MeasuredTimeToMax, if measured then math.round(measured * 10) / 10 else nil)
		setOn(part, sent, names.GrowthEventMultiplier, state.eventGrowthMultiplier)
		setOn(part, sent, names.LastRecovery, state.lastRecovery)
		setOn(part, sent, names.RecoverySpot, state.recoverySpot)
		local stuck = state.stuck
		setOn(part, sent, names.StuckFor, if stuck then math.round(stuck.time * 10) / 10 else 0)
		setOn(part, sent, names.Parked, state.parkedUntil ~= nil)
		setOn(part, sent, names.SameHits, state.sameHits)
		setOn(part, sent, names.LastTouch, state.lastTouch)
		setOn(part, sent, names.ReboundStuds, state.reboundStuds)
		setOn(part, sent, names.ReboundSeconds, state.reboundSeconds)
		setOn(part, sent, names.ReboundBackAfter, state.reboundBackAfter)
		setOn(part, sent, names.ReboundWithinLimit, state.reboundWithin)
	end

	-- `force` writes now; otherwise at most once per PublishInterval, so a growing ball does not
	-- replicate at the sample rate to every client.
	local function publish(state: any, now: number, force: boolean)
		local isMax = state.fraction >= 1
		if not force and isMax == state.isMax and now - state.lastPublish < config.PublishInterval then
			return
		end
		if isMax and not state.isMax then
			local anchor = nearestAnchor(state.part.Position)
			state.player:SetAttribute(config.PlayerScaleAnchorAttribute, anchor)
		end
		state.isMax = isMax
		state.lastPublish = now

		local part: BasePart = state.part
		local player: Player = state.player
		-- Rounded so the attributes do not replicate float noise; the server keeps the exact value.
		local fraction = math.round(state.fraction * 1000) / 1000
		local metres = math.round(rules.sizeMetres(state.zone, state.fraction) * 100) / 100
		local sent = state.sentPart

		setOn(part, sent, config.ZoneAttribute, state.zone)
		setOn(part, sent, config.SizeFractionAttribute, fraction)
		setOn(part, sent, config.VisualDiameterAttribute, part.Size.X)
		setOn(part, sent, config.SizeMetresAttribute, metres)
		setOn(part, sent, config.IsMaxAttribute, isMax)

		local sentPlayer = state.sentPlayer
		setOn(player, sentPlayer, config.PlayerSizeMetresAttribute, metres)
		setOn(player, sentPlayer, config.PlayerSizeFractionAttribute, fraction)
		setOn(player, sentPlayer, config.PlayerIsMaxAttribute, isMax)
		-- The HUD's progress bar and zone name (#90) read the zone here, next to the size.
		setOn(player, sentPlayer, config.PlayerZoneAttribute, state.zone)

		if diagnostics then
			publishDiagnostics(state, part)
		end
	end

	return table.freeze({ publish = publish })
end

return table.freeze(BallAttributesModule)
