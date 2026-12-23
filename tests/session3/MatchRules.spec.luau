local function start(newWorld, solo)
	local w = newWorld({ initial = if solo then 1 else 2, solo = solo })
	w:start()
	w.clock:advance(if solo then 3 else 5)
	return w, w.initial
end

local function result(w, outcome)
	w.clock:advance(0)
	local s = w:latest()
	assert(s.state == "Results" and s.outcome == outcome and not s.held and s.deadline == s.endedAt + 5, "Expected " .. outcome)
	if outcome ~= "Victory" then
		assert(not s.winnerUserId and not s.winnerName, "Unexpected winner")
	end
	return s
end

return {
	K01 = function(newWorld)
		local w, p = start(newWorld)
		w.clock:advance(7)
		p[2]:die()
		local s = result(w, "Victory")
		assert(s.winnerUserId == p[1].UserId and s.winnerName == p[1].DisplayName, "Wrong winner")
		assert(s.aliveCount == 1 and s.activeStartedAt == 5, "Results lost survivor count or start time")
		assert(w:describe(p[1]).counter == "1  ALIVE", "Winner shown as zero alive")
		assert(s.endedAt == 12 and p[1]:GetAttribute("SurvivalSeconds") == 7, "Wrong final time")
		assert(p[1].Character.root.Anchored and not p[2].Character, "Winner not preserved or loser leaked")
	end,

	K02 = function(newWorld)
		local w, p = start(newWorld)
		p[2]:die()
		assert(w:latest().state == "Active", "Winner before batch completed")
		p[1]:die()
		local s = result(w, "Draw")
		assert(s.standings[1].placement == 1 and s.standings[2].placement == 1, "Last pair must tie")
	end,

	K03 = function(newWorld)
		local w, p = start(newWorld)
		p[1]:die()
		w:leave(p[2])
		result(w, "Draw")
	end,

	K04 = function(newWorld)
		local w, p = start(newWorld)
		w:leave(p[1])
		w:leave(p[2])
		assert(result(w, "Draw").connectedCount == 0, "Empty server won")
	end,

	K05 = function(newWorld)
		local w, p = start(newWorld)
		w.clock:advance(60)
		local s = result(w, "Draw")
		assert(s.aliveCount == 2, "Timeout lost final survivor count")
		assert(s.endedAt == 65 and #s.standings == 2, "Wrong expiry")
		for _, player in p do
			assert(player:GetAttribute("SurvivalSeconds") == 60 and player:GetAttribute("Placement") == 1, "Timeout tie")
		end
	end,

	K06 = function(newWorld)
		local w, p = start(newWorld)
		w.clock:delay(60, function() p[1]:die() end)
		w.clock:advance(60)
		assert(result(w, "Victory").winnerUserId == p[2].UserId, "Death at cutoff ignored")
	end,

	K07 = function(newWorld)
		local w, p = start(newWorld)
		w.clock:delay(60, function() p[1]:die() end)
		w.clock:delay(60, function() p[2]:die() end)
		w.clock:advance(60)
		local s = result(w, "Draw")
		assert(s.standings[1].eliminated and s.standings[2].eliminated, "Cutoff deaths missed")
	end,

	K08 = function(newWorld)
		local w, p = start(newWorld, true)
		w.clock:advance(25)
		assert(w:latest().state == "Active", "Instant training victory")
		p[1]:die()
		result(w, "TrainingEliminated")
		assert(p[1]:GetAttribute("SurvivalSeconds") == 25 and p[1].loads == 1, "Wrong training stats")
	end,

	K09 = function(newWorld)
		local w = start(newWorld, true)
		w.clock:advance(600)
		assert(result(w, "TrainingComplete").endedAt == 603, "Wrong training duration")
	end,

	K10 = function(newWorld)
		local w, p = start(newWorld)
		w:leave(p[2])
		local s = result(w, "Victory")
		w:leave(p[1])
		local empty = result(w, "Victory")
		assert(empty.connectedCount == 0 and empty.winnerUserId == s.winnerUserId, "Published victory revoked")
		local back = w:join(p[1].UserId)
		local final = result(w, "Victory")
		assert(final.winnerUserId == s.winnerUserId and final.endedAt == s.endedAt and final.aliveCount == 1, "Recomputed result")
		assert(not p[1].Character and not back:GetAttribute("ResultRoundId") and back.loads == 0, "Rejoin credited")
	end,

	K11 = function(newWorld)
		local w, p = start(newWorld)
		w.clock:advance(59.99)
		p[1]:die()
		-- Server time crosses expiry before the queued resolution runs.
		w.workspace.GetServerTimeNow = function() return w.clock:now() + 0.02 end
		w:leave(p[2])
		w:leave(p[1])
		w.clock:advance(0)
		local s = w:latest()
		assert(s.state == "Results" and s.connectedCount == 0 and s.outcome == "Draw", "First publication awarded empty server")
		assert(not s.winnerUserId and not s.winnerName and s.aliveCount == 0, "Empty result retained a winner")
		assert(s.deadline == w.workspace:GetServerTimeNow() + 5, "Delayed frame shortened Results")
		for _, snapshot in w.snapshots do
			assert(snapshot.outcome ~= "Victory", "Transient empty victory")
		end
	end,

	K12 = function(newWorld)
		local w, p = start(newWorld)
		local cutoff = w:latest().deadline
		w.clock:advance(59.99)
		-- The timer has not run yet, but the server clock is already past cutoff.
		w.workspace.GetServerTimeNow = function() return w.clock:now() + 0.02 end
		assert(w.workspace:GetServerTimeNow() > cutoff and w:latest().state == "Active", "Missed boundary window")
		p[1]:die()
		w.clock:advance(0.02)
		local s = w:latest()
		assert(s.outcome == "Draw" and s.aliveCount == 2 and not s.winnerUserId, "Post-deadline death affected outcome")
		assert(s.endedAt == cutoff and #s.standings == 2, "Cutoff or roster changed")
		for _, row in s.standings do
			assert(not row.eliminated and row.placement == 1 and row.survivalSeconds == 60, "Late death changed standings")
		end
	end,
}
