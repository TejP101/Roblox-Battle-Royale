--!strict
-- Fixed view of TestArena. Reframe only when the camera or viewport changes.
local EliminationCamera = {}

local function frame(camera: Camera)
	local size = camera.ViewportSize
	local aspect = math.max(size.X, 1) / math.max(size.Y, 1)
	local slope = math.tan(math.rad(camera.FieldOfView / 2))
	local tilt = math.rad(55)
	local sin, cos = math.sin(tilt), math.cos(tilt)
	-- Bound the 200-stud deck and corner pillars from Y=-1 to Y=17.
	local radius, halfHeight = 101, 9
	local limit = 0.88 * slope
	local nearDepth = radius * cos + halfHeight * sin
	local projectedHeight = radius * sin + halfHeight * cos
	local widthFit = nearDepth + radius / (limit * aspect)
	local distance = math.max(widthFit, projectedHeight / limit)

	-- The near edge projects larger. Shift the aim down to balance the
	-- margins above the far wall and below the near deck without tilting.
	local offset = projectedHeight * (radius * cos - halfHeight * sin) / distance
	local center = Vector3.new(0, 8 - offset * cos, offset * sin)
	local eye = Vector3.new(0, center.Y + distance * sin, center.Z + distance * cos)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye, center)
	camera.Focus = CFrame.new(center)
end

function EliminationCamera.new(player: Player)
	local active: Camera? = nil
	local resize: RBXScriptConnection? = nil
	local ownership: RBXScriptConnection? = nil
	local waiting: RBXScriptConnection? = nil
	local overhead = false
	local viewingRound: number? = nil
	local restoredRound: number? = nil

	local function release()
		if ownership then ownership:Disconnect() end
		ownership = nil
		if resize then resize:Disconnect() end
		resize = nil
		if active then active.CameraType = Enum.CameraType.Custom end
		active = nil
	end

	local function restore(character: Model)
		if waiting then waiting:Disconnect() end
		waiting = nil
		local function attach()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local camera = workspace.CurrentCamera
			if camera and humanoid and player.Character == character then
				camera.CameraSubject = humanoid
				camera.CameraType = Enum.CameraType.Custom
				return true
			end
			return false
		end
		if not attach() then
			waiting = character.ChildAdded:Connect(function()
				if attach() and waiting then
					waiting:Disconnect()
					waiting = nil
				end
			end)
		end
	end

	local function bind()
		release()
		local camera = workspace.CurrentCamera
		if overhead and camera then
			active = camera
			frame(camera)
			resize = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				frame(camera)
			end)
			-- Startup can reset the same camera without replacing CurrentCamera.
			ownership = camera:GetPropertyChangedSignal("CameraType"):Connect(function()
				if active == camera and camera.CameraType ~= Enum.CameraType.Scriptable then
					frame(camera)
				end
			end)
		end
	end

	local replaced = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bind)
	local added = player.CharacterAdded:Connect(function(character)
		if overhead then
			restoredRound = viewingRound
			overhead = false
			release()
		end
		-- Waiting can release the overhead view before the next avatar exists.
		restore(character)
	end)
	local function set(enabled: boolean, roundId: number?, provisional: boolean?)
		-- Old HUD ticks can still arrive after CharacterAdded.
		if enabled and roundId == restoredRound then return end
		-- A delayed first avatar ends a provisional view, not the round.
		-- Only a confirmed overhead view needs protection from stale ticks.
		viewingRound = if provisional then nil else roundId
		if enabled == overhead then return end
		overhead = enabled
		if waiting then waiting:Disconnect() end
		waiting = nil
		bind()
		if not enabled and player.Character then restore(player.Character) end
	end
	local function destroy()
		replaced:Disconnect()
		added:Disconnect()
		if waiting then waiting:Disconnect() end
		release()
	end
	return { set = set, destroy = destroy }
end

return EliminationCamera
