--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local config = require(script.Parent.DevelopmentConfig)
local MatchService = {}
local started = false

local connected: { [Player]: boolean } = {}
local connectedCount = 0
local state = "Waiting"
local roundId = 0
local revision = 0
local deadline: number? = nil
local ready = false

-- One persistent value lets late readers get a complete snapshot without a request.
local status = Instance.new("StringValue")
status.Name = "MatchStatus"

local function publish()
	revision += 1
	status.Value = HttpService:JSONEncode({
		revision = revision,
		roundId = roundId,
		state = state,
		deadline = deadline,
		connectedCount = connectedCount,
		minimumPlayers = config.minimumPlayers,
		remaining = 0, -- Living entrants. Nobody has spawned in Session 1.
	})
end

local function cancelCountdown()
	state = "Waiting"
	deadline = nil
	print(("[Match] Countdown #%d canceled. Waiting for more players."):format(roundId))
end

local function finishCountdown(attemptId: number)
	-- A canceled timer may wake up during a newer countdown.
	if state ~= "Countdown" or attemptId ~= roundId or ready then
		return
	end

	-- Recheck membership at the deadline in case a removal callback is still queued.
	for player in connected do
		if player.Parent ~= Players then
			connected[player] = nil
			connectedCount -= 1
		end
	end
	if connectedCount < config.minimumPlayers then
		cancelCountdown()
		publish()
		return
	end

	-- Session 1 ends here. Keep publishing connection changes without restarting.
	ready = true
	deadline = nil
	publish()
	print(("[Match] Countdown #%d complete. Ready for spawning. Holding here."):format(roundId))
end

local function updateLobby()
	if not ready then
		if state == "Waiting" and connectedCount >= config.minimumPlayers then
			state = "Countdown"
			roundId += 1
			deadline = workspace:GetServerTimeNow() + config.countdownSeconds
			task.delay(config.countdownSeconds, finishCountdown, roundId)
			print(("[Match] Countdown #%d started (%d seconds)."):format(roundId, config.countdownSeconds))
		elseif state == "Countdown" and connectedCount < config.minimumPlayers then
			cancelCountdown()
		end
	end

	publish()
	print(("[Match] %s | %d connected, %d required."):format(state, connectedCount, config.minimumPlayers))
end

function MatchService.start()
	if started then
		return
	end
	started = true

	Players.PlayerAdded:Connect(function(player)
		if not connected[player] then
			connected[player] = true
			connectedCount += 1
			updateLobby()
		end
	end)

	-- PlayerRemoving can fire while GetPlayers() still includes this player.
	Players.PlayerRemoving:Connect(function(player)
		if connected[player] then
			connected[player] = nil
			connectedCount -= 1
			updateLobby()
		end
	end)

	for _, player in Players:GetPlayers() do
		if not connected[player] then
			connected[player] = true
			connectedCount += 1
		end
	end
	updateLobby()
	status.Parent = ReplicatedStorage
end

return MatchService
