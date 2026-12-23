local function startPair(newWorld)
	local w = newWorld()
	w:start()
	w:join()
	local second = w:join()
	assert(w:latest().roundId == 1 and w:latest().deadline == 5, "Missing first countdown")
	return w, second
end

return {
	C01 = function(newWorld)
		local w, second = startPair(newWorld)
		w.clock:advance(4)
		w:leave(second)
		local canceled = w:latest()
		assert(canceled.state == "Waiting" and canceled.deadline == nil, "Countdown did not cancel")
		w.clock:advance(2)
		assert(w:latest().revision == canceled.revision, "Canceled timer published a new snapshot")
		assert(w.clock:pending() == 0 and w:activeStarts() == 0, "Canceled timer did not drain silently")
	end,

	C02 = function(newWorld)
		local w, second = startPair(newWorld)
		w.clock:advance(2)
		w:leave(second)
		assert(w:latest().state == "Waiting", "Expected cancellation before reconnect")
		w:join()
		local s = w:latest()
		assert(s.connectedCount == 2 and s.state == "Countdown", "Reconnect failed to restore the pair")
		assert(s.roundId == 2 and s.deadline == 7, "Reconnect must receive five fresh seconds")
		w.clock:advance(5)
		assert(w:activeStarts() == 1 and w:latest().deadline == 67, "Expected only the replacement attempt to finish")
	end,

	C03 = function(newWorld)
		local w, second = startPair(newWorld)
		w.clock:advance(2)
		w:leave(second)
		w.clock:advance(1)
		w:join()
		local replacement = w:latest()
		assert(replacement.roundId == 2 and replacement.deadline == 8, "Missing replacement attempt")
		w.clock:advance(2) -- Original attempt expires at t=5, replacement expires at t=8.
		assert(w:activeStarts() == 0 and w.clock:pending() == 1, "Stale timer interfered with replacement")
		assert(w:latest().revision == replacement.revision, "Stale timer republished MatchStatus")
		w.clock:advance(3)
		assert(w:activeStarts() == 1 and w:latest().roundId == 2, "Replacement failed to finish exactly once")
	end,

	C04 = function(newWorld)
		local w = newWorld()
		w:start()
		local first = w:join()
		local revision = w:latest().revision
		w.players.PlayerAdded:Fire(first)
		assert(w:latest().connectedCount == 1 and w:latest().revision == revision, "Duplicate join registered twice")
		assert(w.clock:pending() == 0 and w:latest().state == "Waiting", "Duplicate join started a timer")
		w:join()
		assert(w:latest().connectedCount == 2 and w.clock:pending() == 1, "Real second arrival was lost")
	end,

	C05 = function(newWorld)
		local w, second = startPair(newWorld)
		w:leave(second)
		local revision = w:latest().revision
		w.players.PlayerRemoving:Fire(second)
		assert(w:latest().connectedCount == 1 and w:latest().revision == revision, "Duplicate removal changed membership")
		w:join()
		assert(w:latest().roundId == 2 and w:latest().connectedCount == 2, "Duplicate removal corrupted next attempt")
	end,

	C06 = function(newWorld)
		-- Equal deadlines run in scheduling order. Exercise both legal outcomes.
		local first = newWorld()
		first:start()
		local departing = first:join()
		first.clock:delay(5, function()
			first:leave(departing)
		end)
		first:join()
		assert(first:latest().deadline == 5, "Expected coincident removal and deadline")
		first.clock:advance(5)
		assert(first:latest().state == "Waiting" and first:activeStarts() == 0, "Removal first must cancel")

		local last, second = startPair(newWorld)
		last.clock:delay(5, function()
			last:leave(second)
		end)
		last.clock:advance(5)
		local s = last:latest()
		assert(s.state == "Results" and s.outcome == "Victory" and s.deadline == 10, "Expiry first must resolve the survivor")
		assert(s.connectedCount == 1 and last:activeStarts() == 1, "Expiry first lost completion or departure")

		-- The player is gone, but the removal event has not reached the service.
		local queued, missing = startPair(newWorld)
		queued:detach(missing)
		queued.clock:advance(5)
		local canceled = queued:latest()
		assert(canceled.state == "Waiting" and canceled.connectedCount == 1, "Deadline missed a detached player")
		assert(queued:activeStarts() == 0, "Detached player incorrectly qualified for completion")
		queued.players.PlayerRemoving:Fire(missing)
		assert(queued:latest().revision == canceled.revision, "Late removal double-counted a departure")
	end,

	C07 = function(newWorld)
		local w = newWorld()
		w:start()
		w:join()
		for i = 1, 100 do
			local second = w:join()
			assert(w:latest().roundId == i and w:latest().state == "Countdown", "Missed attempt " .. i)
			w:leave(second)
			assert(w:latest().state == "Waiting" and w:latest().connectedCount == 1, "Failed cancellation " .. i)
		end
		local revision = w:latest().revision
		w.clock:advance(10)
		assert(w.clock:pending() == 0 and w:activeStarts() == 0, "Canceled timers leaked or signaled readiness")
		assert(w:latest().revision == revision, "Draining canceled timers published stale state")
		assert(w.players.PlayerAdded:count() == 1 and w.players.PlayerRemoving:count() == 1, "Listeners accumulated")
	end,
}
