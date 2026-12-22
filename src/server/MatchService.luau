--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DevelopmentConfig = require(script.Parent.DevelopmentConfig)
local config = DevelopmentConfig.resolve(DevelopmentConfig.SoloTestingEnabled)
local SpawnService = require(script.Parent.SpawnService)
local TestArena = require(script.Parent.TestArena)
local MatchService = {}
local started = false

-- Keep join order separate from the roster locked at countdown expiry.
local connected: { Player } = {}
local locations: { SpawnLocation } = {}
local participants: { [Player]: SpawnService.Ticket } = {}
local participantCount = 0
local state = "Waiting"
local roundId = 0
local revision = 0
local deadline: number? = nil
local prepareUntil: number? = nil
local holdReason: string? = nil
-- Preparation and Active each own this slot exclusively.
local roundTimer: thread? = nil

local function cancelRoundTimer()
	if roundTimer then
		task.cancel(roundTimer)
		roundTimer = nil
	end
end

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
		connectedCount = #connected,
		minimumPlayers = config.minimumPlayers,
		participantCount = participantCount,
		preparing = prepareUntil ~= nil,
		held = holdReason ~= nil,
		holdReason = holdReason,
		hudEnabled = config.hudEnabled,
		soloTesting = config.soloTesting,
		-- No elimination tracking yet. Avoid reporting zero survivors during play.
		remaining = if state == "Active" then nil else 0,
	})
end

local function withdraw(player: Player)
	local ticket = participants[player]
	if ticket then
		participants[player] = nil
		participantCount -= 1
		player:SetAttribute("MatchRoundId", nil)
		SpawnService.cancel(ticket)
	end
end

-- A removal callback may still be queued at a transition boundary.
local function pruneDisconnected()
	for i = #connected, 1, -1 do
		local player = connected[i]
		if player.Parent ~= Players then
			table.remove(connected, i)
			withdraw(player)
		end
	end
end

local function hold(reason: string)
	cancelRoundTimer()
	-- Failure and timeout callbacks can beat a queued PlayerRemoving event.
	pruneDisconnected()
	state = "Waiting"
	deadline = nil
	prepareUntil = nil
	holdReason = reason
	for player in participants do
		withdraw(player)
	end
	publish()
	print(("[Match] Round #%d held (%s). Restart Studio play to retry."):format(roundId, reason))
end

-- Use the same absolute deadline as the HUD. A scheduled wakeup alone
-- is not proof that the server clock has reached the deadline.
local function finishActive(attemptId: number)
	local expires = deadline
	if state ~= "Active" or attemptId ~= roundId or not expires then
		return
	end
	roundTimer = nil -- This callback is already running.
	local remaining = expires - workspace:GetServerTimeNow()
	if remaining > 0 then
		roundTimer = task.delay(remaining, finishActive, attemptId)
		return
	end
	pruneDisconnected()
	hold(if participantCount == 0 then "Empty" else "TimeExpired")
end

-- No yielding between the last readiness check and releasing all characters.
local function checkPreparation()
	local limit = prepareUntil
	if not limit then
		return
	end
	pruneDisconnected()
	if participantCount < config.minimumPlayers then
		hold("NotEnoughPlayers")
		return
	end
	if workspace:GetServerTimeNow() >= limit then
		hold("SpawnTimeout")
		return
	end
	for _, ticket in participants do
		if not ticket.loaded then
			return
		end
		if not SpawnService.isReady(ticket) then
			hold("SpawnFailed")
			return
		end
	end

	cancelRoundTimer()
	prepareUntil = nil
	state = "Active"
	deadline = workspace:GetServerTimeNow() + config.activeSeconds
	for _, ticket in participants do
		SpawnService.release(ticket)
	end
	roundTimer = task.delay(config.activeSeconds, finishActive, roundId)
	publish()
	print(("[Match] Round #%d Active with %d participants (%d seconds)."):format(
		roundId, participantCount, config.activeSeconds
	))
end

local function loadParticipant(ticket: SpawnService.Ticket)
	local success = SpawnService.load(ticket)
	-- A load can return after a disconnect, a timeout or another player's failure.
	if not prepareUntil or participants[ticket.player] ~= ticket then
		return
	end
	if not success and ticket.player.Parent == Players then
		hold("SpawnFailed")
		return
	end
	local previousCount = #connected
	checkPreparation()
	-- Pruning a detached player consumes their queued removal. If we're still
	-- preparing, no transition has published the smaller roster yet.
	if prepareUntil and #connected ~= previousCount then
		publish()
	end
end

local function cancelCountdown()
	state = "Waiting"
	deadline = nil
	print(("[Match] Countdown #%d canceled. Waiting for more players."):format(roundId))
end

local function preparationTimeout(attemptId: number)
	local limit = prepareUntil
	if not limit or roundId ~= attemptId then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now < limit then
		roundTimer = task.delay(limit - now, preparationTimeout, attemptId)
		return
	end
	roundTimer = nil
	hold("SpawnTimeout")
end

local function finishCountdown(attemptId: number)
	if state ~= "Countdown" or attemptId ~= roundId or prepareUntil then
		return
	end
	local cutoff = assert(deadline, "Countdown requires a deadline")
	local now = workspace:GetServerTimeNow()
	if now < cutoff then
		task.delay(cutoff - now, finishCountdown, attemptId)
		return
	end
	pruneDisconnected()
	if #connected < config.minimumPlayers then
		cancelCountdown()
		publish()
		return
	end

	local entrants = math.min(#connected, config.maximumPlayers)
	if #locations < entrants then
		hold("SpawnFailed")
		return
	end

	-- Register the whole roster before starting any asynchronous avatar loads.
	deadline = nil
	prepareUntil = workspace:GetServerTimeNow() + config.spawnTimeoutSeconds
	local ordered: { SpawnService.Ticket } = {}
	for i = 1, entrants do
		local player = connected[i]
		local ticket = SpawnService.new(player, locations[i])
		table.insert(ordered, ticket)
		participants[player] = ticket
		player:SetAttribute("MatchRoundId", roundId)
	end
	participantCount = entrants
	publish()
	print(("[Match] Countdown #%d complete. Preparing %d participants."):format(roundId, entrants))
	roundTimer = task.delay(config.spawnTimeoutSeconds, preparationTimeout, attemptId)
	for _, ticket in ordered do
		if participants[ticket.player] == ticket then
			task.spawn(loadParticipant, ticket)
		end
	end
end

local function updateLobby()
	if prepareUntil then
		checkPreparation()
		if not prepareUntil then
			return -- The transition already published the new snapshot.
		end
	elseif state == "Active" then
		-- Membership events can run before the expiry callback in the same frame.
		pruneDisconnected()
		if participantCount == 0 then
			hold("Empty")
			return
		elseif deadline and workspace:GetServerTimeNow() >= deadline then
			hold("TimeExpired")
			return
		end
	elseif state == "Waiting" and not holdReason and #connected >= config.minimumPlayers then
		state = "Countdown"
		roundId += 1
		deadline = workspace:GetServerTimeNow() + config.countdownSeconds
		task.delay(config.countdownSeconds, finishCountdown, roundId)
		print(("[Match] Countdown #%d started (%d seconds)."):format(roundId, config.countdownSeconds))
	elseif state == "Countdown" and #connected < config.minimumPlayers then
		cancelCountdown()
	end

	publish()
	print(("[Match] %s | %d connected, %d required."):format(state, #connected, config.minimumPlayers))
end

function MatchService.start()
	if started or not game:GetService("RunService"):IsStudio() then
		return
	end
	started = true

	if config.testArenaEnabled then
		locations = TestArena.build(config.arenaSize)
	end
	Players.PlayerAdded:Connect(function(player)
		if player.Parent == Players and not table.find(connected, player) then
			-- Resolve the old roster first. A replacement cannot mask a dip below
			-- the minimum, and a delayed timer cannot extend the admission window.
			pruneDisconnected()
			if state == "Countdown" and deadline then
				if #connected < config.minimumPlayers then
					cancelCountdown()
				elseif workspace:GetServerTimeNow() >= deadline then
					finishCountdown(roundId)
				end
			end
			table.insert(connected, player)
			updateLobby()
		end
	end)

	-- PlayerRemoving can fire while GetPlayers() still includes this player.
	Players.PlayerRemoving:Connect(function(player)
		local index = table.find(connected, player)
		if index then
			table.remove(connected, index)
			withdraw(player)
			pruneDisconnected()
			updateLobby()
		end
	end)

	for _, player in Players:GetPlayers() do
		if not table.find(connected, player) then
			table.insert(connected, player)
		end
	end
	updateLobby()
	status.Parent = ReplicatedStorage
end

return MatchService
