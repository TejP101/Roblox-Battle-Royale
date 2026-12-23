local function start(newWorld, count)
	local w = newWorld({ initial = count, solo = count == 1 })
	w:start()
	w.clock:advance(if count == 1 then 3 else 5)
	return w, w.initial
end

local function fresh(w, id, seconds)
	local s = w:latest()
	assert(s.state == "Countdown" and s.roundId == id and s.deadline == w.clock:now() + seconds, "Wrong next countdown")
	assert(not s.held and not s.outcome and not s.winnerUserId and not s.winnerName and not s.standings, "Outcome leaked")
	assert(not s.activeStartedAt and not s.endedAt and s.aliveCount == 0 and s.participantCount == 0, "Timing or roster leaked")
	for _, p in w.players:GetPlayers() do
		assert(not p.Character and not p.RespawnLocation, "Leftover character or spawn")
		for _, key in { "MatchRoundId", "ResultRoundId", "Placement", "SurvivalSeconds", "Eliminated" } do
			assert(p:GetAttribute(key) == nil, "Uncleared " .. key)
		end
	end
end

local function replay(event)
	event.callback(table.unpack(event.args, 1, event.args.n))
end

-- The fixture records creation history. Count only instances still mounted.
local function mounted(w, gui)
	local total = 0
	for _, item in w.objects do
		local parent = item.Parent
		while parent do
			if parent == gui then
				total += 1
				break
			end
			parent = parent.Parent
		end
	end
	return total
end

return {
	N01 = function(newWorld)
		local w, p = start(newWorld, 2)
		local winner = p[1].Character
		p[2]:die()
		w.clock:advance(0)
		local result = w:latest()
		assert(result.deadline == 10 and winner.root.Anchored, "Missing winner or Results clock")
		w.clock:advance(4.99)
		assert(w:latest() == result and winner.Parent, "Early cleanup")
		w.clock:advance(0.01)
		assert(not winner.Parent and w.snapshots[result.revision + 1].state == "Waiting", "Skipped cleanup")
		fresh(w, 2, 5)
		assert(w.clock:pending() == 1 and w:latest().revision == result.revision + 2, "Duplicate rollover")
		w.clock:advance(5)
		assert(w:latest().aliveCount == 2 and p[1].Character ~= winner and p[2].loads == 2, "Missing second round")
	end,

	N02 = function(newWorld)
		local w, p = start(newWorld, 1)
		local gui = w:startClient(p[1])
		local screen = gui:FindFirstChild("MatchStatusUI")
		local notice = screen:FindFirstChild("Development"):FindFirstChild("Notice"):FindFirstChild("Message")
		p[1]:die()
		w.clock:advance(0)
		local previous = w:latest()
		for seconds = 5, 1, -1 do
			assert(not screen:FindFirstChild("Match").Visible and notice.Text == "NEXT ROUND IN " .. seconds, "Results clock")
			w.clock:advance(1)
		end
		fresh(w, 2, 3)
		w.clock:advance(3)
		local camera = w.workspace.CurrentCamera
		assert(camera.CameraType == "Custom" and camera.CameraSubject == p[1].Character.humanoid, "Camera did not follow respawn")
		assert(screen:FindFirstChild("Match").Visible and not screen:FindFirstChild("Results").Visible, "HUD not restored")
		w.clock:advance(599)
		assert(w:latest().state == "Active" and w:latest().aliveCount == 1, "Instant training victory")
		w.clock:advance(1)
		assert(w:latest().outcome == "TrainingComplete", "Wrong solo timeout")
		w.clock:advance(5)
		fresh(w, 3, 3)
		w.clock:advance(3)
		assert(p[1].loads == 3 and w:latest().deadline == w.clock:now() + 600, "Training did not resume")
		w:sendSnapshot(previous)
		assert(screen:FindFirstChild("Match").Visible and camera.CameraType == "Custom", "Old Results replayed on client")
	end,

	N03 = function(newWorld)
		local w, p = start(newWorld, 2)
		local gui = w:startClient(p[2])
		local notice = gui:FindFirstChild("MatchStatusUI"):FindFirstChild("Development"):FindFirstChild("Notice")
		local message = notice:FindFirstChild("Message")
		p[2]:die()
		w.clock:advance(1)
		w:leave(p[1])
		assert(not p[1].Character and notice.Visible and message.Text == "WAITING FOR PLAYERS", "False promise after departure")
		w.clock:advance(1.25)
		local back = w:join(p[1].UserId)
		assert(message.Text == "NEXT ROUND IN 3" and w:latest().deadline == 10, "Rejoin reset Results deadline")
		assert(not back:GetAttribute("ResultRoundId") and back.loads == 0, "Reconnect inherited placement")
		w.clock:advance(2.75)
		fresh(w, 2, 5)
		w.clock:advance(5)
		assert(back.loads == 1 and back:GetAttribute("MatchRoundId") == 2, "Rejoin missed round")
	end,

	N04 = function(newWorld)
		local w, p = start(newWorld, 2)
		p[2]:die()
		w.clock:advance(4.9)
		w:detach(p[2])
		w.clock:advance(0.1)
		local s = w:latest()
		assert(s.state == "Waiting" and s.connectedCount == 1 and w.clock:pending() == 0, "Detached player qualified")
		w.players.PlayerRemoving:Fire(p[2])
		assert(w:latest() == s, "Delayed departure duplicated reset")
		w:join()
		fresh(w, 2, 5)
	end,

	N05 = function(newWorld)
		local w, p = start(newWorld, 4)
		local late = w:join()
		w.clock:advance(60)
		local observer = w:join()
		assert(late.loads == 0 and observer.loads == 0, "Joined completed match")
		w.clock:advance(10)
		assert(w:latest().participantCount == 4 and late.loads == 1 and observer.loads == 1, "Waiting players starved")
		assert(not p[3].Character and not p[4].Character, "Exceeded pad cap")
	end,

	N06 = function(newWorld)
		local w, p = start(newWorld, 2)
		local activeTimer = w.clock.queue[1]
		p[1]:die()
		local heartbeat = w.clock.queue[1]
		w.clock:advance(0)
		local reset = w.clock.queue[1]
		w.clock:advance(10)
		local before = w:latest()
		replay(activeTimer)
		replay(heartbeat)
		replay(reset)
		assert(w:latest() == before and w.clock:pending() == 1 and before.aliveCount == 2, "Stale callback changed Active")
		p[2]:die()
		w.clock:advance(0)
		local second = w:latest()
		replay(reset)
		assert(second.state == "Results" and second.winnerUserId == p[1].UserId and w:latest() == second, "Old reset ended new Results")
	end,

	N07 = function(newWorld)
		local w, p = start(newWorld, 2)
		p[1]:die()
		w.clock:advance(0)
		w.workspace.GetServerTimeNow = function() return w.clock:now() - 0.5 end
		w.clock:advance(5)
		assert(w:latest().state == "Results" and w.clock:pending() == 1, "Early Results wakeup")
		w.clock:advance(0.5)
		assert(w:latest().state == "Countdown" and w:latest().deadline == 15 and w.clock:pending() == 1, "Wrong server deadline")
		local timer = w.clock.queue[1]
		w:leave(p[2])
		assert(w.clock:pending() == 0, "Canceled countdown still queued")
		w:join()
		replay(timer)
		assert(w:latest().roundId == 3 and w.clock:pending() == 1, "Duplicate countdown")
	end,

	N08 = function(newWorld)
		local w, p = start(newWorld, 1)
		p[1]:die()
		p[1].fail = true
		w.clock:advance(300)
		assert(w:latest().holdReason == "SpawnFailed" and p[1].loads == 2 and w.clock:pending() == 0, "Infinite retry")
		w:join()
		w.clock:advance(300)
		assert(p[1].loads == 3 and w.clock:pending() == 0 and w:latest().held, "Roster change retried more than once")
	end,

	N09 = function(newWorld)
		local w = newWorld({ initial = 2 })
		local slow = w.initial[1]
		slow.createDelay = 25
		w:start()
		w.clock:advance(20)
		assert(w:latest().holdReason == "SpawnTimeout", "Missed timeout")
		w:join()
		slow.createDelay = 0
		w.clock:advance(9)
		assert(slow.loads == 1 and not slow.Character and w:latest().held, "Overlapping pending loads")
		w.clock:advance(1)
		fresh(w, 2, 5)
		w.clock:advance(5)
		assert(slow.loads == 2 and w:latest().aliveCount == 3 and slow.Character.Parent, "Stale load removed replacement")
	end,

	N10 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.workspace.StreamingEnabled = true
		w:start()
		local p = w.initial
		local gui, client = w:startClient(p[1])
		local arena = w.workspace:FindFirstChild("TestArena")
		local screen = gui:FindFirstChild("MatchStatusUI")
		local initialSize = mounted(w, gui)
		local sizes = {}
		for round = 1, 100 do
			w.clock:advance(5)
			local a, b = p[1].Character, p[2].Character
			assert(w:latest().state == "Active" and w:latest().roundId == round, "Round ID drift")
			assert(a and b and a ~= b and p[1].loads == round and p[2].loads == round, "Duplicate or missing character")
			assert(a.humanoid.Died:count() == 1 and b.humanoid.Died:count() == 1, "Duplicate death listener")
			assert(w.workspace.CurrentCamera.CameraSubject == a.humanoid, "Camera retained old subject")
			p[1 + round % 2]:die()
			w.clock:advance(2)
			assert(w:latest().state == "Results" and w.clock:pending() == 2, "Expected Results expiry and HUD tick")
			local size = mounted(w, gui)
			local kind = round % 2
			sizes[kind] = sizes[kind] or size
			assert(size == sizes[kind], "Result UI grew")
			w.clock:advance(3)
			fresh(w, round + 1, 5)
			assert(not a.Parent and not b.Parent and a.humanoid.Died:count() == 0 and b.humanoid.Died:count() == 0, "Old avatar or listener")
			assert(w.clock:pending() == 2 and w.status.Changed:count() == 1, "Timer or snapshot listener leak")
			assert(w.players.PlayerAdded:count() == 1 and w.players.PlayerRemoving:count() == 1, "Server listener leak")
			assert(p[1].CharacterAdded:count() == 1 and p[2].CharacterAdded:count() == 0, "Spawn listener leak")
			assert(w.workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):count() == 0, "Camera listener leak")
			assert(w.workspace.CurrentCamera:GetPropertyChangedSignal("CameraType"):count() == 0, "Camera ownership leak")
			assert(not p[1].ReplicationFocus and not p[2].ReplicationFocus, "Arena focus leaked across rounds")
			assert(arena and arena.Parent == w.workspace and #w.workspace:GetChildren() == 1, "Arena replaced or duplicated")
			assert(screen.Parent == gui and #gui:GetChildren() == 1 and mounted(w, gui) == initialSize, "HUD elements leaked")
		end
		assert(w:activeStarts() == 100, "Unexpected duplicate round")
		client.Destroying:Fire()
		assert(w.clock:pending() == 1 and w.status.Changed:count() == 0, "Client cleanup leaked")
	end,

	N11 = function(newWorld)
		local w = newWorld({ initial = 2 })
		local slow = w.initial[1]
		slow.createDelay = 2
		w:start()
		w.clock:advance(5)
		local late = w:join()
		w:leave(w.initial[2])
		assert(w:latest().state == "Waiting" and late.loads == 0, "Replacement admitted during preparation")
		w.clock:advance(2)
		fresh(w, 2, 5)
		slow.createDelay = 0
		w.clock:advance(5)
		assert(w:latest().aliveCount == 2 and late.loads == 1 and slow.loads == 2, "Waiting pair stranded after cancellation")
	end,
}
