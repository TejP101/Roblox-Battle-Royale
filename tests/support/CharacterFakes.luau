-- Simulate two independently delayed engine events: character creation and load return.
-- No eligibility, timeout, slot selection, or movement policy belongs in this fixture.
local CharacterFakes = {}

function CharacterFakes.spawn(callback, ...)
	local ok, message = coroutine.resume(coroutine.create(callback), ...)
	assert(ok, message)
end

local function pause(clock, seconds)
	if seconds == 0 then
		return
	end
	local thread = coroutine.running()
	clock:delay(seconds, function()
		local ok, message = coroutine.resume(thread)
		assert(ok, message)
	end)
	coroutine.yield()
end

function CharacterFakes.player(world, signal, id)
	local attributes, changes = {}, {}
	local player = {
		Parent = world.players, UserId = id, Name = "Player" .. id, DisplayName = "Tester" .. id,
		CharacterAdded = signal(), loads = 0, createDelay = 0, returnDelay = 0,
	}
	function player:SetAttribute(key, value)
		if attributes[key] ~= value then
			attributes[key] = value
			if changes[key] then
				changes[key]:Fire()
			end
		end
	end
	function player:GetAttributeChangedSignal(key)
		changes[key] = changes[key] or signal()
		return changes[key]
	end
	function player:GetAttribute(key)
		return attributes[key]
	end
	function player:die()
		local humanoid = self.Character.humanoid
		humanoid.Health = 0
		humanoid.Died:Fire()
	end
	function player:LoadCharacterAsync()
		self.loads += 1
		self.spawn = self.RespawnLocation
		pause(world.clock, self.createDelay)
		if self.fail then
			error("Simulated avatar failure")
		end
		local character = {
			Parent = world.workspace, root = { Anchored = false }, humanoid = { Health = 100, Died = signal() },
		}
		character.root.Parent = character
		function character:FindFirstChild(name)
			return if name == "HumanoidRootPart" then self.root else nil
		end
		function character:FindFirstChildOfClass(name)
			return if name == "Humanoid" then self.humanoid else nil
		end
		function character:Destroy()
			self.Parent = nil
		end
		self.Character = character
		self.lastCharacter = character
		self.CharacterAdded:Fire(character)
		pause(world.clock, self.returnDelay)
	end
	return player
end

return CharacterFakes
