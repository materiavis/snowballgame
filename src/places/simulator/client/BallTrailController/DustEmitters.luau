--!strict
-- Snow dust emitters (#236, ADR 0024): one Attachment on the Terrain per ball with a dust and a
-- glitter ParticleEmitter. Pooled: at most `limit` exist, a released one stops emitting (rate 0)
-- and waits for the next ball. Particles stay in the world where they were emitted
-- (LockedToPart off), so the puffs trail behind the ball. Nothing replicates.

export type Emitter = {
	attachment: Attachment,
	dust: ParticleEmitter,
	glitter: ParticleEmitter,
	diameter: number?, -- the diameter the size and speed were last set for
	dustRate: number,
	glitterRate: number,
}

export type DustEmitters = {
	acquire: () -> Emitter?,
	release: (emitter: Emitter) -> (),
	setRates: (emitter: Emitter, dust: number, glitter: number) -> (),
	setDiameter: (emitter: Emitter, diameter: number) -> (),
	place: (emitter: Emitter, position: Vector3) -> (),
}

local function rgb(values: { number }): Color3
	return Color3.fromRGB(values[1], values[2], values[3])
end

local DustEmittersModule = {}

function DustEmittersModule.new(trail: any, rules: any, limit: number): DustEmitters
	local free: { Emitter } = {}
	local created = 0
	-- Nearly opaque for the first part of a puff's life, then fading out (F3: seen on bright snow).
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, trail.DustStartTransparency),
		NumberSequenceKeypoint.new(trail.DustHoldShare, trail.DustHoldTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	local turn = trail.DustRotationDegrees

	local function newEmitter(name: string, colour: Color3, texture: string): ParticleEmitter
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = name
		emitter.Texture = texture
		emitter.Color = ColorSequence.new(colour)
		emitter.Transparency = fade
		emitter.LockedToPart = false
		emitter.EmissionDirection = Enum.NormalId.Top
		emitter.SpreadAngle = Vector2.new(trail.DustSpreadDegrees, trail.DustSpreadDegrees)
		emitter.Drag = trail.DustDrag
		emitter.Acceleration = Vector3.new(0, -trail.DustGravity, 0)
		emitter.ZOffset = trail.DustZOffset
		emitter.Rotation = NumberRange.new(-turn, turn)
		emitter.Rate = 0
		return emitter
	end

	local function create(): Emitter
		local attachment = Instance.new("Attachment")
		attachment.Name = "BallDust"
		local dust = newEmitter("Dust", rgb(trail.DustColorRGB), trail.DustTexture)
		dust.Lifetime = NumberRange.new(trail.DustLifetimeMin, trail.DustLifetimeMax)
		dust.LightInfluence = trail.DustLightInfluence
		dust.Parent = attachment
		local glitter = newEmitter("Glitter", rgb(trail.GlitterColorRGB), trail.GlitterTexture)
		glitter.Lifetime = NumberRange.new(trail.GlitterLifetimeMin, trail.GlitterLifetimeMax)
		glitter.LightEmission = trail.GlitterLightEmission
		glitter.Parent = attachment
		attachment.Parent = workspace.Terrain
		return {
			attachment = attachment,
			dust = dust,
			glitter = glitter,
			diameter = nil,
			dustRate = 0,
			glitterRate = 0,
		}
	end

	local function setRates(emitter: Emitter, dust: number, glitter: number)
		-- Rounded, so a slowly changing speed does not rewrite the property every sample.
		local step = trail.DustRateStep
		dust = math.floor(dust / step + 0.5) * step
		glitter = math.floor(glitter / step + 0.5) * step
		if dust ~= emitter.dustRate then
			emitter.dustRate = dust
			emitter.dust.Rate = dust
		end
		if glitter ~= emitter.glitterRate then
			emitter.glitterRate = glitter
			emitter.glitter.Rate = glitter
		end
	end

	local function acquire(): Emitter?
		local emitter = table.remove(free)
		if emitter then
			return emitter
		end
		if created >= limit then
			return nil
		end
		created += 1
		return create()
	end

	local function release(emitter: Emitter)
		setRates(emitter, 0, 0)
		table.insert(free, emitter)
	end

	local function setDiameter(emitter: Emitter, diameter: number)
		if not rules.needsResize(emitter.diameter, diameter) then
			return
		end
		emitter.diameter = diameter
		local size = rules.dustSize(diameter)
		emitter.dust.Size = NumberSequence.new(size, size * trail.DustGrowth)
		local glitterSize = size * trail.GlitterSizeShare
		emitter.glitter.Size = NumberSequence.new(glitterSize, glitterSize * trail.GlitterEndSizeShare)
		local speed = rules.dustSpeed(diameter)
		local slowest = speed * trail.DustSpeedSlowestShare
		emitter.dust.Speed = NumberRange.new(slowest, speed)
		emitter.glitter.Speed = NumberRange.new(slowest, speed * trail.GlitterSpeedFactor)
	end

	local function place(emitter: Emitter, position: Vector3)
		emitter.attachment.Position = position
	end

	return table.freeze({
		acquire = acquire,
		release = release,
		setRates = setRates,
		setDiameter = setDiameter,
		place = place,
	})
end

return table.freeze(DustEmittersModule)
