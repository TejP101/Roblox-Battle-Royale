local function lobby(newWorld, count)
	local w = newWorld({ initial = count })
	w:start()
	assert(not w.players.CharacterAutoLoads, "Automatic respawns enabled")
	return w, w.initial
end

local function assertRemoved(player)
	assert(not player.Character and not player.RespawnLocation, "Avatar or assigned pad leaked")
	assert(not player:GetAttribute("MatchRoundId"), "Departed player still admitted")
	assert(player.CharacterAdded:count() == 0, "Load listener leaked")
end

return {
	E01 = function(newWorld)
		local w, players = lobby(newWorld, 2)
		w.clock:advance(4.99)
		assert(players[1].loads == 0 and players[2].loads == 0, "Spawned before countdown")
		w.clock:advance(0.01)
		assert(players[1].Character and players[2].Character, "Missing avatar")
		assert(players[1].spawn ~= players[2].spawn, "Pair shared a pad")
		assert(w:latest().participantCount == 2 and not w.players.CharacterAutoLoads, "Wrong admission")
	end,

	E02 = function(newWorld)
		local w, players = lobby(newWorld, 4)
		w.clock:advance(5)
		local pads = w:arena().build(200)
		for i, player in players do
			assert(player.spawn == pads[i] and player.loads == 1, "Wrong assigned corner")
			assert(player:GetAttribute("MatchRoundId") == w:latest().roundId, "Wrong round")
			assert(not player.RespawnLocation and player.CharacterAdded:count() == 0, "Load resources leaked")
		end
		assert(w:latest().participantCount == 4, "Incomplete roster")
	end,

	E03 = function(newWorld)
		local w, players = lobby(newWorld, 3)
		w:leave(players[1])
		w.clock:advance(5)
		local a, b = players[2].spawn.Position, players[3].spawn.Position
		assert(a.X == -b.X and a.Z == -b.Z and a.X ~= 0 and a.Z ~= 0, "Pair must be diagonal")
		assert(players[1].loads == 0, "Departed player spawned")
	end,

	E04 = function(newWorld)
		local w, players = lobby(newWorld, 5)
		players[1].returnDelay = 2
		w.clock:advance(5)
		assert(w:latest().connectedCount == 5 and w:latest().participantCount == 4, "Wrong cap")
		w:leave(players[2])
		local late = w:join()
		w.clock:advance(2)
		assert(w:latest().participantCount == 3, "Roster backfilled after lock")
		for _, waiting in { players[5], late } do
			assert(waiting.loads == 0 and not waiting:GetAttribute("MatchRoundId"), "Waiter admitted")
		end
	end,

	E05 = function(newWorld)
		local w, players = lobby(newWorld, 1)
		local player, service = players[1], w:spawner()
		local ticket = service.new(player, w:arena().build(200)[1])
		player.createDelay = 1
		local pending = coroutine.create(function()
			assert(service.load(ticket), "First load failed")
		end)
		assert(coroutine.resume(pending))
		assert(not service.load(ticket) and player.loads == 1, "Duplicate pending load")
		w.clock:advance(1)
		assert(player.Character.root.Anchored, "First load lost its guard")
		service.cancel(ticket)
		assertRemoved(player)
		assert(not service.load(ticket) and player.loads == 1, "Canceled ticket reused")
	end,

	E06 = function(newWorld)
		local w, players = lobby(newWorld, 2)
		players[2].returnDelay = 14.9
		w.clock:advance(19.8)
		assert(w:latest().preparing and w:latest().participantCount == 2, "Released too early")
		w.players.PlayerAdded:Fire(players[2])
		w:service().start()
		for _, player in players do
			assert(player.Character.root.Anchored and player.loads == 1, "Movement or duplicate spawn")
		end
		w.clock:advance(0.2)
		assert(not w:latest().preparing and not w:latest().held, "Stale timeout canceled ready players")
		for _, player in players do
			assert(not player.Character.root.Anchored and player.loads == 1, "Release failed")
		end
	end,

	E07 = function(newWorld)
		local w, players = lobby(newWorld, 3)
		players[2].createDelay, players[2].fail = 1, true
		players[3].createDelay = 3
		w.clock:advance(6)
		assert(w:latest().holdReason == "SpawnFailed" and w:latest().participantCount == 0, "Failure not contained")
		w.clock:advance(15)
		for _, player in players do
			assertRemoved(player)
		end
		assert(not players[3].lastCharacter.Parent, "Late avatar survived failure")

		-- A malformed avatar cannot be anchored. Remove it even before load returns.
		local malformed, pair = lobby(newWorld, 2)
		local connection = pair[2].CharacterAdded:Connect(function(character)
			character.root = nil
		end)
		pair[2].returnDelay = 1
		malformed.clock:advance(5)
		connection:Disconnect()
		assert(not pair[2].lastCharacter.Parent, "Uncontrolled avatar during preparation")
		malformed.clock:advance(1)
		assert(malformed:latest().holdReason == "SpawnFailed", "Missing root accepted")
		assertRemoved(pair[1])
		assertRemoved(pair[2])
	end,

	E08 = function(newWorld)
		local w, players = lobby(newWorld, 3)
		players[2].createDelay, players[2].returnDelay = 10, 6
		players[3].createDelay = 15
		w.clock:advance(19.99)
		assert(w:latest().preparing and players[2].Character.root.Anchored, "Premature timeout")
		w.clock:advance(0.01)
		assert(w:latest().holdReason == "SpawnTimeout" and w:latest().participantCount == 0, "Shared deadline missed")
		local revision = w:latest().revision
		w.clock:advance(10)
		assert(w:latest().revision == revision, "Late return changed the held roster")
		for _, player in players do
			assertRemoved(player)
			assert(player.loads == 1 and not player.lastCharacter.Parent, "Timeout leaked an avatar")
		end
	end,

	E09 = function(newWorld)
		local w = newWorld({ solo = true })
		w:start()
		local player = w:join()
		local view = w:describe(player)
		assert(view.badge == "SOLO TEST" and view.minimumPlayers == 1 and view.timer == "3", "Solo countdown")
		assert(not w:settings().winnerDetectionEnabled, "Solo must bypass last-survivor checks")
		w.clock:advance(2.99)
		assert(player.loads == 0, "Solo spawn too early")
		w.clock:advance(0.01)
		local active = w:latest()
		assert(active.state == "Active" and active.deadline == 603 and active.participantCount == 1, "Solo duration")
		assert(player.spawn == w:arena().build(200)[1] and not player.Character.root.Anchored, "Solo release")
		assert(not w.players.CharacterAutoLoads and player.loads == 1, "Unexpected character loading")
		view = w:describe(player)
		assert(view.badge == "SOLO TEST" and view.timer == "10:00", "Solo clock")
		w.clock:advance(599.9)
		assert(w:latest().state == "Active" and player.Character and player.loads == 1, "Solo ended early")
	end,

	E10 = function(newWorld)
		local w = newWorld({ solo = false })
		w:start()
		local player = w:join()
		w.clock:advance(10)
		assert(w:latest().state == "Waiting" and player.loads == 0, "Multiplayer started alone")
		assert(w:describe(player).badge == "" and w:latest().minimumPlayers == 2, "Solo badge or minimum leaked")
		local other = w:join()
		assert(w:describe(player).timer == "5", "Multiplayer countdown")
		w.clock:advance(5)
		assert(w:latest().deadline == 75 and w:describe(player).timer == "01:00", "Multiplayer duration")
		assert(other.loads == 1 and player.loads == 1 and w:describe(other).badge == "", "Multiplayer release")
	end,

	E11 = function(newWorld)
		local w = newWorld({ studio = false, solo = true })
		w:start()
		assert(#w.loads == 0, "Live startup loaded a development module")
		w:service().start() -- Even a direct call must not activate the Studio prototype.
		local player = w:join()
		w.clock:advance(5)
		assert(not w:settings().soloTesting and not w.status and player.loads == 0, "Live solo mode")
		assert(w.players.CharacterAutoLoads and not w.workspace:FindFirstChildOfClass("Model"), "Live place modified")
	end,

	E12 = function(newWorld)
		-- Exercise the actual file setting as well as forcing both modes above.
		local w = newWorld({ useDefaultMode = true })
		w:start()
		local player = w:join()
		local solo = w:settings().soloTesting
		assert(w:latest().soloTesting == solo, "Configured mode missing from snapshot")
		assert(w:describe(player).badge == (if solo then "SOLO TEST" else ""), "Default indicator")
		w.clock:advance(3)
		assert(player.loads == (if solo then 1 else 0), "Default admission")
	end,
}
