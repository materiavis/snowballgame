--!strict
-- Runs the real Roblox-facing UI modules headless (ADR 0020). Lune's Instances reject unknown
-- classes, properties, enum items and wrong value types, so building a component here proves that
-- every name it uses exists in Roblox's reflection data. Signals, tweens, timers and services are
-- stand-ins: this shows that the code runs and what it sets, not how Roblox draws it.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox") :: any
local TestKit = require("../../TestKit")
local TextMetrics = require("./TextMetrics")

type Signal = { Connect: (any, (...any) -> ()) -> any, fire: (...any) -> () }

export type Harness = {
	load: (path: string) -> any, -- e.g. "Client/Ui/Components"
	own: (item: any) -> any, -- an Instance the test made itself: destroyed after the spec file
	screen: (width: number, height: number) -> any, -- a ScreenGui of that size
	fire: (item: any, signal: string, ...any) -> (), -- "Activated", "prop:AbsoluteSize" ...
	advance: (seconds: number) -> (),
	finishTweens: () -> (),
	tweens: () -> { any }, -- playing now
	layout: (root: any) -> (), -- call after placing, before reading sizes
	resize: (gui: any, width: number, height: number) -> (), -- another screen size, laid out
	rect: (item: any) -> (number, number, number, number),
	services: { [string]: any }, -- stand-ins a test may add to
	stubs: { [string]: any }, -- source path -> value that replaces the module
	screenSize: { width: number, height: number }, -- of ScreenGuis the modules create
	Enum: any,
}

local Harness = {}

local ID = "HarnessId"
local signals: { [string]: Signal } = {}
local screens: { [string]: { width: number, height: number } } = {}
local trees: { () -> any } = {} -- the top Instance of everything a test built, or nil
local nextId = 0

-- Frees everything built so far. A signal holds its callbacks, and through them every module and
-- Instance of a test, and Lune frees an Instance only when it is destroyed. Runs after every spec
-- file; a sweep that builds a setup per screen calls it between two screens.
function Harness.release()
	for _, treeOf in trees do
		local tree = treeOf()
		if type(tree) == "userdata" then -- a test may use a plain table as the player
			tree:Destroy()
		end
	end
	table.clear(trees)
	table.clear(signals)
	table.clear(screens)
end
TestKit.afterFile(Harness.release)

-- Lune hands out a new userdata on each access, so state hangs on an id attribute.
local function idOf(item: any): string
	local id = item:GetAttribute(ID)
	if id == nil then
		nextId += 1
		id = tostring(nextId)
		item:SetAttribute(ID, id)
	end
	return id
end

local function newSignal(): Signal
	local callbacks: { [any]: (...any) -> () } = {}
	local signal = {}
	function signal.Connect(_self: any, callback: (...any) -> ()): any
		local connection = { Connected = true }
		function connection.Disconnect()
			connection.Connected = false
			callbacks[connection] = nil
		end
		callbacks[connection] = callback
		return connection
	end
	function signal.fire(...: any)
		for _, callback in table.clone(callbacks) do
			callback(...)
		end
	end
	return signal
end

local function signalOf(item: any, name: string): Signal
	local key = `{idOf(item)}/{name}`
	signals[key] = signals[key] or newSignal()
	return signals[key]
end

-- The rect of an object in its parent's, from Size, Position, AnchorPoint and SizeConstraint.
local function within(item: any, px: number, py: number, pw: number, ph: number): (number, number, number, number)
	local size, position, anchor = item.Size, item.Position, item.AnchorPoint
	local baseW = if item.SizeConstraint == roblox.Enum.SizeConstraint.RelativeYY then ph else pw
	local baseH = if item.SizeConstraint == roblox.Enum.SizeConstraint.RelativeXX then pw else ph
	local w, h = size.X.Scale * baseW + size.X.Offset, size.Y.Scale * baseH + size.Y.Offset
	if item:FindFirstChildOfClass("UIAspectRatioConstraint") then
		w, h = math.min(w, h), math.min(w, h)
	end
	return px + position.X.Scale * pw + position.X.Offset - anchor.X * w,
		py + position.Y.Scale * ph + position.Y.Offset - anchor.Y * h,
		w,
		h
end

-- Position and size in the ScreenGui.
local function rect(item: any): (number, number, number, number)
	local id = item:GetAttribute(ID)
	local fixed = id and screens[id]
	if fixed then
		return 0, 0, fixed.width, fixed.height
	end
	local parent = item.Parent
	if parent == nil or not item:IsA("GuiObject") then
		return 0, 0, 0, 0
	end
	return within(item, rect(parent))
end

local function install()
	local function signal(class: string, name: string)
		roblox.implementProperty(class, name, function(item: any)
			return signalOf(item, name)
		end)
	end
	signal("Instance", "Destroying")
	signal("Instance", "AttributeChanged")
	signal("GuiObject", "InputBegan")
	signal("GuiObject", "InputEnded")
	signal("GuiObject", "SelectionGained")
	signal("GuiObject", "SelectionLost")
	signal("GuiButton", "Activated")
	signal("NumberValue", "Changed")
	roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(item: any, name: string)
		local _ = item[name] -- errors on an unknown property
		return signalOf(item, `prop:{name}`)
	end)
	roblox.implementMethod("Instance", "GetAttributeChangedSignal", function(item: any, name: string)
		return signalOf(item, `attr:{name}`)
	end)
	roblox.implementMethod("Instance", "WaitForChild", function(item: any, name: string)
		local child = item:FindFirstChild(name)
		assert(child, `WaitForChild would wait forever for {name} in {item.Name}`)
		return child
	end)
end

install()

-- AbsoluteSize has no default in the reflection data, so a new object gets Roblox's value for an
-- object outside a ScreenGui.
local function create(class: string, screenSize: { width: number, height: number }): any
	local item = roblox.Instance.new(class)
	if item:IsA("GuiBase2d") then
		item.AbsoluteSize = roblox.Vector2.zero
		item.AbsolutePosition = roblox.Vector2.zero
	end
	if class == "TextLabel" or class == "TextButton" then
		item.TextBounds = roblox.Vector2.zero -- no default either
	end
	if class == "ScreenGui" then
		screens[idOf(item)] = { width = screenSize.width, height = screenSize.height }
		item.AbsoluteSize = roblox.Vector2.new(screenSize.width, screenSize.height)
	end
	return item
end

-- TextBounds from the font's real widths: with TextScaled as large as it fits, else on one line.
-- Returns whether they changed.
local function measure(item: any, w: number, h: number): boolean
	local constraint = item:FindFirstChildOfClass("UITextSizeConstraint")
	if item.Text == "" or (constraint == nil and item.TextScaled) then
		return false
	end
	local drawn = if item.RichText then string.gsub(item.Text, "<[^>]+>", "") else item.Text
	local width, height, _
	if item.TextScaled then
		_, width, height = TextMetrics.fit(item.Font.Name, drawn, constraint.MaxTextSize, w, h)
	else
		width, height = TextMetrics.width(item.Font.Name, drawn, item.TextSize), item.TextSize
	end
	local bounds = roblox.Vector2.new(width, height)
	if item.TextBounds ~= bounds then
		item.TextBounds = bounds
		signalOf(item, "prop:TextBounds").fire()
		return true
	end
	return false
end

-- What the passes of layout() need to know about a class, asked once.
local kinds: { [string]: { gui: boolean, text: boolean } } = {}
local function kindOf(item: any): { gui: boolean, text: boolean }
	local class = item.ClassName
	local kind = kinds[class]
	if kind == nil then
		kind = { gui = item:IsA("GuiObject"), text = class == "TextLabel" or class == "TextButton" }
		kinds[class] = kind
	end
	return kind
end

-- Writes the absolute rects below `root` and fires the size signals, like Roblox's layout step. From
-- the top down, so every rect is computed once. Again, at most three times, while something
-- changed, because a handler may resize an object already visited, and a measured text moves the
-- icon beside it.
local function layout(root: any)
	local changed = false
	local function visit(parent: any, px: number, py: number, pw: number, ph: number)
		for _, item in parent:GetChildren() do
			local kind = kindOf(item)
			local x, y, w, h = 0, 0, 0, 0
			if kind.gui then
				x, y, w, h = within(item, px, py, pw, ph)
				local size = roblox.Vector2.new(w, h)
				local resized = item.AbsoluteSize ~= size
				item.AbsoluteSize = size
				item.AbsolutePosition = roblox.Vector2.new(x, y)
				if resized then
					changed = true
					signalOf(item, "prop:AbsoluteSize").fire()
				end
				if kind.text then
					changed = measure(item, w, h) or changed
				end
			end
			visit(item, x, y, w, h)
		end
	end
	for _ = 1, 3 do
		changed = false
		visit(root, rect(root))
		if not changed then
			break
		end
	end
end

local function resize(gui: any, width: number, height: number)
	screens[idOf(gui)] = { width = width, height = height }
	gui.AbsoluteSize = roblox.Vector2.new(width, height)
	signalOf(gui, "prop:AbsoluteSize").fire()
	layout(gui)
end

-- Compiled once per run: every test loads the same modules again.
local bytecodes: { [string]: any } = {}
local function bytecodeOf(source: string): any
	local bytecode = bytecodes[source]
	if bytecode == nil then
		bytecode = luau.compile(fs.readFile(source))
		bytecodes[source] = bytecode
	end
	return bytecode
end

-- A script or folder of src/, as the game tree the place files build.
local function node(name: string, path: string?, parent: any): any
	local self: any = { Name = name, path = path, Parent = parent, mounts = {} }
	function self.FindFirstChild(_self: any, child: string): any
		if self.mounts[child] then
			return self.mounts[child]
		end
		if self.path == nil then
			return nil
		end
		for _, candidate in { `{self.path}/{child}.luau`, `{self.path}/{child}/init.luau` } do
			if fs.isFile(candidate) then
				local folder = if string.sub(candidate, -10) == "init.luau" then `{self.path}/{child}` else nil
				local created = node(child, folder or `{self.path}/{child}`, self)
				created.source = candidate
				self.mounts[child] = created
				return created
			end
		end
		if fs.isDir(`{self.path}/{child}`) then
			self.mounts[child] = node(child, `{self.path}/{child}`, self)
			return self.mounts[child]
		end
		return nil
	end
	function self.WaitForChild(_self: any, child: string): any
		local found = self:FindFirstChild(child)
		assert(found, `{self.path or self.Name} has no {child}`)
		return found
	end
	return self
end

function Harness.new(): Harness
	local now = 0
	local timers: { { at: number, callback: () -> () } } = {}
	local playing: { any } = {}
	local modules: { [string]: any } = {}
	local stubs: { [string]: any } = {}
	local screenSize = { width = 844, height = 390 }
	local spawnedThreads: { [thread]: boolean } = setmetatable({}, { __mode = "k" }) :: any

	local function resume(thread: thread, ...: any)
		local ok, problem = coroutine.resume(thread, ...)
		if not ok then
			error(problem, 0) -- reaches the test
		end
	end

	-- A thread of its own, so the callback may wait.
	local function spawnThread(callback: (...any) -> (), ...: any)
		local thread = coroutine.create(callback)
		spawnedThreads[thread] = true
		resume(thread, ...)
	end

	-- Anywhere else this would stop the test runner's own thread: nothing resumes it, and the run
	-- would end there without a failure.
	local function wait(seconds: number): number
		local thread = coroutine.running()
		if not spawnedThreads[thread] then
			error("RobloxHarness: task.wait outside task.spawn would stop the whole test run", 2)
		end
		table.insert(timers, {
			at = now + seconds,
			callback = function()
				resume(thread)
			end,
		})
		coroutine.yield()
		return seconds
	end

	local taskLibrary = {
		-- Runs with the next advance(), also advance(0).
		defer = function(callback: () -> ())
			table.insert(timers, { at = now, callback = callback })
		end,
		delay = function(seconds: number, callback: (...any) -> (), ...: any)
			local args = table.pack(...)
			table.insert(timers, {
				at = now + seconds,
				callback = function()
					callback(table.unpack(args, 1, args.n))
				end,
			})
		end,
		spawn = spawnThread,
		wait = wait,
	}

	local function createTween(_self: any, item: any, info: any, goal: { [string]: any }): any
		local tween: any = { Completed = newSignal(), Instance = item, Info = info, Goal = goal }
		for name in goal do
			local _ = item[name] -- errors on an unknown property
		end
		function tween.Play()
			table.insert(playing, tween)
		end
		local function leave(): boolean
			local index = table.find(playing, tween)
			if index then
				table.remove(playing, index)
			end
			return index ~= nil
		end
		function tween.Cancel()
			if leave() then
				tween.Completed.fire(roblox.Enum.PlaybackState.Cancelled)
			end
		end
		function tween.finish()
			if leave() then
				-- A tween of a destroyed instance ends like any other in Roblox.
				local alive = pcall(function()
					for name, value in goal do
						item[name] = value
					end
				end)
				if alive and goal.Value and item:IsA("NumberValue") then
					signalOf(item, "Changed").fire(goal.Value)
				end
				tween.Completed.fire(roblox.Enum.PlaybackState.Completed)
			end
		end
		return tween
	end

	local shared = node("Shared", "src/shared", nil)
	local client = node("Client", "src/client", nil)
	client.mounts.PlaceControllers = node("PlaceControllers", "src/places/simulator/client", client) -- script.Parent.Parent is Client
	client.mounts.LobbyControllers = node("LobbyControllers", "src/places/lobby/client", client)
	local replicated = node("ReplicatedStorage", nil, nil)
	replicated.mounts.Shared = shared
	shared.Parent = replicated
	local services: { [string]: any } = {
		ReplicatedStorage = replicated,
		TweenService = { Create = createTween },
		UserInputService = { TouchEnabled = false },
	}

	local requireNode: (any) -> any
	local function environment(scriptNode: any): { [string]: any }
		return {
			script = scriptNode,
			workspace = services.Workspace,
			game = {
				PlaceId = 0,
				GetService = function(_self: any, name: string): any
					return assert(services[name], `no stand-in for service {name}`)
				end,
			},
			require = requireNode,
			os = {
				clock = function(): number
					return now
				end,
			},
			Instance = {
				new = function(class: string): any
					return create(class, screenSize)
				end,
			},
			Enum = roblox.Enum,
			Color3 = roblox.Color3,
			UDim = roblox.UDim,
			UDim2 = roblox.UDim2,
			Vector2 = roblox.Vector2,
			Vector3 = roblox.Vector3,
			CFrame = roblox.CFrame,
			ColorSequence = roblox.ColorSequence,
			ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
			NumberSequence = roblox.NumberSequence,
			NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
			TweenInfo = {
				new = function(time: number, style: any, direction: any, repeats: number?, reverses: boolean?): any
					return {
						Time = time,
						EasingStyle = style,
						EasingDirection = direction,
						RepeatCount = repeats or 0,
						Reverses = reverses,
					}
				end,
			},
			task = taskLibrary,
		}
	end

	requireNode = function(module: any): any
		local source = assert(module.source, `{module.path or module.Name} is not a module`)
		if stubs[source] ~= nil then
			return stubs[source]
		end
		if modules[source] == nil then
			local chunk = luau.load(bytecodeOf(source), {
				debugName = source,
				environment = environment(module) :: any,
				injectGlobals = true,
			})
			modules[source] = chunk()
		end
		return modules[source]
	end

	table.insert(trees, function()
		local players = services.Players
		return if players then players.LocalPlayer else nil
	end)

	return {
		load = function(path: string): any
			local roots: { [string]: any } = { Client = client, Shared = shared }
			local current: any = nil
			for _, part in string.split(path, "/") do
				current = if current == nil then roots[part] else current:WaitForChild(part)
			end
			return requireNode(current)
		end,
		own = function(item: any): any
			table.insert(trees, function()
				return item
			end)
			return item
		end,
		screen = function(width: number, height: number): any
			local gui = create("ScreenGui", { width = width, height = height })
			table.insert(trees, function()
				return gui
			end)
			return gui
		end,
		fire = function(item: any, name: string, ...: any)
			signalOf(item, name).fire(...)
		end,
		task = taskLibrary,
		advance = function(seconds: number)
			now += seconds
			-- Callbacks may add timers; those wait for the next advance unless already due.
			local index = 1
			while index <= #timers do
				if timers[index].at <= now then
					table.remove(timers, index).callback()
					index = 1
				else
					index += 1
				end
			end
		end,
		finishTweens = function()
			for _, tween in table.clone(playing) do
				-- Endless tweens (spinner) never finish.
				if tween.Info.RepeatCount >= 0 then
					tween.finish()
				end
			end
		end,
		tweens = function(): { any }
			return playing
		end,
		rect = rect,
		layout = layout,
		resize = resize,
		services = services,
		stubs = stubs,
		screenSize = screenSize,
		Enum = roblox.Enum,
	}
end

return table.freeze(Harness)
