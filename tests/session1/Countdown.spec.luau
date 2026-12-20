local function startPair(newWorld)
	local w = newWorld()
	w:start()
	w:join()
	local second = w:join()
	assert(w:latest().state == "Countdown" and w.clock:pending() == 1, "Countdown did not start")
	return w, second
end

local function completions(w)
	local count = 0
	for _, line in w.logs do
		if string.find(line, "Ready for spawning", 1, true) then
			count += 1
		end
	end
	return count
end

return {
	B01 = function(newWorld)
		local w = startPair(newWorld)
		assert(w:latest().deadline == w.clock:now() + 5, "Expected a five-second deadline")
		w.clock:advance(5)
		assert(completions(w) == 1, "Countdown did not finish at five simulated seconds")
		assert(w:latest().deadline == nil and w.clock:pending() == 0, "Completed countdown left a timer")
	end,

	B02 = function(newWorld)
		local w = startPair(newWorld)
		local revision = w:latest().revision
		w.clock:advance(4.999)
		assert(w:latest().revision == revision and completions(w) == 0, "Countdown fired before deadline")
		assert(w.clock:pending() == 1, "Timer disappeared before deadline")
		w.clock:advance(0.002)
		assert(completions(w) == 1, "Timer failed to run across the deadline")
	end,

	B03 = function(newWorld)
		local w = startPair(newWorld)
		local revision = w:latest().revision
		w.clock:advance(5)
		w.clock:advance(30)
		assert(completions(w) == 1 and w.clock:pending() == 0, "Expected one completion and no restart")
		assert(w:latest().revision == revision + 1, "Expected only the completion publication")
	end,

	B04 = function(newWorld)
		local w = startPair(newWorld)
		local before = w:latest()
		w.clock:advance(2)
		w:join()
		local s = w:latest()
		assert(s.connectedCount == 3 and s.roundId == before.roundId, "Third player changed the attempt")
		assert(s.deadline == before.deadline and w.clock:pending() == 1, "Third player reset or duplicated timer")
		w.clock:advance(3)
		assert(completions(w) == 1, "Third join delayed completion")
	end,

	B05 = function(newWorld)
		local w, second = startPair(newWorld)
		w:join()
		w.clock:advance(3)
		w:leave(second)
		local s = w:latest()
		assert(s.connectedCount == 2 and s.state == "Countdown", "Two players still qualify")
		assert(s.deadline == 5 and s.roundId == 1, "Departure changed the original countdown")
		w.clock:advance(2)
		assert(completions(w) == 1, "Remaining pair did not finish on schedule")
	end,

	B06 = function(newWorld)
		local w, second = startPair(newWorld)
		w.clock:advance(2)
		w:leave(second)
		local s = w:latest()
		assert(s.state == "Waiting" and s.connectedCount == 1, "Departure below threshold did not cancel")
		assert(s.deadline == nil and s.roundId == 1, "Cancellation left a deadline or created a new attempt")
		assert(completions(w) == 0, "Cancellation signaled readiness")
	end,
}
