--!strict
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DevelopmentConfig = require(script.Parent.DevelopmentConfig)
local config = DevelopmentConfig.resolve(DevelopmentConfig.SoloTestingEnabled)
local SpawnService = require(script.Parent.SpawnService)
local TestArena = require(script.Parent.TestArena)
local EliminationService = require(script.Parent.EliminationService)
local MatchRules = require(script.Parent.MatchRules)
local MatchService = {}
local started = false

-- Keep join order separate from the roster locked at countdown expiry.
local connected: { Player } = {}
local locations: { SpawnLocation } = {}
local arenaFocus: BasePart? = nil
local participants: { [Player]: SpawnService.Ticket } = {}
local participantCount = 0
local state = "Waiting"
local roundId = 0
local revision = 0
local deadline: number? = nil
local prepareUntil: number? = nil
local holdReason: string? = nil
local currentRound: EliminationService.Round? = nil
type Result = {
	outcome: string,
	startedAt: number,
	endedAt: number,
	aliveCount: number,
	standings: { EliminationService.Standing },
	winnerUserId: number?,
	winnerName: string?,
}
local result: Result? = nil
local winnerTicket: SpawnService.Ticket? = nil
local updateLobby: () -> ()
-- Roblox cannot interrupt a yielding avatar load. Never overlap two for one player.
local loading: { [Player]: boolean } = {}
local retryRequested = false
-- Countdown, preparation, Active and Results share one timer slot.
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
	-- A Scriptable camera points at the yard but does not stream it in.
	-- Use the anchored deck only while an observer has no character.
	if workspace.StreamingEnabled and arenaFocus then
		local observing = state == "Active" or state == "Results"
		for _, player in connected do
			if observing and not player.Character then
				if not player.ReplicationFocus then player.ReplicationFocus = arenaFocus end
			elseif player.ReplicationFocus == arenaFocus then
				player.ReplicationFocus = nil
			end
		end
	end
	local round = currentRound
	-- Keep the final count independent of avatar cleanup and subsequent joins.
	local alive = if round then round.aliveCount elseif result then result.aliveCount else 0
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
		aliveCount = alive,
		remaining = alive,
		activeStartedAt = if round then round.startedAt elseif result then result.startedAt else nil,
		outcome = if result then result.outcome else nil,
		winnerUserId = if result then result.winnerUserId else nil,
		winnerName = if result then result.winnerName else nil,
		endedAt = if result then result.endedAt else nil,
		standings = if result then result.standings else nil,
	})
end

local resolveRound: (EliminationService.Round) -> ()

local function queueResolution(round: EliminationService.Round)
	if round.batchQueued then
		return
	end
	round.batchQueued = true
	game:GetService("RunService").Heartbeat:Once(function()
		if currentRound == round and state == "Active" then
			resolveRound(round)
			round.batchQueued = false
		end
	end)
end

local function eliminate(round: EliminationService.Round, player: Player)
	if currentRound == round and state == "Active" then
		if EliminationService.remove(round, player, workspace:GetServerTimeNow()) then
			queueResolution(round)
		end
	end
end

local function withdraw(player: Player)
	if winnerTicket and winnerTicket.player == player then
		SpawnService.cancel(winnerTicket)
		winnerTicket = nil
	end
	if currentRound then
		eliminate(currentRound, player)
	end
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
	print(("[Match] Round #%d stopped (%s)."):format(roundId, reason))
	-- A late arrival may already be waiting when a locked entrant leaves.
	-- They can qualify for a fresh countdown, never the canceled attempt.
	if reason == "NotEnoughPlayers" and #connected >= config.minimumPlayers then
		updateLobby()
	end
end

local function finishResults(attemptId: number)
	if state ~= "Results" or roundId ~= attemptId then
		return
	end
	local remaining = assert(deadline) - workspace:GetServerTimeNow()
	if remaining > 0 then
		roundTimer = task.delay(remaining, finishResults, attemptId)
		return
	end
	roundTimer = nil
	pruneDisconnected()
	if winnerTicket then
		SpawnService.cancel(winnerTicket)
		winnerTicket = nil
	end
	-- Keep the arena and connected players. Give anyone who sat out priority
	-- when more players are connected than there are protected pads.
	local played: { Player } = {}
	local waiting: { Player } = {}
	for _, player in connected do
		local entered = #connected > config.maximumPlayers and player:GetAttribute("ResultRoundId") == roundId
		table.insert(if entered then played else waiting, player)
		for _, name in { "ResultRoundId", "Eliminated", "Placement", "SurvivalSeconds", "MatchRoundId" } do
			player:SetAttribute(name, nil)
		end
	end
	for _, player in played do table.insert(waiting, player) end
	connected = waiting
	result = nil
	deadline = nil
	state = "Waiting"
	publish()
	if #connected >= config.minimumPlayers then
		updateLobby()
	end
end

-- Resolve only after the simulation step, including deaths at the deadline.
resolveRound = function(round: EliminationService.Round)
	pruneDisconnected()
	local lastRemoval = EliminationService.flush(round)
	local expired = workspace:GetServerTimeNow() >= round.expires
	local outcome = MatchRules.outcome(round.aliveCount, expired, config.winnerDetectionEnabled)
	if not outcome then
		publish()
		return
	end

	cancelRoundTimer()
	state = "Results"
	-- A terminal elimination ends survival at the event, not at the next frame.
	local terminal = round.aliveCount == 0 or outcome == "Victory"
	local endedAt = if terminal and lastRemoval then lastRemoval else round.expires
	local survivor = EliminationService.finish(round, endedAt)
	-- The last connection can leave after cutoff but before this heartbeat.
	-- Preserve cutoff stats and apply the empty-server rule only at first publication.
	local emptyVictory = outcome == "Victory" and #connected == 0
	if emptyVictory then
		outcome = "Draw"
	end
	local winner = if outcome == "Victory" then survivor else nil
	result = {
		outcome = outcome,
		startedAt = round.startedAt,
		endedAt = endedAt,
		aliveCount = if emptyVictory then 0 else round.aliveCount,
		standings = round.standings,
		winnerUserId = if winner then winner.UserId else nil,
		winnerName = if winner then winner.DisplayName else nil,
	}
	currentRound = nil
	for player, ticket in participants do
		if player == winner and ticket.root and ticket.root.Parent then
			ticket.root.Anchored = true
			winnerTicket = ticket
			participants[player] = nil
			participantCount -= 1
			player:SetAttribute("MatchRoundId", nil)
		else
			withdraw(player)
		end
	end
	deadline = workspace:GetServerTimeNow() + config.resultsSeconds
	roundTimer = task.delay(config.resultsSeconds, finishResults, round.id)
	publish()
	print(("[Match] Round #%d Results (%s)."):format(round.id, outcome))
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
	queueResolution(assert(currentRound))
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
	local startedAt = workspace:GetServerTimeNow()
	local round = EliminationService.new(roundId, startedAt, startedAt + config.activeSeconds)
	currentRound = round
	deadline = round.expires
	for player, ticket in participants do
		local character = assert(ticket.character)
		local humanoid = assert(character:FindFirstChildOfClass("Humanoid"))
		EliminationService.watch(round, player, humanoid, function()
			eliminate(round, player)
		end)
		SpawnService.release(ticket)
	end
	roundTimer = task.delay(config.activeSeconds, finishActive, roundId)
	publish()
	print(("[Match] Round #%d Active with %d participants (%d seconds)."):format(
		roundId, participantCount, config.activeSeconds
	))
end

local function loadParticipant(ticket: SpawnService.Ticket)
	loading[ticket.player] = true
	local success = SpawnService.load(ticket)
	loading[ticket.player] = nil
	-- A load can return after a disconnect, a timeout or another player's failure.
	if not prepareUntil or participants[ticket.player] ~= ticket then
		if retryRequested then updateLobby() end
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
	cancelRoundTimer()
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
	roundTimer = nil
	local cutoff = assert(deadline, "Countdown requires a deadline")
	local now = workspace:GetServerTimeNow()
	if now < cutoff then
		roundTimer = task.delay(cutoff - now, finishCountdown, attemptId)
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

updateLobby = function()
	-- A real membership change can unlock one retry. A failed load alone
	-- cannot start a loop. Wait for canceled loads on retained players.
	if holdReason then
		retryRequested = #connected >= config.minimumPlayers
		if retryRequested then
			for _, player in connected do
				if loading[player] then
					publish()
					return
				end
			end
			retryRequested = false
			holdReason = nil
		end
	end
	if prepareUntil then
		checkPreparation()
		if not prepareUntil then
			return -- The transition already published the new snapshot.
		end
	elseif state == "Active" then
		-- Membership events can run before the expiry callback in the same frame.
		pruneDisconnected()
		if deadline and workspace:GetServerTimeNow() >= deadline then
			queueResolution(assert(currentRound))
			return
		end
	elseif state == "Waiting" and not holdReason and #connected >= config.minimumPlayers then
		state = "Countdown"
		roundId += 1
		deadline = workspace:GetServerTimeNow() + config.countdownSeconds
		roundTimer = task.delay(config.countdownSeconds, finishCountdown, roundId)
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
		locations, arenaFocus = TestArena.build(config.arenaSize)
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
					cancelRoundTimer()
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
