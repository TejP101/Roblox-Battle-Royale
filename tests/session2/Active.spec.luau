local function active(newWorld, solo)
	local w = newWorld({ initial = if solo then 1 else 2, solo = solo })
	w:start()
	w.clock:advance(if solo then 3 else 5)
	assert(w:latest().state == "Active" and not w:latest().preparing, "Missing release")
	return w
end

return {
	F01 = function(newWorld)
		local w = active(newWorld)
		local initial = w:latest()
		w:service().start()
		w.players.PlayerAdded:Fire(w.initial[1])
		assert(w:latest() == initial and w.clock:pending() == 1, "Duplicate timer or publication")
		assert(w.initial[1].loads == 1 and w.initial[2].loads == 1, "Duplicate spawn")
	end,

	F02 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.initial[1].returnDelay = 7
		w:start()
		w.clock:advance(11)
		assert(w:latest().preparing and not w:latest().deadline, "Loading consumed play time")
		w.clock:advance(1)
		assert(w:latest().state == "Active" and w:latest().deadline == 72, "Timer started before release")
	end,

	F03 = function(newWorld)
		local w = newWorld()
		w:start()
		w:join()
		w.clock:advance(30)
		w:join()
		w.clock:advance(5)
		local s = w:latest()
		assert(s.deadline == 95 and s.roundId == 1, "Waiting or countdown consumed play time")
		w.clock:advance(30)
		assert(w:latest() == s and w:describe(w.players:GetPlayers()[1]).timer == "00:30", "Unexpected timer traffic")
	end,

	F04 = function(newWorld)
		local w = active(newWorld)
		-- Simulate a scheduler wakeup ahead of the shared server clock.
		w.workspace.GetServerTimeNow = function() return w.clock:now() - 0.25 end
		w.clock:advance(60)
		assert(w:latest().state == "Active" and w.clock:pending() == 1, "Ended before published deadline")
		w.clock:advance(0.25)
		assert(w:latest().state == "Results" and w:latest().deadline == 70, "Missed corrected deadline")
	end,

	F05 = function(newWorld)
		for _, solo in { false, true } do
			local w = active(newWorld, solo)
			local before = w:latest()
			w.clock:advance(if solo then 600 else 60)
			local s = w:latest()
			assert(s.revision == before.revision + 1 and s.state == "Results" and not s.held, "Expected one result")
			assert(not s.holdReason and s.deadline == before.deadline + 5 and not s.preparing, "Invalid expiry")
			assert(s.connectedCount == #w.initial and s.participantCount == 0 and w.clock:pending() == 1, "Roster leaked")
			for _, p in w.initial do
				assert(not p.Character and not p.lastCharacter.Parent and not p.RespawnLocation, "Avatar leaked")
				assert(not p:GetAttribute("MatchRoundId") and p.CharacterAdded:count() == 0, "Round resources leaked")
			end
		end
	end,

	F06 = function(newWorld)
		local w = active(newWorld)
		w.clock:advance(60)
		local late = w:join()
		local s = w:latest()
		w.clock:advance(4)
		assert(w:latest() == s and s.roundId == 1 and late.loads == 0, "Premature restart")
		w.clock:advance(6)
		assert(w:latest().roundId == 2 and late.loads == 1 and w.clock:pending() == 1, "Late player missed restart")
	end,

	F07 = function(newWorld)
		local w = active(newWorld)
		w:leave(w.initial[1])
		w.clock:advance(0)
		local s = w:latest()
		assert(s.state == "Results" and s.outcome == "Victory", "Missing last-survivor victory")
		assert(s.winnerUserId == w.initial[2].UserId and s.deadline == 10, "Invalid winner or timer")
		w.clock:advance(60)
		assert(w:latest().state == "Waiting" and w:latest().roundId == 1 and w.clock:pending() == 0, "Old expiry survived reset")
	end,

	F08 = function(newWorld)
		local w = newWorld({ initial = 2 })
		-- Queue a join at expiry before the server schedules its wakeup.
		w.clock:delay(65, function() w:join() end)
		w:start()
		w.clock:advance(5)
		local revision = w:latest().revision
		w.clock:advance(60)
		local s = w:latest()
		assert(s.revision == revision + 1 and s.state == "Results" and s.connectedCount == 3, "Published expired Active state")
		w:service().start()
		assert(w:latest() == s and w.clock:pending() == 1, "Results duplicated timer")
	end,

	-- Read the existing HUD formatter against the actual replicated payloads.
	I01 = function(newWorld)
		local w = newWorld({ initial = 1 })
		w:start()
		local view = w:describe(w.initial[1])
		assert(view.mode == "Waiting" and view.connectedCount == 1 and view.minimumPlayers == 2, "Waiting counts")
	end,

	I02 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w:start()
		for n = 5, 1, -1 do
			assert(w:describe(w.initial[1]).timer == tostring(n), "Wrong countdown")
			w.clock:advance(1)
		end
	end,

	I03 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.initial[1].createDelay = 1
		w:start()
		w.clock:advance(5)
		local view = w:describe(w.initial[2])
		assert(view.mode == "Preparing" and view.timer == "", "Stale countdown during loading")
	end,

	I04 = function(newWorld)
		local w = active(newWorld)
		w.clock:advance(37.4)
		local a, b = w:describe(w.initial[1]), w:describe(w.initial[2])
		assert(a.timer == "00:23" and b.timer == a.timer and b.roundId == a.roundId, "Client clocks disagree")
	end,

	I05 = function(newWorld)
		local w = active(newWorld)
		w.clock:advance(10)
		local view = w:describe(w:join())
		assert(view.mode == "LateJoin" and view.timer == "00:50" and view.participantCount == 2, "Late view")
	end,

	I06 = function(newWorld)
		local w = active(newWorld)
		local old = w:latest()
		w.clock:advance(61)
		local p = w.initial[1]
		assert(w:describe(p, old).timer == "00:00", "Negative timer")
		local view = w:describe(p)
		assert(view.mode == "Results" and view.timer == "4" and view.title == "Next round in 4", "Stale end display")
	end,

	I07 = function(newWorld)
		for _, solo in { false, true } do
			local w = newWorld({ initial = if solo then 1 else 2, solo = solo })
			w:start()
			for n = if solo then 3 else 5, 1, -1 do
				local view = w:describe(w.initial[1])
				assert(view.clock == ("00:%02d"):format(n), "Top countdown")
				assert(view.countdown == (if n <= 3 then tostring(n) else ""), "Center countdown")
				w.clock:advance(1)
			end
			local view = w:describe(w.initial[1])
			assert(view.countdown == "" and view.clock == (if solo then "10:00" else "01:00"), "Release clock")
		end
	end,

	I08 = function(newWorld)
		local w = newWorld({ initial = 3 })
		w:start()
		local p = w.initial[1]
		local before = w:describe(p)
		w.clock:advance(5)
		local start = w:describe(p)
		assert(w.ui.announcement(before, start) == "ROUND START", "Missing start announcement")
		w:leave(w.initial[2])
		w.clock:advance(1)
		local current = w:describe(p)
		assert(not w.ui.announcement(start, current), "Replayed start after roster or clock update")
		assert(start.counter == "3  ALIVE" and current.counter == "2  ALIVE", "Participant label")
	end,

	I09 = function(newWorld)
		local w = active(newWorld)
		local p = w.initial[1]
		local before = w:describe(p)
		w.clock:advance(60)
		local ended = w:describe(p)
		assert(ended.clock == "00:00" and ended.counter == "2  ALIVE", "Stale header")
		assert(w.ui.announcement(before, ended) == "MATCH ENDED", "Missing end announcement")
		assert(not w.ui.announcement(ended, ended) and not w.ui.announcement(nil, ended), "Replayed end")
	end,

	I10 = function(newWorld)
		local w = active(newWorld)
		local late = w:describe(w:join())
		assert(late.mode == "LateJoin" and not w.ui.announcement(nil, late), "Late join showed start")
		local hidden = table.clone(w:latest())
		hidden.hudEnabled = false
		assert(not w:describe(w.initial[1], hidden), "Disabled HUD visible")
		local failed = newWorld({ initial = 2 })
		failed.initial[1].fail = true
		failed:start()
		local before = failed:describe(failed.initial[1])
		failed.clock:advance(5)
		assert(not failed.ui.announcement(before, failed:describe(failed.initial[1])), "Failed load announced a match")
	end,

	I11 = function(newWorld)
		local w = active(newWorld)
		for _, size in { {1280, 720, 420}, {1920, 1080, 480}, {3840, 2160, 760} } do
			local width, height, side = size[1], size[2], size[3]
			local x, y, scale, strip, compact = w.ui.layout(width, height, side, 164, width, 58, 210)
			assert(not compact and x == width / 2 and y >= 0, "Desktop or TV alignment")
			assert(x - 144 * scale > side and x + 144 * scale < width - side, "Corner overlap")
			assert(384 * strip < width - 2 * side, "Banner overlaps side panels")
		end
	end,

	I12 = function(newWorld)
		local w = active(newWorld)
		for _, size in { {360, 720}, {733, 313}, {820, 1080} } do
			local width, height = size[1], size[2]
			local x, y, scale, strip, compact = w.ui.layout(width, height, 320, 164, width, 58, 210)
			assert(compact and x - 144 * scale >= 164 and x + 144 * scale <= width, "Top-bar buttons covered")
			assert(y >= -58 and y + 76 * scale <= 0, "Compact timer escaped top bar")
			assert(384 * strip < width and scale > 0, "Mobile overflow")
		end
		local x, y, scale = w.ui.layout(320, 600, 310, 186, 312, 36, 175)
		assert(x == 160 and y > 175 and y + scale * 76 < 300, "Crowded top bar must clear chat")
	end,

	F09 = function(newWorld)
		-- Simulate the countdown callback running after a queued arrival.
		for _, arrival in { 5, 5.05 } do
			local w = newWorld({ initial = 2 })
			w:start()
			local callback = w.clock.queue[1]
			callback.due = arrival + 1 -- Still cancelable while delivery is delayed.
			w.clock:advance(arrival)
			local late = w:join()
			callback.callback(table.unpack(callback.args, 1, callback.args.n))
			local s = w:latest()
			assert(late.loads == 0 and not late:GetAttribute("MatchRoundId"), "Arrival at or after cutoff spawned")
			assert(s.state == "Active" and s.connectedCount == 3 and s.participantCount == 2, "Wrong cutoff roster")
			assert(w:activeStarts() == 1 and w.clock:pending() == 1, "Delayed callback duplicated release")
		end
	end,

	F10 = function(newWorld)
		for _, solo in { false, true } do
			local w = newWorld({ initial = if solo then 1 else 2, solo = solo })
			w:start()
			local due = w:latest().deadline
			w.workspace.GetServerTimeNow = function() return w.clock:now() - 0.25 end
			w.clock:advance(due)
			assert(w.initial[1].loads == 0 and w:latest().state == "Countdown", "Countdown released early")
			assert(w:latest().deadline == due and w.clock:pending() == 1, "Countdown extended or duplicated")
			w.clock:advance(0.25)
			assert(w:activeStarts() == 1 and w.initial[1].loads == 1, "Missed corrected release")
		end
	end,

	F11 = function(newWorld)
		for _, delay in { 15.1, 16 } do
			local w = newWorld({ initial = 2 })
			w.initial[2].returnDelay = delay
			w:start()
			w.clock:advance(5)
			w.workspace.GetServerTimeNow = function() return w.clock:now() - 0.25 end
			w.clock:advance(15)
			assert(w:latest().preparing and not w:latest().held, "Preparation timed out before server deadline")
			w.clock:advance(0.25)
			if delay == 15.1 then
				assert(w:latest().state == "Active" and w.clock:pending() == 1, "Timely load rejected")
			else
				assert(w:latest().holdReason == "SpawnTimeout", "Late load escaped shared cutoff")
			end
		end
	end,

	I13 = function(newWorld)
		local w = newWorld({ initial = 1, solo = true })
		w:start()
		local gui, client = w:startClient(w.initial[1])
		local screen = gui:FindFirstChild("MatchStatusUI")
		assert(screen and #gui:GetChildren() == 1 and not screen.ResetOnSpawn, "Client did not mount one persistent HUD")
		local bar = screen:FindFirstChild("Match")
		local countdown = screen:FindFirstChild("Countdown")
		assert(countdown.Visible and countdown:FindFirstChild("Seconds").Text == "3", "Initial countdown label")
		assert(screen:FindFirstChild("Development"):FindFirstChild("TestMode").Text == "SOLO TEST", "Missing solo badge")
		w.clock:advance(3)
		assert(not countdown.Visible and bar:FindFirstChild("Clock").Text == "10:00", "Solo release labels")
		local banner = screen:FindFirstChild("Announcement")
		assert(banner.Visible and banner:FindFirstChild("Headline").Text:gsub(" ", "") == "ROUNDSTART", "Missing banner")
		w.clock:advance(1)
		assert(bar:FindFirstChild("Clock").Text == "09:59", "Timer label failed to tick")
		client.Destroying:Fire()
		assert(not screen.Parent and w.status.Changed:count() == 0 and w.clock:pending() == 1, "HUD cleanup leaked")
	end,

	I14 = function(newWorld)
		local w = newWorld({ initial = 3 })
		w:start()
		local gui = w:startClient(w.initial[1])
		local screen = assert(gui:FindFirstChild("MatchStatusUI"), "Missing multiplayer screen")
		local counter = screen:FindFirstChild("Match"):FindFirstChild("Participants")
		assert(counter.Text == "0  ALIVE", "Counter must start empty")
		w.clock:advance(5)
		assert(counter.Text == "3  ALIVE", "Wrong rendered count after release")
		w:join()
		assert(counter.Text == "3  ALIVE", "Rendered count included a late join")
		w:leave(w.initial[2])
		assert(counter.Text == "2  ALIVE", "Rendered count missed departure")
		w.clock:advance(60)
		assert(counter.Text == "2  ALIVE" and #gui:GetChildren() == 1, "Stale or duplicate HUD at expiry")
		assert(not screen:FindFirstChild("Announcement").Visible, "Overlapping end announcement")
		assert(screen:FindFirstChild("Results"):FindFirstChild("Title").Text == "DRAW", "Missing timeout result")
	end,

	I15 = function(newWorld)
		local w = newWorld({ initial = 1, solo = true })
		w:start()
		local viewport = { X = 733, Y = 313, chat = { X = 320, Y = 210 } }
		local gui, _, window = w:startClient(w.initial[1], viewport)
		local screen = assert(gui:FindFirstChild("MatchStatusUI"), "Missing compact screen")
		local function checkBounds(panel)
			local scale = panel:FindFirstChildOfClass("UIScale").Scale
			local halfHeight = panel.Size.Y.Offset * scale / 2
			local y = panel.Position.Y.Scale * viewport.Y + panel.Position.Y.Offset
			assert(panel.Visible and scale > 0, "Overlay hidden")
			assert(y - halfHeight > viewport.chat.Y, panel.Name .. " overlaps chat")
			assert(y + halfHeight <= viewport.Y - 42, panel.Name .. " covers footer")
		end
		checkBounds(screen:FindFirstChild("Countdown"))
		w.clock:advance(3)
		local banner = screen:FindFirstChild("Announcement")
		checkBounds(banner)
		window.Enabled = false
		window:GetPropertyChangedSignal("Enabled"):Fire()
		assert(banner.Position.Y.Offset < viewport.chat.Y, "Did not reclaim space after chat closed")
	end,

	I16 = function(newWorld)
		local w = newWorld({ initial = 1, studio = false, solo = true })
		w:start()
		local gui = w:startClient(w.initial[1])
		assert(#gui:GetChildren() == 0 and not w.status, "Development HUD mounted outside Studio")
	end,
}
