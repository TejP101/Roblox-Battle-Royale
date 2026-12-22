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
		local held = w:latest()
		assert(held.state == "Waiting" and held.held and held.deadline == nil and held.roundId == 1, "Hold not reached")
		w:leave(w.initial[1])
		w:leave(w.initial[2])
		w:join()
		w:join()
		w.clock:advance(10)
		assert(#w.snapshots == held.revision + 4, "Hold must publish only the four roster changes")
		for i, count in { 1, 0, 1, 2 } do
			local s = w.snapshots[held.revision + i]
			assert(s.connectedCount == count and s.roundId == 1, "Hold lost roster or attempt at change " .. i)
			assert(s.state == "Waiting" and s.held and s.deadline == nil, "Hold restarted at change " .. i)
		end
		assert(w:activeStarts() == 1 and w.clock:pending() == 0, "Roster churn repeated completion or scheduled work")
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
		assert(w:latest().held and not first.Character and not second.Character, "Characters persisted after expiry")
		for _, s in w.snapshots do
			assert(s.state == "Waiting" or s.state == "Countdown" or s.state == "Active", "Unexpected gameplay state")
			if s.state == "Active" then
				assert(s.remaining == nil and s.participantCount == 2, "Participants are not an elimination count")
			else
				assert(s.remaining == 0, "No living entrants outside play")
			end
			assert(s.outcome == nil and s.winnerName == nil and s.winnerUserId == nil, "Unexpected match result")
		end
	end,
}
