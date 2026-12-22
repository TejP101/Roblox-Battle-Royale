--!strict
-- One ticket owns one spawn attempt, even if Roblox finishes loading it late.
local SpawnService = {}

export type Ticket = {
	player: Player,
	location: SpawnLocation,
	character: Model?,
	root: BasePart?,
	started: boolean,
	loaded: boolean,
	canceled: boolean,
}

function SpawnService.new(player: Player, location: SpawnLocation): Ticket
	return {
		player = player,
		location = location,
		character = nil,
		root = nil,
		started = false,
		loaded = false,
		canceled = false,
	}
end

local function removeCharacter(player: Player, character: Model)
	if player.Character == character then
		player.Character = nil
	end
	character:Destroy()
end

function SpawnService.cancel(ticket: Ticket)
	ticket.canceled = true
	local player = ticket.player
	if player.RespawnLocation == ticket.location then
		player.RespawnLocation = nil
	end
	if ticket.character then
		removeCharacter(player, ticket.character)
		ticket.character = nil
		ticket.root = nil
	end
end

local function freeze(ticket: Ticket, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- Never leave an uncontrolled model in the yard while other players load.
	if ticket.canceled or not root then
		removeCharacter(ticket.player, character)
		return
	end
	ticket.character = character
	root.Anchored = true
	ticket.root = root
end

function SpawnService.isReady(ticket: Ticket): boolean
	local character, root = ticket.character, ticket.root
	if not ticket.loaded or not character or not root or not character.Parent then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return ticket.player.Character == character
		and character:FindFirstChild("HumanoidRootPart") == root
		and root.Anchored
		and humanoid ~= nil
		and humanoid.Health > 0
end

function SpawnService.load(ticket: Ticket): boolean
	local player = ticket.player
	if ticket.started or ticket.canceled or player.Character then
		return false
	end
	-- Claim the ticket before yielding, even if CharacterAdded hasn't fired yet.
	ticket.started = true

	-- CharacterAdded can run before LoadCharacterAsync returns. Freeze immediately.
	-- A pending engine load cannot be stopped. Keep its guard until it fires or returns.
	player.RespawnLocation = ticket.location
	local connection: RBXScriptConnection
	connection = player.CharacterAdded:Connect(function(character)
		connection:Disconnect()
		freeze(ticket, character)
	end)
	local success, message = pcall(function()
		player:LoadCharacterAsync()
	end)
	connection:Disconnect()
	if player.RespawnLocation == ticket.location then
		player.RespawnLocation = nil
	end
	-- Also handle deferred events when the load finishes before the connection runs.
	local character = player.Character
	if character and not ticket.character then
		freeze(ticket, character)
	end
	if not success then
		print(("[Match] Character load failed: %s"):format(tostring(message)))
		return false
	end
	ticket.loaded = true
	return SpawnService.isReady(ticket)
end

function SpawnService.release(ticket: Ticket)
	local root = assert(ticket.root, "Cannot release a missing character")
	root.Anchored = false
end

return SpawnService
