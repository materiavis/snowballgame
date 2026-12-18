--!strict
-- Runs the hatch reveal (concept 7.9, times in Config.Eggs.Reveal): the egg wobbles, cracks in the
-- light of its rarity, the pet pops out with the effect of its rarity, and the card holds. Legendary
-- and Secret add a banner and a soft colour at the screen edges. Tweens and timers only.
--
-- It stands at the station, or on the screen, under the HUD, when the player could not see all of it there. A new
-- hatch replaces a running reveal at once. From HoldAt on a press ends it: the prompt's keys, a
-- click, or a tap on the world. One reveal is one set of instances; the end destroys all of it.
--
-- Playtest handles: PlayerGui.EggReveal (attributes Rarity, Phase = Wobble, Crack, Burst or Hold, Host =
-- Station or Screen) with Reveal.{Egg, Glow, Burst, Pet}, and PlayerGui.EggRevealTint.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = script.Parent.Parent.Parent
local UiFolder = Client:WaitForChild("Ui")
local Components = require(UiFolder:WaitForChild("Components"))
local Layout = require(UiFolder:WaitForChild("Layout"))
local Theme = require(UiFolder:WaitForChild("Theme"))
local PopupController = require(Client:WaitForChild("Controllers"):WaitForChild("PopupController"))
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local EggsConfig = require(Config:WaitForChild("Eggs")) :: any
local PetUi = require(Config:WaitForChild("PetUi")) :: any
local EggLayout = require(script.Parent:WaitForChild("EggLayout"))
local EggStationView = require(script.Parent:WaitForChild("EggStationView"))
local Parts = require(script.Parent:WaitForChild("EggRevealParts"))

local Motion = Components.Motion
local Ui = Theme.Config
local Look = PetUi.EggReveal
local Times = EggsConfig.Reveal

local GUI_NAME = "EggReveal"
local TINT_NAME = "EggRevealTint"
local HATCHED_POPUP = "PetHatched"

export type Station = { adornee: Instance, offset: Vector3 }
export type EggReveal = {
	-- `fewer`: no wobble, burst or tint; egg, light, card and banner stay.
	play: (view: EggStationView.Reveal, station: Station?, screen: Layout.Screen, fewer: boolean) -> (),
	isRunning: () -> boolean,
	-- The station is gone. A reveal that stood there starts again on the screen.
	leaveStation: (adornee: Instance) -> (),
	-- Something covers the reveal: it ends, and the pop-up tells about the pet instead.
	interrupt: () -> (),
	stop: () -> (),
}

local EggReveal = {}

local function positionOf(station: Station): Vector3?
	local adornee = station.adornee
	if adornee:IsA("Attachment") then
		return adornee.WorldPosition + station.offset
	elseif adornee:IsA("BasePart") then
		return adornee.Position + station.offset
	end
	return nil
end

-- Skip with the keys of the prompt, so the hand stays where it is.
local function isSkip(input: InputObject): boolean
	local prompt = Ui.Prompts.Default
	local key = input.KeyCode.Name
	return key == prompt.KeyboardKeyCode
		or key == prompt.GamepadKeyCode
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

-- `onEnd` runs when no reveal runs any more, not when another one took over.
function EggReveal.new(playerGui: Instance, onEnd: () -> ()): EggReveal
	local token = 0
	-- `moves`: the same reveal starts again on the screen.
	local stopCurrent: ((moves: boolean?) -> ())? = nil
	local current: { station: Station?, play: () -> () }? = nil

	local function interrupt()
		if stopCurrent then
			token += 1
			stopCurrent()
			-- The server's pop-up usually came while it was muted. If not, it shows when it comes.
			if PopupController.unmute(HATCHED_POPUP) then
				PopupController.show(HATCHED_POPUP)
			end
			onEnd()
		end
	end

	-- A reveal at the station moves with the world: the player can turn away from it.
	local function isSeen(station: Station, screen: Layout.Screen, scale: number): boolean
		local camera = workspace.CurrentCamera
		local world = positionOf(station)
		if camera == nil or world == nil then
			return false
		end
		local point, isVisible = camera:WorldToScreenPoint(world)
		local box = EggLayout.revealBox(Layout, scale, { x = point.X, y = point.Y }, Look)
		return isVisible and EggLayout.stillSeen(Layout, screen, Ui, box, Look)
	end

	-- The host gui, and where the reveal's middle is on the screen.
	local function host(station: Station?, screen: Layout.Screen, scale: number): (LayerCollector, EggLayout.Rect)
		local size = Look.Size * scale
		local camera = workspace.CurrentCamera
		local world = station and positionOf(station)
		if station and world and camera then
			local point, isVisible = camera:WorldToScreenPoint(world)
			local box = EggLayout.revealBox(Layout, scale, { x = point.X, y = point.Y }, Look)
			if isVisible and EggLayout.inSight(Layout, screen, Ui, box) then
				local gui = Instance.new("BillboardGui")
				gui.Adornee = station.adornee
				gui.StudsOffsetWorldSpace = station.offset
				gui.Size = UDim2.fromOffset(size, size)
				-- The middle of the reveal is below the middle of its square.
				gui.SizeOffset = Vector2.new(0, Look.CentreY / Look.Size - 0.5)
				gui.LightInfluence = 0
				gui.AlwaysOnTop = true
				gui.ClipsDescendants = false
				gui.Active = false
				gui:SetAttribute("Host", "Station")
				return gui, box
			end
		end
		local gui = Instance.new("ScreenGui")
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		gui.DisplayOrder = Ui.DisplayOrder.Hud - 1 -- behind the HUD, like at the station
		gui:SetAttribute("Host", "Screen")
		return gui, EggLayout.revealBox(Layout, scale, EggLayout.revealCentre(Layout, screen, Ui, Look), Look)
	end

	local play: (EggStationView.Reveal, Station?, Layout.Screen, boolean, boolean?) -> ()
	play = function(
		view: EggStationView.Reveal,
		station: Station?,
		screen: Layout.Screen,
		fewer: boolean,
		bannerDone: boolean?
	)
		token += 1
		local mine = token
		if stopCurrent then
			stopCurrent()
		end
		local scale = Layout.scale(screen, Ui)
		local big = Look.Effects[view.rarity].Big == true
		local gui, box = host(station, screen, scale)
		gui.Name = GUI_NAME
		gui.ResetOnSpawn = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui:SetAttribute("Rarity", view.rarity)
		gui:SetAttribute("Phase", "Wobble")

		local measures = Parts.measures(scale)
		local stage = Parts.stage(measures)
		if gui:IsA("ScreenGui") then
			local centre = EggLayout.revealCentre(Layout, screen, Ui, Look)
			stage.Position =
				UDim2.fromOffset(math.floor(centre.x - measures.Size / 2), math.floor(centre.y - measures.CentreY))
		end
		stage.Parent = gui
		local egg, crack, glow = Parts.egg(view, stage, measures)
		local tintGui: ScreenGui? = nil
		local connections: { RBXScriptConnection } = {}
		local bannerLater = big and EggLayout.bannerMeets(Layout, screen, Ui, box, Look)
		gui.Parent = playerGui

		-- The banner of a replaced reveal still comes: the moment belongs to the player.
		local bannerShown = not big or bannerDone == true
		local petShown = false
		local function banner()
			if not bannerShown then
				bannerShown = true
				PopupController.banner(view.rarity)
			end
		end
		local function stop(moves: boolean?)
			stopCurrent = nil
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			-- Before the egg has opened, a reveal that only moves must not give the rarity away.
			if petShown or not moves then
				banner()
			end
			gui:Destroy()
			if tintGui then
				tintGui:Destroy()
			end
		end
		stopCurrent = stop
		current = {
			station = station,
			play = function()
				stop(true)
				play(view, nil, screen, fewer, bannerShown)
			end,
		}
		local function finish()
			if mine == token and stopCurrent then
				stop()
				-- The next hatch may be answered behind a window right away.
				PopupController.unmute(HATCHED_POPUP)
				onEnd()
			end
		end
		local function at(seconds: number, callback: () -> ())
			task.delay(seconds, function()
				if mine == token and stopCurrent then
					callback()
				end
			end)
		end

		-- The reveal shows the pet, the server's pop-up would only repeat it (ADR 0020). It can come
		-- before or after the hatch attribute. Muted only while the reveal is seen: looked at a few
		-- times a second, not every frame. Once the pet has been shown in full there is no second start.
		local atStation = gui:GetAttribute("Host") == "Station"
		local holds = false
		local function keepMuted()
			if atStation and station and not isSeen(station, screen, scale) then
				if holds then
					interrupt()
				elseif current then
					current.play()
				end
				return
			end
			PopupController.mute(HATCHED_POPUP, Look.MuteSeconds)
			at(Look.MuteSeconds * 0.9, keepMuted)
		end
		keepMuted()

		local wobble: Tween
		if fewer then
			local pulse = Instance.new("UIScale")
			pulse.Parent = egg
			wobble = TweenService:Create(
				pulse,
				TweenInfo.new(Times.CrackAt / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true),
				{ Scale = Look.PulseScale }
			)
		else
			egg.Rotation = -Times.WobbleDegrees
			local swings = math.max(0, math.floor(Times.CrackAt / (2 * Times.WobbleSwing) + 0.5) - 1)
			wobble = TweenService:Create(
				egg,
				TweenInfo.new(Times.WobbleSwing, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, swings, true),
				{ Rotation = Times.WobbleDegrees }
			)
		end
		wobble:Play()

		at(Times.CrackAt, function()
			gui:SetAttribute("Phase", "Crack")
			wobble:Cancel()
			egg.Rotation = 0
			crack.Visible = true
			glow.Visible = true
		end)

		at(Times.BurstAt, function()
			gui:SetAttribute("Phase", "Burst")
			petShown = true
			egg.Visible = false
			glow.Visible = false
			local rest = Times.HoldAt - Times.BurstAt
			if not fewer then
				local burst = Parts.burst(view, stage, measures, scale)
				Motion.tween(burst.flecks, rest, { Size = UDim2.fromOffset(measures.Size, measures.Size) })
				Motion.tween(burst.bars, rest, { Rotation = Look.BarTurn })
				for _, ring in burst.rings do
					Motion.tween(ring.frame, rest, { Size = UDim2.fromOffset(ring.size, ring.size) })
					Motion.tween(ring.stroke, rest, { Transparency = Look.RingEnd })
				end
			end
			local pet, petScale = Parts.pet(view, Ui.Text.PetHatched, stage, measures)
			Components.scaleText(stage, scale)
			petScale.Scale = Look.PopScale
			pet.Visible = true
			Motion.tween(petScale, Times.PopSeconds, { Scale = 1 })
			if big then
				if not bannerLater then
					banner()
				end
				if not fewer then
					local created = Instance.new("ScreenGui")
					created.Name = TINT_NAME
					created.ResetOnSpawn = false
					created.ScreenInsets = Enum.ScreenInsets.None
					created.DisplayOrder = Ui.DisplayOrder.Hud - 2
					tintGui = created
					for _, frame in Parts.tint(view, created, measures.TintWidth) do
						Motion.tween(frame, Look.TintSeconds, { BackgroundTransparency = Look.TintTransparency })
					end
					created.Parent = playerGui
				end
			end
		end)

		at(Times.HoldAt, function()
			gui:SetAttribute("Phase", "Hold")
			holds = true
			table.insert(
				connections,
				UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
					if not processed and isSkip(input) then
						finish()
					end
				end)
			)
			table.insert(
				connections,
				UserInputService.TouchTapInWorld:Connect(function(_position: Vector2, processed: boolean)
					if not processed then
						finish()
					end
				end)
			)
		end)

		at(if big then Times.BigEndAt else Times.EndAt, finish)
	end

	return table.freeze({
		interrupt = interrupt,
		leaveStation = function(adornee: Instance)
			local running = current
			if stopCurrent and running and running.station and running.station.adornee == adornee then
				running.play()
			end
		end,
		play = play,
		isRunning = function(): boolean
			return stopCurrent ~= nil
		end,
		stop = function()
			token += 1
			if stopCurrent then
				stopCurrent()
			end
		end,
	})
end

return table.freeze(EggReveal)
