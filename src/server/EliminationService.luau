--!strict
-- Only the Player objects present at release can earn a result. A reconnect
-- has a different identity even when it has the same UserId.
local EliminationService = {}

export type Standing = {
	userId: number,
	placement: number,
	survivalSeconds: number,
	eliminated: boolean,
}

export type Round = {
	id: number,
	startedAt: number,
	expires: number,
	alive: { [Player]: RBXScriptConnection },
	aliveCount: number,
	batchQueued: boolean,
	pending: { [Player]: number },
	standings: { Standing },
}

function EliminationService.new(id: number, startedAt: number, expires: number): Round
	return {
		id = id, startedAt = startedAt, expires = expires,
		alive = {}, aliveCount = 0, batchQueued = false, pending = {}, standings = {},
	}
end

function EliminationService.watch(round: Round, player: Player, humanoid: Humanoid, onDeath: () -> ())
	assert(not round.alive[player], "Duplicate admission")
	round.alive[player] = humanoid.Died:Connect(onDeath)
	round.aliveCount += 1
	player:SetAttribute("Eliminated", false)
end

function EliminationService.remove(round: Round, player: Player, now: number): boolean
	local listener = round.alive[player]
	if not listener or now > round.expires then
		return false
	end
	-- Claim the removal before any callbacks or character cleanup can repeat it.
	round.alive[player] = nil
	round.aliveCount -= 1
	listener:Disconnect()
	round.pending[player] = now
	return true
end

local function record(round: Round, player: Player, place: number, at: number, eliminated: boolean)
	local seconds = math.max(0, math.min(at, round.expires) - round.startedAt)
	table.insert(round.standings, {
		userId = player.UserId, placement = place, survivalSeconds = seconds, eliminated = eliminated,
	})
	if player.Parent then
		player:SetAttribute("Placement", place)
		player:SetAttribute("SurvivalSeconds", seconds)
		player:SetAttribute("Eliminated", eliminated)
		player:SetAttribute("ResultRoundId", round.id)
	end
end

function EliminationService.flush(round: Round): number?
	local lastRemoval: number? = nil
	for player, at in round.pending do
		-- Everyone removed in this step shares the place after the survivors.
		record(round, player, round.aliveCount + 1, at, true)
		lastRemoval = math.max(lastRemoval or at, at)
	end
	table.clear(round.pending)
	return lastRemoval
end

function EliminationService.finish(round: Round, at: number): Player?
	local winner: Player? = nil
	for player, listener in round.alive do
		listener:Disconnect()
		record(round, player, 1, at, false)
		if round.aliveCount == 1 then
			winner = player
		end
	end
	table.clear(round.alive)
	return winner
end

return table.freeze(EliminationService)
