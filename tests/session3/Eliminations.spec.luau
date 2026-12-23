local function start(newWorld, count)
	local w = newWorld({ initial = count })
	w:start()
	w.clock:advance(5)
	assert(w:latest().aliveCount == count and w:latest().activeStartedAt == 5, "Wrong starting count or time")
	return w, w.initial
end

return {
	J01 = function(newWorld)
		local w, p = start(newWorld, 4)
		w.clock:advance(2.5)
		p[1]:die()
		w.clock:advance(0)
		assert(w:latest().aliveCount == 3 and w:latest().state == "Active", "Death did not change count")
		assert(p[1]:GetAttribute("Placement") == 4 and p[1]:GetAttribute("SurvivalSeconds") == 2.5, "Wrong stats")
		assert(p[1]:GetAttribute("Eliminated") and p[1]:GetAttribute("ResultRoundId") == 1, "Missing elimination")
	end,

	J02 = function(newWorld)
		local w, p = start(newWorld, 3)
		local event = p[1].Character.humanoid.Died
		p[1]:die()
		event:Fire()
		w.clock:advance(0)
		local before = w:latest()
		event:Fire()
		w.clock:advance(1)
		assert(before.aliveCount == 2 and event:count() == 0 and w:latest() == before, "Duplicate death")
	end,

	J03 = function(newWorld)
		local w, p = start(newWorld, 3)
		p[1]:die()
		w:leave(p[1])
		w.players.PlayerRemoving:Fire(p[1])
		w.clock:advance(0)
		assert(w:latest().aliveCount == 2 and w:latest().connectedCount == 2, "Double removal")
		w.clock:advance(60)
		assert(#w:latest().standings == 3, "Missing or repeated standing")
	end,

	J04 = function(newWorld)
		local w, p = start(newWorld, 3)
		local event = p[2].Character.humanoid.Died
		w:leave(p[2])
		event:Fire()
		w.clock:advance(0)
		assert(event:count() == 0 and w:latest().aliveCount == 2, "Death after disconnect")
	end,

	J05 = function(newWorld)
		local w, p = start(newWorld, 4)
		p[1]:die()
		p[2]:die()
		w.clock:advance(0)
		assert(p[1]:GetAttribute("Placement") == 3 and p[2]:GetAttribute("Placement") == 3, "Tie broken by event order")
		w.clock:advance(3)
		p[3]:die()
		w.clock:advance(0)
		assert(p[3]:GetAttribute("Placement") == 2 and p[4]:GetAttribute("Placement") == 1, "Final placement")
	end,

	J06 = function(newWorld)
		local w, p = start(newWorld, 2)
		local late = w:join()
		w:leave(p[1])
		w.clock:advance(0)
		local spectator = w:join()
		for _, outsider in { late, spectator } do
			assert(outsider.loads == 0 and not outsider:GetAttribute("MatchRoundId"), "Late admission")
			assert(not outsider:GetAttribute("Placement") and not outsider:GetAttribute("ResultRoundId"), "Late credit")
		end
		assert(#w:latest().standings == 2 and w:latest().winnerUserId == p[2].UserId, "Outsider affected outcome")
	end,

	J07 = function(newWorld)
		local w, p = start(newWorld, 3)
		w:leave(p[1])
		local back = w:join(p[1].UserId)
		p[2]:die()
		w.clock:advance(0)
		assert(w:latest().winnerUserId == p[3].UserId and back.loads == 0, "Reconnect restored")
		assert(not back:GetAttribute("Placement") and not back:GetAttribute("SurvivalSeconds"), "Rejoin credit")
	end,

	J08 = function(newWorld)
		local w, p = start(newWorld, 3)
		local gui = w:startClient(p[1])
		local counter = gui:FindFirstChild("MatchStatusUI"):FindFirstChild("Match"):FindFirstChild("Participants")
		p[2]:die()
		w.clock:advance(1)
		assert(counter.Text == "2  ALIVE" and w:latest().connectedCount == 3, "HUD counts connections")
		assert(p[2].loads == 1 and not w.players.CharacterAutoLoads, "Unexpected respawn")
	end,

	J09 = function(newWorld)
		local w, p = start(newWorld, 3)
		w.clock:advance(4)
		p[1]:die()
		w.clock:advance(2)
		w:leave(p[1])
		w.clock:advance(1)
		p[2]:die()
		w.clock:advance(0)
		local standings = w:latest().standings
		assert(#standings == 3 and standings[1].survivalSeconds == 4 and standings[1].placement == 3, "Rewrote elimination")
	end,

	J10 = function(newWorld)
		local w, p = start(newWorld, 2)
		local event = p[1].Character.humanoid.Died
		p[2]:die()
		w.clock:advance(0)
		local result = w:latest()
		event:Fire()
		w.clock:advance(4)
		assert(event:count() == 0 and w:latest() == result and w.clock:pending() == 1, "Stale callbacks")
		assert(result.state == "Results" and not result.held and result.deadline == 10, "Unsafe restart")
		w.clock:advance(6)
		event:Fire()
		w.clock:advance(0)
		assert(w:latest().roundId == 2 and w:latest().aliveCount == 2, "Old death affected next round")
	end,
}
