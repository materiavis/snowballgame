--!strict
-- Snowfall around the camera while an event runs (concept 7.11 "Schneefall-Effekt", Spielraum).
-- Client only: one Attachment in the Terrain above the camera with one ParticleEmitter per event
-- kind (white for Fresh Snow, gold for Golden Snow), spraying downwards in a wide cone. No part,
-- so nothing can collide or be hit; created on the client, so nothing replicates. No asset ids:
-- the emitters use the engine's default particle texture.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

export type Snowfall = {
	setActive: (kind: string, active: boolean) -> (),
	activeKinds: () -> { string },
}

local Snowfall = {}

local function rgb(values: { number }): Color3
	return Color3.fromRGB(values[1], values[2], values[3])
end

-- `colours`: kind -> RGB list. `config` is Config.Events.Snowfall.
function Snowfall.new(config: any, colours: { [string]: { number } }, kinds: { string }): Snowfall
	local anchor = Instance.new("Attachment")
	anchor.Name = "EventSnowfall"

	local emitters: { [string]: ParticleEmitter } = {}
	for _, kind in kinds do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = kind
		emitter.Enabled = false
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.SpreadAngle = Vector2.new(config.SpreadAngle, config.SpreadAngle)
		emitter.Rate = config.Rate
		emitter.Lifetime = NumberRange.new(config.Lifetime)
		emitter.Speed = NumberRange.new(config.Speed)
		emitter.Size = NumberSequence.new(config.Size)
		emitter.Color = ColorSequence.new(rgb(colours[kind] or config.FreshColourRGB))
		emitter.LightEmission = config.LightEmission
		emitter.Parent = anchor
		emitters[kind] = emitter
	end

	local active: { [string]: boolean } = {}
	local follow: RBXScriptConnection? = nil

	local function anyActive(): boolean
		return next(active) ~= nil
	end

	local function place()
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local terrain = Workspace:FindFirstChildOfClass("Terrain")
		if terrain == nil then
			return
		end
		if anchor.Parent ~= terrain then
			anchor.Parent = terrain
		end
		anchor.WorldPosition = camera.CFrame.Position + Vector3.new(0, config.Height, 0)
	end

	local function setActive(kind: string, on: boolean)
		local emitter = emitters[kind]
		if emitter == nil or (active[kind] == true) == on then
			return
		end
		active[kind] = if on then true else nil
		emitter.Enabled = on
		if anyActive() and follow == nil then
			place()
			follow = RunService.RenderStepped:Connect(place)
		elseif not anyActive() and follow then
			follow:Disconnect()
			follow = nil
		end
	end

	local function activeKinds(): { string }
		local list = {}
		for _, kind in kinds do
			if active[kind] then
				table.insert(list, kind)
			end
		end
		return list
	end

	return table.freeze({ setActive = setActive, activeKinds = activeKinds })
end

return table.freeze(Snowfall)
