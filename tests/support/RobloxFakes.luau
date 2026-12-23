-- The runner supplies VirtualClock and wraps each unchanged production file
-- as a function. Each world owns its listeners, clock, objects and module cache.
local RobloxFakes = {}

local function signal()
	local listeners = {}
	local event = {}
	function event:Connect(callback)
		table.insert(listeners, callback)
		return { Disconnect = function()
			local index = table.find(listeners, callback)
			if index then
				table.remove(listeners, index)
			end
		end }
	end
	function event:Fire(player)
		for _, callback in table.clone(listeners) do
			callback(player)
		end
	end
	function event:count()
		return #listeners
	end
	return event
end

local function playerService(world)
	local roster = {}
	local players = {
		CharacterAutoLoads = true,
		PlayerAdded = signal(),
		PlayerRemoving = signal(),
	}
	function players:GetPlayers()
		return table.clone(roster)
	end
	local nextId = 0
	function world:join(id)
		nextId += 1
		local player = CharacterFakes.player(self, signal, id or nextId)
		table.insert(roster, player)
		players.PlayerAdded:Fire(player)
		return player
	end
	function world:detach(player)
		local index = table.find(roster, player)
		if index then
			table.remove(roster, index)
		end
		player.Parent = nil
	end
	function world:leave(player)
		-- The departure event can arrive while GetPlayers still includes the player.
		players.PlayerRemoving:Fire(player)
		self:detach(player)
	end
	return players
end

-- Keep a flat creation log. A removed model detaches its descendants from Workspace.
local function object(world, className)
	local item = { ClassName = className, Name = className }
	function item:Destroy()
		self.Parent = nil
	end
	function item:IsA(kind)
		return self.ClassName == kind
	end
	function item:GetChildren()
		local children = {}
		for _, child in world.objects do
			if child.Parent == self then
				table.insert(children, child)
			end
		end
		return children
	end
	function item:FindFirstChild(name)
		for _, child in self:GetChildren() do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function item:FindFirstChildOfClass(kind)
		for _, child in world.objects do
			if child.Parent == self and child.ClassName == kind then
				return child
			end
		end
		return nil
	end
	table.insert(world.objects, item)
	return item
end

local function vector(x, y, z)
	return { X = x, Y = y, Z = z }
end
local enums = {}
for _, kind in { "Material", "SurfaceType", "NormalId", "SurfaceGuiSizingMode",
	"CameraType", "ScreenInsets", "SafeAreaCompatibility", "Font", "EasingStyle", "EasingDirection", "PlaybackState" } do
	enums[kind] = setmetatable({}, { __index = function(_, name) return name end })
end

local function publicationFakes(world)
	-- Tokens let us trace a payload to a real Value assignment. This does
	-- not test Roblox's JSON encoding or network replication.
	local payloads = {}
	local nextId = 0
	local http = {}
	function http:JSONEncode(payload)
		nextId += 1
		local token = "snapshot-" .. nextId
		payloads[token] = table.freeze(table.clone(payload))
		return token
	end

	function http:JSONDecode(token)
		return assert(payloads[token], "Unknown snapshot token")
	end

	local instance = {}
	function instance.new(className)
		if className ~= "StringValue" then
			local allowed = { Model=true, Folder=true, Part=true, SpawnLocation=true,
				WedgePart=true, SurfaceGui=true, Frame=true, Atmosphere=true }
			assert(allowed[className], "SIMULATION LIMIT: Unsupported class " .. className)
			return object(world, className)
		end
		local fields = { Name = className, ClassName = className, Value = "", Changed = signal() }
		return setmetatable({}, {
			__index = fields,
			__newindex = function(object, key, value)
				fields[key] = value
				if key == "Parent" then
					assert(value == world.storage, "Expected ReplicatedStorage")
					assert(not world.status, "Duplicate status instance")
					world.status = object
					world.storage[fields.Name] = object
				end
				-- The service sets its first Value before parenting the instance.
				if fields.Parent and (key == "Value" or key == "Parent") then
					local payload = assert(payloads[fields.Value], "Missing encoded snapshot")
					table.insert(world.snapshots, payload)
					if key == "Value" then
						fields.Changed:Fire(value)
					end
				end
			end,
		})
	end
	function world:sendSnapshot(snapshot)
		self.status.Value = http:JSONEncode(snapshot)
	end
	return http, instance
end

-- Bind the real LocalScript and HUD to inspectable instances. The fixture
-- records assignments and events, without drawing pixels or simulating easing.
local function startClient(world, sources, services, game, task, log, player, viewport)
	local function observable(kind)
		local item = object(world, kind)
		local changes = {}
		function item:GetPropertyChangedSignal(property)
			changes[property] = changes[property] or signal()
			return changes[property]
		end
		return item
	end
	local gui = observable("PlayerGui")
	gui.ChildRemoved = signal()
	world.players.LocalPlayer = player
	function player:WaitForChild(name)
		assert(name == "PlayerGui")
		return gui
	end
	function world.storage:WaitForChild(name)
		return assert(self[name], "Missing replicated value")
	end

	local guiService = observable("GuiService")
	function guiService:GetInsetArea()
		return { Min = vector(164, -58), Max = vector(viewport.X, 0), Height = 58 }
	end
	services.GuiService = guiService
	services.TextChatService = observable("TextChatService")
	local window = observable("ChatWindowConfiguration")
	window.Parent = services.TextChatService
	window.Enabled = viewport.chat ~= nil
	window.AbsolutePosition = vector(0, 0)
	window.AbsoluteSize = viewport.chat or vector(0, 0)
	services.TweenService = {}
	function services.TweenService:Create()
		local function noop() end
		return { Completed = signal(), Play = noop, Cancel = noop, Destroy = noop }
	end

	local instance = {}
	function instance.new(kind, parent)
		local item = observable(kind)
		item.Parent = parent
		if kind == "ScreenGui" then
			item.AbsoluteSize = viewport
		end
		return item
	end
	local function dim(scale, offset)
		return { Scale = scale, Offset = offset }
	end
	local function position(x, dx, y, dy)
		return { X = dim(x, dx), Y = dim(y, dy) }
	end
	local dimensions = {
		new = position,
		fromOffset = function(x, y) return position(0, x, 0, y) end,
		fromScale = function(x, y) return position(x, 0, y, 0) end,
	}
	local workspaceSignals = observable("WorkspaceSignals")
	function world.workspace:GetPropertyChangedSignal(name)
		return workspaceSignals:GetPropertyChangedSignal(name)
	end
	function world:replaceCamera()
		local camera = observable("Camera")
		camera.ViewportSize, camera.FieldOfView, camera.CameraType = viewport, 70, "Custom"
		self.workspace.CurrentCamera = camera
		workspaceSignals:GetPropertyChangedSignal("CurrentCamera"):Fire()
		return camera
	end
	world:replaceCamera()
	local client = { Destroying = signal() }
	for _, name in { "MatchStatusUI", "ResultsUI", "EliminationCamera" } do
		client[name] = { Name = name, Parent = client }
	end
	local properties = { new = table.pack }
	local frames = { new = table.pack, lookAt = function(eye, target) return { eye = eye, target = target } end }
	local cache = {}
	local function requireClient(module)
		assert(module.Parent == client and client[module.Name] == module, "Unexpected client module")
		if not cache[module] then
			cache[module] = sources[module.Name](game, world.workspace, task, instance, module, requireClient, log,
				enums, { new = vector }, { new = vector }, { fromRGB = vector }, dimensions, log,
				{ new = dim }, properties, properties, properties, frames)
		end
		return cache[module]
	end
	sources.Client(game, world.workspace, task, instance, client, requireClient, log)
	return gui, client, window
end

function RobloxFakes.new(sources, options)
	options = options or {}
	local world = { clock = VirtualClock.new(), storage = {}, logs = {}, snapshots = {}, loads = {}, starts = 0 }
	world.objects = {}
	world.workspace = object(world, "Workspace")
	world.lighting = object(world, "Lighting")
	world.lighting.ClockTime = 12
	if options.templateSpawn then
		local spawn = object(world, "SpawnLocation")
		spawn.Parent, spawn.Enabled, spawn.Transparency = world.workspace, true, 0
		local mark = object(world, "Decal")
		mark.Parent, mark.Transparency = spawn, 0.25
	end
	world.players = playerService(world)
	for _ = 1, options.initial or 0 do
		world:join()
	end
	world.initial = world.players:GetPlayers()
	function world:latest()
		return self.snapshots[#self.snapshots]
	end

	-- Count transitions, not every roster update published during Active.
	function world:activeStarts()
		local count = 0
		for i, snapshot in self.snapshots do
			if snapshot.state == "Active" and (i == 1 or self.snapshots[i - 1].state ~= "Active") then
				count += 1
			end
		end
		return count
	end

	local http, instance = publicationFakes(world)
	-- Flush one-shot heartbeats after already queued events at this timestamp.
	local heartbeat = {}
	function heartbeat:Once(callback)
		return world.clock:delay(0, callback)
	end
	local services = {
		Players = world.players,
		Workspace = world.workspace,
		Lighting = world.lighting,
		ReplicatedStorage = world.storage,
		HttpService = http,
		RunService = { Heartbeat = heartbeat, IsStudio = function() return options.studio ~= false end },
	}
	local game = {}
	function game:GetService(name)
		return assert(services[name], "SIMULATION LIMIT: Unsupported service " .. name)
	end
	local workspace = world.workspace
	workspace.GetServerTimeNow = function() return world.clock:now() end
	local task = {
		spawn = CharacterFakes.spawn,
		delay = function(...) return world.clock:delay(...) end,
		cancel = function(event) world.clock:cancel(event) end,
	}
	local function log(message)
		table.insert(world.logs, tostring(message))
	end

	-- Use object identity to check the real require paths and cache per world.
	local server = { Name = "Server" }
	local modules = {}
	local cache = {}
	for _, name in { "DevelopmentConfig", "MatchService", "SpawnService", "TestArena", "EliminationService", "MatchRules" } do
		local child = { Name = name, Parent = server }
		server[name] = child
		modules[child] = assert(sources[name], "Missing source " .. name)
	end
	local function loadModule(child)
		local source = assert(modules[child], "Unknown module reference")
		if cache[child] == nil then
			table.insert(world.loads, child.Name)
			cache[child] = source(game, workspace, task, instance, child, loadModule, log,
				enums, { new = vector }, { new = vector }, { fromRGB = vector }, { fromScale = vector }, log)
			-- Keep existing scenarios multiplayer. Override only the switch, never the rules.
			if child == server.DevelopmentConfig and not options.useDefaultMode then
				local config = table.clone(cache[child])
				config.SoloTestingEnabled = options.solo == true
				cache[child] = table.freeze(config)
			end
		end
		return cache[child]
	end
	function world:start()
		sources.Server(game, workspace, task, instance, server, loadModule, log)
		self.starts += 1
	end
	function world:settings()
		local config = loadModule(server.DevelopmentConfig)
		return config.resolve(config.SoloTestingEnabled)
	end
	function world:spawner()
		return loadModule(server.SpawnService)
	end
	function world:arena()
		return loadModule(server.TestArena)
	end
	function world:startClient(player, viewport)
		return startClient(self, sources, services, game, task, log, player, viewport or vector(1280, 720))
	end
	world.ui = sources.MatchStatusUI()
	function world:describe(player, snapshot)
		return self.ui.describe(snapshot or self:latest(), player:GetAttribute("MatchRoundId"), self.clock:now())
	end
	function world:service()
		return loadModule(server.MatchService)
	end
	return world
end

return RobloxFakes
