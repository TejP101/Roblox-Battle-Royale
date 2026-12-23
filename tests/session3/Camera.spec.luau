local function active(newWorld)
	local w = newWorld({ initial = 3 })
	w:start()
	w.clock:advance(5)
	return w, w.initial[1]
end

-- Project the outside corners into screen coordinates, where +/-1 are the edges.
local function checkFrame(camera)
	local eye, target = camera.CFrame.eye, camera.CFrame.target
	local dy, dz = eye.Y - target.Y, eye.Z - target.Z
	local length = math.sqrt(dy * dy + dz * dz)
	local sin, cos = dy / length, dz / length
	assert(math.abs(sin - math.sin(math.rad(55))) < 0.001, "Changed viewing angle")
	local slope = math.tan(math.rad(camera.FieldOfView / 2))
	local aspect = camera.ViewportSize.X / camera.ViewportSize.Y
	local left, right, bottom, top = 1, -1, 1, -1
	for _, x in { -100.5, 100.5 } do
		for _, z in { -100.5, 100.5 } do
			for _, y in { -1, 17 } do
				local depth = (eye.Y - y) * sin + (eye.Z - z) * cos
				local u = (x - eye.X) / (depth * slope * aspect)
				local v = ((y - eye.Y) * cos - (z - eye.Z) * sin) / (depth * slope)
				assert(depth > 0 and math.max(math.abs(u), math.abs(v)) < 1, "Corner clipped")
				left, right = math.min(left, u), math.max(right, u)
				bottom, top = math.min(bottom, v), math.max(top, v)
			end
		end
	end
	local fill = math.max(right - left, top - bottom) / 2
	assert(fill >= 0.8 and fill <= 0.9, "Arena fill outside target: " .. fill)
end

return {
	M01 = function(newWorld)
		local w, p = active(newWorld)
		w:startClient(p)
		local camera = w.workspace.CurrentCamera
		assert(camera.CameraType == "Custom", "Camera taken from live player")
		p:die()
		w.clock:advance(0)
		local eye = camera.CFrame.eye
		assert(camera.CameraType == "Scriptable" and eye.Y > 100 and eye.Z > 0, "Missing angled view")
		checkFrame(camera)
		for _, size in { { X = 2560, Y = 1080 }, { X = 1024, Y = 768 }, { X = 360, Y = 800 } } do
			camera.ViewportSize = size
			camera:GetPropertyChangedSignal("ViewportSize"):Fire()
			checkFrame(camera)
		end
		assert(camera.CFrame.eye.Y > eye.Y, "Portrait view did not widen")
	end,
	M02 = function(newWorld)
		local w = active(newWorld)
		local late = w:join()
		local gui, client = w:startClient(late)
		local screen = gui:FindFirstChild("MatchStatusUI")
		assert(w.workspace.CurrentCamera.CameraType == "Scriptable" and late.loads == 0, "Late admission")
		local camera = w:replaceCamera()
		assert(camera.CameraType == "Scriptable", "Lost overhead on replacement")
		w.clock:advance(60)
		assert(not screen:FindFirstChild("Results").Visible, "Late player credited")
		client.Destroying:Fire()
		assert(camera.CameraType == "Custom" and camera:GetPropertyChangedSignal("ViewportSize"):count() == 0, "Camera leaked")
	end,
	M03 = function(newWorld)
		local w, p = active(newWorld)
		w:startClient(p)
		p:die()
		w.clock:advance(0)
		-- Inject a new character without implementing the next round.
		p:LoadCharacterAsync()
		w.clock:advance(1)
		local camera = w.workspace.CurrentCamera
		assert(camera.CameraType == "Custom" and camera.CameraSubject == p.Character.humanoid, "Subject not restored")
	end,
	M04 = function(newWorld)
		local w, p = active(newWorld)
		w:leave(w.initial[2])
		w:leave(w.initial[3])
		w.clock:advance(0)
		w:startClient(p)
		assert(w.workspace.CurrentCamera.CameraType == "Custom", "Winner lost character view")
		w:leave(p)
		local gui = w:startClient(w:join(p.UserId))
		assert(w.workspace.CurrentCamera.CameraType == "Scriptable", "Reconnect inherited winner view")
		assert(not gui:FindFirstChild("MatchStatusUI"):FindFirstChild("Results").Visible, "Reconnect inherited trophy")
	end,

	M05 = function(newWorld)
		-- Active can replicate before both the avatar and its admission attribute.
		for _, avatarFirst in { true, false } do
			local w, p = active(newWorld)
			local character, id = p.Character, p:GetAttribute("MatchRoundId")
			p.Character = nil
			p:SetAttribute("MatchRoundId", nil)
			w:startClient(p)
			local camera = w.workspace.CurrentCamera
			assert(camera.CameraType == "Scriptable", "Missing provisional overhead")
			if not avatarFirst then p:SetAttribute("MatchRoundId", id) end
			p.Character = character
			p.CharacterAdded:Fire(character)
			if avatarFirst then p:SetAttribute("MatchRoundId", id) end
			assert(camera.CameraType == "Custom" and camera.CameraSubject == character.humanoid, "Late avatar lost controls")
			p:die()
			w.clock:advance(0)
			assert(w:latest().state == "Active" and camera.CameraType == "Scriptable", "Delayed avatar blocked elimination view")
			w.initial[2]:die()
			w.clock:advance(0)
			assert(w:latest().state == "Results" and camera.CameraType == "Scriptable", "Lost overhead during Results")
			w.clock:advance(10)
			assert(camera.CameraType == "Custom" and camera.CameraSubject == p.Character.humanoid, "Next round lost controls")
		end
	end,

	M06 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.workspace.StreamingEnabled = true
		w:start()
		w.clock:advance(44) -- 21 seconds left in the two-player match.
		local late = w:join()
		local gui = w:startClient(late)
		local screen = gui:FindFirstChild("MatchStatusUI")
		local camera = w.workspace.CurrentCamera
		local deck = w.workspace:FindFirstChild("TestArena"):FindFirstChild("Floor"):FindFirstChild("Deck")
		local status = w:latest()
		assert(status.connectedCount == 3 and status.aliveCount == 2 and status.participantCount == 2, "Late admission")
		assert(screen:FindFirstChild("Match"):FindFirstChild("Clock").Text == "00:21", "Wrong join time")
		assert(not late.Character and not camera.CameraSubject and camera.CameraType == "Scriptable", "Camera requires an avatar")
		checkFrame(camera)
		-- This validates the server request. Only Studio can verify actual streaming.
		assert(deck and deck.Anchored and late.ReplicationFocus == deck, "No arena focus before first spawn")
		assert(not w.initial[1].ReplicationFocus and not w.initial[2].ReplicationFocus, "Playing clients lost default focus")
		w.clock:advance(21)
		assert(w:latest().state == "Results" and late.loads == 0 and not late:GetAttribute("ResultRoundId"), "Observer credited")
		assert(late.ReplicationFocus == deck and camera.CameraType == "Scriptable", "Observer lost Results view")
		w.clock:advance(5)
		assert(w:latest().state == "Countdown" and not late.ReplicationFocus and late.loads == 0, "Focus or spawn leaked")
		w.clock:advance(5)
		assert(w:latest().aliveCount == 3 and late:GetAttribute("MatchRoundId") == 2 and late.loads == 1, "Missed next round")
		assert(camera.CameraType == "Custom" and camera.CameraSubject == late.Character.humanoid, "Wrong next camera")
		assert(not late.ReplicationFocus and not late.Character.root.Anchored, "Normal play not restored")
	end,

	M07 = function(newWorld)
		local w = newWorld({ initial = 2 })
		w.workspace.StreamingEnabled = false
		w:start()
		w.clock:advance(44)
		local late = w:join()
		local _, client = w:startClient(late)
		assert(not late.ReplicationFocus and not late.Character, "Unexpected focus or avatar")
		local old = w.workspace.CurrentCamera
		w.workspace.CurrentCamera = nil
		w.workspace:GetPropertyChangedSignal("CurrentCamera"):Fire()
		local camera = w:replaceCamera()
		assert(camera.CameraType == "Scriptable", "Late camera was not bound")
		-- Simulate client startup reclaiming the same camera after HUD mount.
		camera.CameraType, camera.CFrame, camera.Focus = "Custom", nil, nil
		camera:GetPropertyChangedSignal("CameraType"):Fire()
		assert(camera.CameraType == "Scriptable" and camera.Focus, "Camera ownership lost during initialization")
		checkFrame(camera)
		assert(old:GetPropertyChangedSignal("CameraType"):count() == 0, "Old camera listener leaked")
		w.clock:advance(31)
		assert(late.loads == 1 and camera.CameraSubject == late.Character.humanoid, "Next avatar not followed")
		assert(camera.CameraType == "Custom" and camera:GetPropertyChangedSignal("CameraType"):count() == 0, "Overhead retained control")
		client.Destroying:Fire()
	end,
}
