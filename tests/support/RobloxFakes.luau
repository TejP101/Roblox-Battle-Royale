-- The runner supplies VirtualClock and wraps each unchanged production file
-- as a function. Each world owns its listeners, clock, objects and module cache.
local RobloxFakes = {}

local function signal()
	local listeners = {}
	local event = {}
	function event:Connect(callback)
		table.insert(listeners, callback)
	end
	function event:Fire(player)
		for _, callback in listeners do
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
	function world:join()
		local player = { Parent = players }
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

	local instance = {}
	function instance.new(className)
		assert(className == "StringValue", "SIMULATION LIMIT: Unsupported class " .. className)
		local fields = { Name = className, ClassName = className, Value = "" }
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
				end
			end,
		})
	end
	return http, instance
end

function RobloxFakes.new(sources, options)
	options = options or {}
	local world = { clock = VirtualClock.new(), storage = {}, logs = {}, snapshots = {}, loads = {}, starts = 0 }
	world.players = playerService(world)
	for _ = 1, options.initial or 0 do
		world:join()
	end
	world.initial = world.players:GetPlayers()
	function world:latest()
		return self.snapshots[#self.snapshots]
	end

	local http, instance = publicationFakes(world)
	local services = {
		Players = world.players,
		ReplicatedStorage = world.storage,
		HttpService = http,
		RunService = { IsStudio = function() return options.studio ~= false end },
	}
	local game = {}
	function game:GetService(name)
		return assert(services[name], "SIMULATION LIMIT: Unsupported service " .. name)
	end
	local workspace = { GetServerTimeNow = function() return world.clock:now() end }
	local task = { delay = function(...) world.clock:delay(...) end }
	local function log(message)
		table.insert(world.logs, tostring(message))
	end

	-- Use object identity to check the real require paths and cache per world.
	local server = { Name = "Server" }
	local modules = {}
	local cache = {}
	for _, name in { "DevelopmentConfig", "MatchService" } do
		local child = { Name = name, Parent = server }
		server[name] = child
		modules[child] = assert(sources[name], "Missing source " .. name)
	end
	local function loadModule(child)
		local source = assert(modules[child], "Unknown module reference")
		if cache[child] == nil then
			table.insert(world.loads, child.Name)
			cache[child] = source(game, workspace, task, instance, child, loadModule, log)
		end
		return cache[child]
	end
	function world:start()
		sources.Server(game, workspace, task, instance, server, loadModule, log)
		self.starts += 1
	end
	function world:service()
		return loadModule(server.MatchService)
	end
	return world
end

return RobloxFakes
