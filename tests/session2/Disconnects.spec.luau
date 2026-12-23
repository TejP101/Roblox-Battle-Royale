local function preparing(newWorld, count)
	local w = newWorld({ initial = count })
	w.initial[1].createDelay = 2
	w:start()
	w.clock:advance(5)
	assert(w:latest().preparing, "Expected pending avatar")
	return w, w.initial
end

local function activePair(newWorld)
	local w = newWorld({ initial = 2 })
	w:start()
	w.clock:advance(5)
	assert(w:latest().state == "Active", "Missing active pair")
	return w, w.initial
end

return {
	G01 = function(newWorld)
		local w, players = preparing(newWorld, 2)
		w:leave(players[1])
		assert(w:latest().holdReason == "NotEnoughPlayers", "Insufficient players did not stop preparation")
		assert(not players[2].Character and w:latest().participantCount == 0, "Partner left frozen")
		local replacement = w:join(players[1].UserId)
		w.clock:advance(16)
		assert(not players[1].Character and replacement.loads == 1, "Late load or duplicate replacement")
		assert(w:latest().state == "Active" and w:latest().roundId == 2 and w:activeStarts() == 1, "Replacement missed fresh attempt")
	end,

	G02 = function(newWorld)
		local w, players = preparing(newWorld, 3)
		w:leave(players[2])
		local before = w:latest()
		w.players.PlayerRemoving:Fire(players[2])
		assert(w:latest().revision == before.revision and before.participantCount == 2, "Double removal")
		assert(not players[2].Character and players[3].Character.root.Anchored, "Wrong character released")
		w.clock:advance(2)
		assert(not w:latest().held and not w:latest().preparing, "Remaining pair did not finish")
		assert(players[1].loads == 1 and players[3].loads == 1, "Pair reloaded")
	end,

	G03 = function(newWorld)
		local w = newWorld({ initial = 3 })
		local departed, slow = w.initial[1], w.initial[2]
		departed.createDelay, slow.returnDelay = 1, 4
		w:start()
		w.clock:advance(5)
		w:detach(departed) -- Load completes before the queued PlayerRemoving event.
		w.clock:advance(1)
		local s = w:latest()
		assert(not departed.Character and not departed:GetAttribute("MatchRoundId"), "Stale player restored")
		assert(s.preparing and s.connectedCount == 2 and s.participantCount == 2, "Published roster stale")
		w.players.PlayerRemoving:Fire(departed)
		assert(w:latest().revision == s.revision, "Queued departure counted twice")
		w.clock:advance(3)
		assert(not w:latest().preparing and not w:latest().held and slow.loads == 1, "Pair blocked")
	end,

	G04 = function(newWorld)
		local w = activePair(newWorld)
		local late = w:join()
		w.clock:advance(6)
		local s = w:latest()
		assert(s.connectedCount == 3 and s.participantCount == 2 and s.deadline == 65, "Late roster change")
		assert(late.loads == 0 and not late:GetAttribute("MatchRoundId"), "Late spawn")
		w:leave(late)
		assert(w:latest().participantCount == 2 and w:latest().connectedCount == 2, "Waiter removal")
	end,

	G05 = function(newWorld)
		local w, pair = activePair(newWorld)
		w:leave(pair[1])
		local back = w:join(pair[1].UserId)
		assert(back.loads == 0 and not back:GetAttribute("MatchRoundId"), "Rejoin inherited slot")
		assert(w:latest().participantCount == 1 and w:latest().connectedCount == 2, "Rejoin counted twice")
	end,

	G06 = function(newWorld)
		local w, pair = activePair(newWorld)
		w:leave(pair[1])
		local s = w:latest()
		w.players.PlayerRemoving:Fire(pair[1])
		assert(w:latest() == s and s.participantCount == 1, "Duplicate removal")
		assert(not pair[1].Character and not pair[1]:GetAttribute("MatchRoundId"), "Departed avatar leaked")
	end,

	G07 = function(newWorld)
		local w = newWorld({ initial = 3 })
		w:start()
		w.clock:advance(5)
		w:leave(w.initial[2])
		w.clock:advance(59.99)
		local s = w:latest()
		assert(s.state == "Active" and s.deadline == 65 and s.aliveCount == 2, "Premature end with two survivors")
		assert(w.initial[1].Character and not w.initial[1].Character.root.Anchored, "Remaining participant disabled")
	end,

	G08 = function(newWorld)
		local w, pair = activePair(newWorld)
		local late = w:join()
		w:leave(pair[1])
		w:leave(pair[2])
		w.clock:advance(0)
		local s = w:latest()
		assert(not s.held and s.state == "Results" and s.outcome == "Draw" and s.connectedCount == 1 and s.participantCount == 0, "Empty roster")
		assert(s.deadline == 10 and w.clock:pending() == 1, "Missing Results timer")
		w.clock:advance(61)
		assert(w:latest().state == "Waiting" and late.loads == 0 and w.clock:pending() == 0, "Empty round restarted")
	end,

	G09 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		local old = w.initial[1]
		w.clock:advance(4.8)
		w:detach(old)
		w.clock:advance(0.1)
		local replacement = w:join(old.UserId)
		local s = w:latest()
		assert(s.connectedCount == 2 and s.roundId == 2, "Delayed removal let replacement inherit a countdown")
		assert(s.deadline == w.clock:now() + 5, "Replacement missed its full countdown")
		w.players.PlayerRemoving:Fire(old)
		w.clock:advance(0.11)
		assert(w:latest() == s and replacement.loads == 0, "Old event disrupted new attempt")
		w.clock:advance(4.9)
		assert(replacement.loads == 1 and old.loads == 0 and w:activeStarts() == 1, "Replacement failed")
	end,

	G10 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.initial[1].createDelay = 30
		w:start()
		w.clock:advance(19.9)
		w:detach(w.initial[1])
		w.clock:advance(0.1)
		local s = w:latest()
		assert(s.held and s.connectedCount == 1 and s.participantCount == 0, "Timeout published detached player")
		w.players.PlayerRemoving:Fire(w.initial[1])
		w.clock:advance(16)
		assert(w:latest() == s and not w.initial[1].Character, "Queued removal changed hold or leaked avatar")
	end,

	G11 = function(newWorld)
		local w = newWorld({ initial = 3 })
		w:start()
		w.clock:advance(4)
		w:detach(w.initial[2])
		local third = w:join()
		assert(w:latest().connectedCount == 3 and w:latest().deadline == 5, "Still-qualified roster reset or stale")
		w.clock:advance(1)
		assert(third.loads == 1 and w:latest().participantCount == 3, "Eligible replacement excluded")
	end,
}
