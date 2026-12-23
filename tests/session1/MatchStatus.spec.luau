return {
	D01 = function(newWorld)
		local w = newWorld()
		w:start()
		local status = w.storage.MatchStatus
		assert(status and status == w.status and status.Parent == w.storage, "Missing ReplicatedStorage.MatchStatus")
		assert(status.ClassName == "StringValue" and status.Name == "MatchStatus", "Wrong status type or name")
		-- Inspect the payload attached to the assigned token. Real JSON and replication need Studio.
		local initial = status.Value
		assert(type(initial) == "string" and initial ~= "", "Expected an initial encoded value")
		local s = w:latest()
		assert(s.revision == 1 and s.roundId == 0 and s.state == "Waiting", "Incorrect initial identity or state")
		assert(s.connectedCount == 0 and s.minimumPlayers == 2 and s.remaining == 0, "Incorrect population fields")
		assert(s.deadline == nil, "Waiting must omit deadline")
		w:join()
		w:join()
		assert(w.storage.MatchStatus == status and status.Value ~= initial, "Retained status was not updated")
		local current = w:latest()
		assert(current.state == "Countdown" and current.deadline == 5, "Late reader missed the current attempt")
		assert(current.roundId == 1 and current.connectedCount == 2, "Late reader saw stale membership")
	end,

	D02 = function(newWorld)
		local w = newWorld()
		w:start()
		w:join()
		local second = w:join()
		w:leave(second)
		w:join()
		w.clock:advance(5)
		local attempts = { 0, 0, 1, 1, 2, 2, 2 }
		assert(w.snapshots[6].preparing and w.snapshots[7].state == "Active", "Missing preparation or release")
		assert(#w.snapshots == #attempts, "Expected startup, two joins, cancellation, rejoin, preparation and release")
		for i, s in w.snapshots do
			assert(s.revision == i, "Missing or repeated revision at publication " .. i)
			assert(s.roundId == attempts[i], "Attempt changed at the wrong time for publication " .. i)
		end
	end,

	D03 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		assert(w:latest().deadline == 5, "First attempt missing deadline")
		w.clock:advance(1)
		w:leave(w.initial[1])
		assert(w:latest().state == "Waiting" and w:latest().deadline == nil, "Cancellation retained a deadline")
		w:join()
		assert(w:latest().deadline == 6, "Retry did not publish its own deadline")
		w.clock:advance(5)
		assert(w.snapshots[#w.snapshots - 1].deadline == nil, "Preparation retained countdown deadline")
		assert(w:latest().state == "Active" and w:latest().deadline == 66, "Retry missing active deadline")
	end,

	D04 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		w.clock:advance(65)
		local results = w:latest()
		assert(results.state == "Results" and not results.held and results.deadline == 70 and results.roundId == 1, "Missing Results deadline")
		w:leave(w.initial[1])
		w:leave(w.initial[2])
		w:join()
		w:join()
		w.clock:advance(4.99)
		assert(#w.snapshots == results.revision + 4, "Results must publish only the four roster changes")
		for i, count in { 1, 0, 1, 2 } do
			local s = w.snapshots[results.revision + i]
			assert(s.connectedCount == count and s.roundId == 1, "Results lost roster or attempt at change " .. i)
			assert(s.state == "Results" and not s.held and s.deadline == results.deadline, "Results restarted at change " .. i)
		end
		assert(w:activeStarts() == 1 and w.clock:pending() == 1, "Roster churn repeated completion or scheduled work")
	end,

	D05 = function(newWorld)
		local w = newWorld()
		w:start()
		assert(w.players.CharacterAutoLoads == false, "Studio startup must disable automatic characters")
		local first = w:join()
		local second = w:join()
		assert(not first.Character and not second.Character, "Unexpected pre-countdown spawn")
		w.clock:advance(15)
		assert(w:latest().state == "Active" and w:latest().deadline == 65, "Missing active round")
		assert(not w.players.CharacterAutoLoads and first.loads == 1 and second.loads == 1, "Expected one explicit load each")
		w.clock:advance(50)
		assert(w:latest().state == "Results" and not first.Character and not second.Character, "Characters persisted after expiry")
		for _, s in w.snapshots do
			assert(s.state == "Waiting" or s.state == "Countdown" or s.state == "Active" or s.state == "Results", "Unexpected gameplay state")
			if s.state == "Active" then
				assert(s.remaining == 2 and s.aliveCount == 2 and s.participantCount == 2, "Missing live count")
			elseif s.state == "Results" then
				assert(s.aliveCount == 2 and s.remaining == 2, "Timeout must retain both survivors")
			else
				assert(s.remaining == 0, "No living entrants before play")
			end
			assert(s.winnerName == nil and s.winnerUserId == nil, "Unexpected winner")
			assert(s.outcome == (if s.state == "Results" then "Draw" else nil), "Unexpected outcome")
		end
	end,
}
