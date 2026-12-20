return {
	A01 = function(newWorld)
		local w = newWorld()
		w:start()
		local s = w:latest()
		assert(s.state == "Waiting" and s.connectedCount == 0, "Empty server must publish Waiting")
		assert(s.roundId == 0 and s.deadline == nil, "No initial countdown is allowed")
		assert(w.clock:pending() == 0, "Empty server scheduled a timer")
	end,

	A02 = function(newWorld)
		local w = newWorld()
		w:start()
		w:join()
		local s = w:latest()
		assert(s.connectedCount == 1 and s.minimumPlayers == 2, "Expected one of two players")
		assert(s.state == "Waiting" and s.deadline == nil, "One player must wait")
		assert(w.clock:pending() == 0, "A lone player scheduled a countdown")
		w.clock:advance(10)
		assert(w:latest().revision == s.revision, "Waiting changed without a player event")
	end,

	A03 = function(newWorld)
		local w = newWorld()
		w:start()
		w:join()
		w.clock:advance(2)
		w:join()
		local s = w:latest()
		assert(s.state == "Countdown" and s.connectedCount == 2, "Second arrival must start Countdown")
		assert(s.roundId == 1 and s.deadline == 7, "First deadline must be five seconds after second arrival")
		assert(w.clock:pending() == 1, "Expected exactly one scheduled countdown")
	end,

	A04 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		local s = w:latest()
		assert(s.connectedCount == 2 and s.state == "Countdown", "Startup missed existing players")
		assert(s.roundId == 1 and w.clock:pending() == 1, "Expected one attempt for existing players")
		w:leave(w.initial[1])
		assert(w:latest().connectedCount == 1 and w:latest().state == "Waiting", "Existing player was not tracked")
	end,

	A05 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		local before = w:latest()
		w.clock:advance(1)
		w:service().start()
		assert(w.players.PlayerAdded:count() == 1 and w.players.PlayerRemoving:count() == 1, "Repeated listeners")
		assert(w.players.PlayerAdded:count() == 1, "Repeated startup duplicated join listeners")
		assert(w.players.PlayerRemoving:count() == 1, "Repeated startup duplicated departure listeners")
		assert(w:latest().revision == before.revision, "Repeated startup republished status")
		assert(w.clock:pending() == 1 and w:latest().deadline == 5, "Repeated startup changed the timer")
		local third = w:join()
		w:leave(third)
		assert(w:latest().revision == before.revision + 2, "Expected exactly one publication per join and leave")
	end,

	A06 = function(newWorld)
		local w = newWorld({ studio = false })
		local autoLoads = w.players.CharacterAutoLoads
		w:start()
		w:join()
		w:join()
		w.clock:advance(10)
		assert(#w.loads == 0, "Development modules loaded outside Studio")
		assert(w.players.CharacterAutoLoads == autoLoads, "Prototype changed live character loading")
		assert(w.players.PlayerAdded:count() == 0 and w.players.PlayerRemoving:count() == 0, "Live listeners installed")
		assert(w.status == nil and #w.snapshots == 0, "Prototype published status outside Studio")
		assert(w.clock:pending() == 0 and #w.logs == 0, "Prototype ran outside Studio")
	end,
}
