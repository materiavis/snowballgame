--!strict
-- EventService (Simulator only, concept 7.11, ADR 0019): the per-server events Fresh Snow
-- (double growth) and Golden Snow (every sale counts three times). They run on this server's
-- own clock and apply to every player on it. The schedule rules are in the pure EventSchedule.
--
-- No client sends anything for events. The server writes the state as attributes on
-- ReplicatedStorage[Config.Events.StateFolderName] with server-time timestamps, and the client
-- (EventHudController) computes the countdown and shows the effects itself. BallService reads
-- GrowthMultiplier() at every growth step, SellService reads IsActive("GoldenSnow") at every
-- sale, so an effect starts and stops exactly with the event.
--
-- In Studio at PlaceId 0, switches on ServerScriptService and diagnostics on the state folder
-- support playtests (EventSwitches). Live servers skip all of it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local EventsConfig = require(Config:WaitForChild("Events")) :: any
local EconomyConfig = require(Config:WaitForChild("Economy")) :: any
local UiConfig = require(Config:WaitForChild("Ui")) :: any

local EventSchedule = require(script:WaitForChild("EventSchedule"))
local EventSwitches = require(script:WaitForChild("EventSwitches"))

local Services = script.Parent.Parent:WaitForChild("Services")
local PopupService = require(Services:WaitForChild("PopupService"))

local FRESH = "FreshSnow"
local GOLDEN = "GoldenSnow"

local EventService = {}

local isStudio = RunService:IsStudio()
local studioTools = isStudio and game.PlaceId == 0
local started = false
local schedule: EventSchedule.Schedule? = nil
local folder: Folder? = nil
local announcements = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function log(message: string)
	if isStudio then
		print(`[EventService] {message}`)
	end
end

local function specs(): { [string]: EventSchedule.Spec }
	return {
		[FRESH] = {
			interval = EventsConfig.FreshSnowInterval,
			duration = EventsConfig.FreshSnowDuration,
			announce = EventsConfig.FreshSnowAnnounce,
		},
		-- Concept 7.11 names no announcement for Golden Snow.
		[GOLDEN] = {
			interval = EventsConfig.GoldenSnowInterval,
			duration = EventsConfig.GoldenSnowDuration,
			announce = 0,
		},
	}
end

-- The one place events talk to players (announcement 10 s ahead, start, purchased extra).
-- AnnouncementService (#50) replaces this function; until then it is a centre pop-up for
-- everyone on the server (PopupService). The buyer's name is not sent here: pop-ups carry no
-- free text, so the HUD shows it from the FreshSnowBuyer attribute.
local function announce(kind: string, what: string, numbers: { number }?)
	local keys = UiConfig.EventPopups[kind]
	local key = keys and keys[what]
	if key == nil then
		return
	end
	if PopupService.showAll(key, numbers) then
		announcements += 1
		if studioTools and folder then
			local names = EventsConfig.DiagnosticAttributes
			folder:SetAttribute(names.Announcements, announcements)
			folder:SetAttribute(names.LastAnnouncement, key)
		end
	end
end

local function announceEvent(event: EventSchedule.Event)
	if event.what == "Announce" then
		announce(event.kind, "Announce", { event.seconds or 0 })
	elseif event.extra then
		announce(event.kind, "Extra", nil)
	elseif event.what == "Started" then
		local multiplier = if event.kind == FRESH
			then EventsConfig.FreshSnowGrowthMultiplier
			else EconomyConfig.SellMultipliedBonuses[EventsConfig.GoldenSnowSellBonus]
		announce(event.kind, "Started", { multiplier })
	end
end

local function round(value: number): number
	return math.round(value * 10) / 10
end

-- Replicated state (every server): written on change only, the client counts down itself.
local function publish()
	local events = schedule
	local target = folder
	if events == nil or target == nil then
		return
	end
	local names = EventsConfig.StateAttributes
	local fresh = events.track(FRESH) :: EventSchedule.TrackState
	local golden = events.track(GOLDEN) :: EventSchedule.TrackState
	target:SetAttribute(names.FreshSnowNextAt, fresh.nextAt)
	target:SetAttribute(names.FreshSnowEndsAt, fresh.endsAt)
	target:SetAttribute(names.FreshSnowBuyer, fresh.buyer or "")
	target:SetAttribute(names.GoldenSnowNextAt, golden.nextAt)
	target:SetAttribute(names.GoldenSnowEndsAt, golden.endsAt)
end

local function activeKinds(at: number): { string }
	local events = schedule
	local active = {}
	if events then
		for _, kind in events.kinds() do
			if events.isActive(kind, at) then
				table.insert(active, kind)
			end
		end
	end
	return active
end

-- Studio diagnostics: written every step, so NextIn counts down for a reader.
local function writeDiagnostics(at: number)
	local events = schedule
	local target = folder
	if events == nil or target == nil then
		return
	end
	local names = EventsConfig.DiagnosticAttributes
	local nextKind, nextAt = events.nextEvent()
	target:SetAttribute(names.Active, table.concat(activeKinds(at), ","))
	target:SetAttribute(names.Next, nextKind)
	target:SetAttribute(names.NextAt, nextAt)
	target:SetAttribute(names.NextIn, round(math.max(0, nextAt - at)))
	target:SetAttribute(names.GrowthMultiplier, EventService.GrowthMultiplier())
	target:SetAttribute(
		names.SellBonusFlags,
		if EventService.IsActive(GOLDEN) then EventsConfig.GoldenSnowSellBonus else ""
	)
	target:SetAttribute(names.TimeScale, events.scale())
	for _, kind in events.kinds() do
		local track = events.track(kind) :: EventSchedule.TrackState
		target:SetAttribute(names[`{kind}Starts`], track.starts)
		target:SetAttribute(names[`{kind}LastStartedAt`], track.lastStartedAt)
		target:SetAttribute(names[`{kind}LastEndedAt`], track.lastEndedAt)
	end
end

local function describe(event: EventSchedule.Event): string
	local parts = { event.kind, string.lower(event.what), `at={round(event.at)}` }
	if event.endsAt then
		table.insert(parts, `endsAt={round(event.endsAt)}`)
	end
	if event.nextAt then
		table.insert(parts, `nextAt={round(event.nextAt)}`)
	end
	if event.seconds then
		table.insert(parts, `in={event.seconds}s`)
	end
	if event.extra then
		table.insert(parts, `extra buyer={event.buyer or "?"}`)
	end
	return table.concat(parts, " ")
end

local function handle(events: { EventSchedule.Event })
	if #events == 0 then
		return
	end
	for _, event in events do
		local line = describe(event)
		log(line)
		if studioTools and folder then
			folder:SetAttribute(EventsConfig.DiagnosticAttributes.LastLine, line)
		end
		announceEvent(event)
	end
	publish()
end

local function step()
	local events = schedule
	if events == nil then
		return
	end
	local at = now()
	handle(events.step(at))
	if studioTools then
		writeDiagnostics(at)
	end
end

local function setUpStudio(events: EventSchedule.Schedule)
	EventSwitches.bind(ServerScriptService, EventsConfig.Kinds, EventsConfig.Studio, EventsConfig.GoldenSnowInterval, {
		startIn = function(kind: string, seconds: number): string
			events.startIn(kind, now(), seconds)
			publish()
			step()
			local track = events.track(kind) :: EventSchedule.TrackState
			return `next {kind} at {round(track.nextAt)} (in {seconds} s)`
		end,
		endNow = function(kind: string): string
			local event = events.endNow(kind, now())
			step()
			return if event then `{kind} ended` else `{kind} was not running`
		end,
		setTimeScale = function(scale: number): string
			events.setScale(now(), scale)
			publish()
			step()
			local parts = {}
			for _, kind in events.kinds() do
				table.insert(parts, `{kind} every {round(events.scaledInterval(kind) :: number)} s`)
			end
			return table.concat(parts, ", ")
		end,
		timeScale = function(): number
			return events.scale()
		end,
		extraFreshSnow = function(player: Player): string
			local ok, refusal = EventService.StartExtraFreshSnow(player)
			return if ok then "extra Fresh Snow started" else `refused: {refusal}`
		end,
	})
end

function EventService.Start()
	if started then
		return
	end
	started = true

	local stateFolder = Instance.new("Folder")
	stateFolder.Name = EventsConfig.StateFolderName
	folder = stateFolder
	local events = EventSchedule.new(EventsConfig.Kinds, specs(), now())
	schedule = events
	publish()
	stateFolder.Parent = ReplicatedStorage

	if studioTools then
		setUpStudio(events)
		writeDiagnostics(now())
	end

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < EventsConfig.StepInterval then
			return
		end
		accumulator = 0
		step()
	end)

	local fresh = events.track(FRESH) :: EventSchedule.TrackState
	local golden = events.track(GOLDEN) :: EventSchedule.TrackState
	print(
		`[EventService] started freshSnow={EventsConfig.FreshSnowInterval}s/{EventsConfig.FreshSnowDuration}s`
			.. ` goldenSnow={EventsConfig.GoldenSnowInterval}s/{EventsConfig.GoldenSnowDuration}s`
			.. ` nextFreshIn={round(fresh.nextAt - now())}s nextGoldenIn={round(golden.nextAt - now())}s`
			.. ` studioSwitches={studioTools}`
	)
end

-- Whether an event kind (Config.Events.Kinds) is running now. False before Start.
function EventService.IsActive(kind: string): boolean
	local events = schedule
	return events ~= nil and events.isActive(kind, now())
end

-- Growth factor of the events for every ball on this server: Config.Events.
-- FreshSnowGrowthMultiplier while Fresh Snow runs, else 1. Read by BallService per step.
function EventService.GrowthMultiplier(): number
	return if EventService.IsActive(FRESH) then EventsConfig.FreshSnowGrowthMultiplier else 1
end

-- The extra Fresh Snow of the developer product "Neuschnee sofort" (9.3): starts Fresh Snow
-- for everyone on this server now, or extends a running one to the later end. The regular
-- cadence is not moved. The HUD shows the buyer's display name. Only server code calls this
-- (the receipt handler of #9.3); it checks its argument anyway. Returns false and the reason
-- ("NotStarted", "BadBuyer") without starting anything.
function EventService.StartExtraFreshSnow(buyer: Player): (boolean, string?)
	local events = schedule
	if events == nil then
		return false, "NotStarted"
	end
	if typeof(buyer) ~= "Instance" or not buyer:IsA("Player") or buyer.Parent ~= Players then
		return false, "BadBuyer"
	end
	local event = events.startExtra(FRESH, now(), buyer.DisplayName)
	if event then
		handle({ event })
	end
	if studioTools then
		writeDiagnostics(now())
	end
	return true, nil
end

return EventService
