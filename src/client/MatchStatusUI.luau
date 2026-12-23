--!strict
local MatchStatusUI = {}

type Snapshot = {
	aliveCount: number,
	outcome: string?,
	winnerUserId: number?,
	winnerName: string?,
	standings: { { userId: number, placement: number, survivalSeconds: number, eliminated: boolean } }?,
	revision: number,
	roundId: number,
	state: string,
	deadline: number?,
	connectedCount: number,
	minimumPlayers: number,
	participantCount: number,
	preparing: boolean,
	held: boolean,
	holdReason: string?,
	hudEnabled: boolean,
	soloTesting: boolean,
}

type View = {
	counter: string,
	countdown: string,
	clock: string,
	badge: string,
	state: string,
	mode: string,
	title: string,
	timer: string,
	roundId: number,
	connectedCount: number,
	minimumPlayers: number,
	participantCount: number,
}

local holdMessages: { [string]: string } = {
	SpawnTimeout = "Character loading timed out",
	SpawnFailed = "Character loading failed",
	NotEnoughPlayers = "Too few players to start",
	Empty = "No participants remaining",
}

-- Pure formatting for both the Roblox client and the headless test suite.
-- Only the server may admit a player or start and end a match.
function MatchStatusUI.describe(status: Snapshot, localRoundId: number?, now: number): View?
	if status.hudEnabled ~= true then
		return nil
	end

	local seconds = math.max(0, math.ceil((status.deadline or now) - now))
	local mode, title, timer = "Waiting", "Waiting for players", ""
	if status.held then
		mode = "Held"
		title = holdMessages[status.holdReason or ""] or "Development hold"
	elseif status.state == "Results" then
		mode = "Results"
		if status.connectedCount >= status.minimumPlayers and seconds > 0 then
			timer = tostring(seconds)
			title = "Next round in " .. timer
		elseif status.connectedCount < status.minimumPlayers then
			title = "Waiting for players"
		else
			title = ""
		end
	elseif status.state == "Active" then
		mode, title = "Active", ""
		timer = ("%02d:%02d"):format(math.floor(seconds / 60), seconds % 60)
	elseif status.state == "Countdown" then
		if status.preparing or seconds == 0 then
			mode, title = "Preparing", "Preparing characters"
		else
			mode, title, timer = "Countdown", "Match starts in", tostring(seconds)
		end
	end
	if (mode == "Active" or status.preparing) and not status.held and localRoundId ~= status.roundId then
		mode, title = "LateJoin", "Waiting for next round"
	end

	return {
		counter = ("%d  ALIVE"):format(status.aliveCount),
		countdown = if mode == "Countdown" and seconds <= 3 then timer else "",
		clock = if status.state == "Active" then timer
			elseif mode == "Countdown" then ("00:%02d"):format(seconds)
			elseif mode == "Results" then "00:00" else "--:--",
		badge = if status.soloTesting then "SOLO TEST" else "",
		state = status.state,
		mode = mode,
		title = title,
		timer = timer,
		roundId = status.roundId,
		connectedCount = status.connectedCount,
		minimumPlayers = status.minimumPlayers,
		participantCount = status.participantCount,
	}
end

-- A roster change or a clock tick must never replay the announcement.
function MatchStatusUI.announcement(previous: View?, view: View): string?
	if view.mode == "Active" and view.timer ~= "00:00"
		and (not previous or previous.roundId ~= view.roundId or previous.mode ~= "Active") then
		return "ROUND START"
	end
	if previous and previous.roundId == view.roundId and previous.state == "Active" and view.mode == "Results" then
		return "MATCH ENDED"
	end
	return nil
end

-- Use the central lane between chat and the player list when it fits. On
-- narrower screens dock inside Roblox's available space between top-bar buttons.
function MatchStatusUI.layout(width: number, height: number, side: number,
	left: number, right: number, topHeight: number, chatBottom: number)
	local lane = width - 2 * (side + 8)
	local scale = math.clamp(height / 790, 0.82, 1.55)
	local compact = lane < 234
	local x, y = width / 2, 10
	if compact and right - left >= 150 and topHeight >= 40 then
		scale = math.min(scale, (right - left - 8) / 288, (topHeight - 4) / 76)
		x = math.clamp(x, left + 144 * scale, right - 144 * scale)
		y = -topHeight / 2 - 38 * scale
	else
		scale = math.min(scale, math.max(1, if compact then width - 16 else lane) / 288)
		if compact then
			-- If the top bar itself is crowded, clear the chat input below it.
			y = math.max(10, math.min(chatBottom + 8, height - 76 * scale - 88))
		end
	end
	local bannerScale = math.min(math.clamp(height / 800, 0.72, 1.5),
		math.max(1, if compact then width - 16 else lane) / 384)
	return x, y, scale, bannerScale, compact
end

local function createDisplay(playerGui: PlayerGui, player: Player)
	local tweenService = game:GetService("TweenService")
	local guiService = game:GetService("GuiService")
	local chat = game:GetService("TextChatService")
	local window = chat:FindFirstChildOfClass("ChatWindowConfiguration")
	local input = chat:FindFirstChildOfClass("ChatInputBarConfiguration")
	local charcoal = Color3.fromRGB(24, 30, 38)
	local steel = Color3.fromRGB(44, 52, 63)
	local white = Color3.fromRGB(249, 250, 251)
	local amber = Color3.fromRGB(255, 171, 40)
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchStatusUI"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None

	-- Coordinates inside each component are relative to its center.
	local function block(parent: Instance, name: string, x: number, y: number,
		w: number, h: number, color: Color3, transparency: number?, angle: number?)
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.new(0.5, x, 0.5, y)
		frame.Size = UDim2.fromOffset(w, h)
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = transparency or 0
		frame.BorderSizePixel = 0
		frame.Rotation = angle or 0
		frame.Parent = parent
		return frame
	end

	local function label(parent: Instance, name: string, y: number, width: number, size: number, color: Color3)
		local text = Instance.new("TextLabel")
		text.Name = name
		text.BackgroundTransparency = 1
		text.AnchorPoint = Vector2.new(0.5, 0.5)
		text.Position = UDim2.new(0.5, 0, 0.5, y)
		text.Size = UDim2.fromOffset(width, size + 6)
		text.Font = Enum.Font.GothamBlack
		text.TextSize = size
		text.TextColor3 = color
		text.TextStrokeTransparency = 0.75
		text.Text = ""
		text.Parent = parent
		return text
	end

	-- A pair of diamonds caps each solid band. Inset the fill by one pixel.
	local function plate(parent: Frame, y: number, width: number, height: number)
		local span = width - height
		for inset = 0, 1 do
			local color = if inset == 0 then amber else charcoal
			local h = height - 2 * inset
			block(parent, "Band", 0, y, span, h, color)
			for _, side in { -1, 1 } do
				block(parent, "Bevel", side * span / 2, y, h / math.sqrt(2), h / math.sqrt(2), color, 0, 45)
			end
		end
	end

	local function flare(parent: Instance, y: number, width: number)
		for _, height in { 7, 2 } do
			local line = block(parent, "Flare", 0, y, width, height, amber, if height == 7 then 0.8 else 0)
			local gradient = Instance.new("UIGradient")
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			})
			gradient.Parent = line
		end
	end

	local bar = block(screen, "Match", 0, 0, 288, 76, charcoal, 1)
	bar.AnchorPoint = Vector2.new(0.5, 0)
	local barScale = Instance.new("UIScale", bar)
	for _, side in { -1, 1 } do
		for _, y in { -17, -11 } do
			block(bar, "Rail", side * 126, y, 36, 1, amber, 0.25)
		end
	end
	plate(bar, 22, 166, 28)
	plate(bar, -12, 250, 48)
	flare(bar, -36, 164)
	local clock = label(bar, "Clock", -12, 140, 38, white)
	local counter = label(bar, "Participants", 24, 112, 14, white)
	counter.Position = UDim2.new(0.5, 11, 0.5, 24)
	-- Two small silhouettes, built locally without an external icon asset.
	for _, offset in { -50, -42 } do
		local head = block(bar, "Head", offset, 21, 6, 6, white)
		Instance.new("UICorner", head).CornerRadius = UDim.new(0.5, 0)
		local shoulders = block(bar, "Shoulders", offset, 28, 8, 6, white)
		Instance.new("UICorner", shoulders).CornerRadius = UDim.new(0, 2)
	end
	for _, x in { -94, -82, 82, 94 } do
		for _, side in { -1, 1 } do
			block(bar, "Chevron", x, -12 + side * 4, 12, 4, amber, 0, -side * 48)
		end
	end

	local center = block(screen, "Countdown", 0, 0, 176, 120, charcoal, 1)
	local centerScale = Instance.new("UIScale", center)
	plate(center, 0, 168, 96)
	flare(center, -48, 144)
	local number = label(center, "Seconds", 0, 120, 80, white)
	local pulse = Instance.new("UIScale", number)
	local settle = tweenService:Create(pulse, TweenInfo.new(0.28, Enum.EasingStyle.Quart), { Scale = 1 })
	local reveal = tweenService:Create(number, TweenInfo.new(0.16), { TextTransparency = 0 })

	-- Only the small announcement strip needs group compositing.
	local banner = Instance.new("CanvasGroup")
	banner.Name = "Announcement"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Size = UDim2.fromOffset(384, 56)
	banner.BackgroundTransparency = 1
	banner.Visible = false
	banner.Parent = screen
	local bannerScale = Instance.new("UIScale", banner)
	local shade = block(banner, "Shade", 0, 0, 384, 40, charcoal, 0.18)
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0),
		NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = shade
	for _, side in { -1, 1 } do
		block(banner, "Accent", side * 147, 0, 54, 2, amber)
	end
	flare(banner, 19, 230)
	local headline = label(banner, "Headline", 0, 236, 21, white)
	local enter = tweenService:Create(banner, TweenInfo.new(0.18), { GroupTransparency = 0 })
	local exit = tweenService:Create(banner, TweenInfo.new(0.4, Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out, 0, false, 1.42), { GroupTransparency = 1 })
	enter.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then exit:Play() end
	end)
	exit.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then banner.Visible = false end
	end)

	local footer = block(screen, "Development", 0, 0, 320, 24, charcoal, 0.16)
	footer.AnchorPoint = Vector2.new(0.5, 1)
	footer.Position = UDim2.new(0.5, 0, 1, -8)
	local footerScale = Instance.new("UIScale", footer)
	local details = label(footer, "Diagnostics", 0, 316, 11, white)
	local badge = label(footer, "TestMode", -23, 96, 12, amber)
	local notice = block(footer, "Notice", 0, -51, 296, 26, steel, 0.12)
	local message = label(notice, "Message", 0, 290, 13, white)

	local results = require(script.Parent.ResultsUI).new(screen, block, label)
	local function resize()
		local area = screen.AbsoluteSize
		local top = guiService:GetInsetArea(Enum.ScreenInsets.TopbarSafeInsets)
		local side, bottom = 310, 0
		for _, item in { window, input } do
			if item and item.Enabled and item.AbsoluteSize.X > 0 then
				side = math.max(side, item.AbsolutePosition.X + item.AbsoluteSize.X)
				bottom = math.max(bottom, item.AbsolutePosition.Y + item.AbsoluteSize.Y)
			end
		end
		local x, y, scale, strip, compact = MatchStatusUI.layout(area.X, area.Y, side,
			top.Min.X, top.Max.X, top.Height, bottom)
		bar.Position = UDim2.fromOffset(x, y)
		barScale.Scale = scale
		footerScale.Scale = math.min(math.clamp(area.Y / 800, 0.8, 1.4), math.max(1, area.X - 16) / 320)

		-- Fit the whole overlay, including its edges, between chat and the
		-- visible footer. Keep the usual position when it already fits.
		local headerBottom = y + 76 * scale
		local topEdge = math.max(headerBottom, if compact then bottom + 4 else 0)
		local bottomEdge = area.Y - 12 - footerScale.Scale * (if notice.Visible then 76 else 42)
		local function fit(panel: GuiObject, scaler: UIScale, preferred: number, targetY: number)
			local height = panel.Size.Y.Offset
			-- Preserve legibility if chat covers almost the entire screen.
			scaler.Scale = math.min(preferred, math.max(0.45, (bottomEdge - topEdge) / height))
			local half = height * scaler.Scale / 2
			local position = math.min(math.max(targetY, topEdge + half), bottomEdge - half)
			panel.Position = UDim2.new(0.5, 0, 0, position)
		end
		local cardWidth = math.max(1, area.X - 20)
		local cardX = area.X / 2
		if bottom > 0 and bottomEdge - topEdge < 132 and area.X - side >= 300 then
			-- On short landscape screens use the clear space beside chat.
			cardWidth = area.X - side - 16
			cardX = side + 8 + cardWidth / 2
		end
		local cardTop = if cardX ~= area.X / 2 then headerBottom else topEdge
		local cardScale = math.min(cardWidth / 480, math.clamp(area.Y / 700, 0.62, 1.55),
			math.max(0.45, (bottomEdge - cardTop) / 208))
		results.scale.Scale = cardScale
		local cardY = if results.panel.Visible and not notice.Visible then bottomEdge - 104 * cardScale
			else math.min(bottomEdge - 104 * cardScale, math.max(area.Y / 2, cardTop + 104 * cardScale))
		results.panel.Position = UDim2.fromOffset(cardX, cardY)
		fit(banner, bannerScale, strip, headerBottom + strip * 40)
		fit(center, centerScale, math.clamp(area.Y / 680, 0.68, 1.4), area.Y / 2)
	end

	local connections: { RBXScriptConnection } = {}
	local function watch(item: Instance, property: string)
		table.insert(connections, item:GetPropertyChangedSignal(property):Connect(resize))
	end
	watch(screen, "AbsoluteSize")
	watch(guiService, "TopbarInset")
	for _, item in { window, input } do
		if item then
			watch(item, "AbsolutePosition")
			watch(item, "AbsoluteSize")
			watch(item, "Enabled")
		end
	end
	screen.Parent = playerGui
	resize()

	local function update(view: View, announcement: string?, current: Snapshot)
		local wasVisible = results.panel.Visible
		local personal = results.update(current, player)
		if wasVisible ~= personal then resize() end
		bar.Visible = current.state ~= "Results"
		clock.Text = view.clock
		counter.Text = view.counter
		badge.Text = view.badge
		details.Text = ("ROUND %02d    /    %s    /    CONNECTED %d    /    MIN %d"):format(
			view.roundId, string.upper(view.state), view.connectedCount, view.minimumPlayers)
		local showNotice = view.mode ~= "Countdown" and view.title ~= ""
		if notice.Visible ~= showNotice then
			notice.Visible = showNotice
			resize()
		end
		message.Text = string.upper(view.title)
		center.Visible = view.countdown ~= ""
		if center.Visible and number.Text ~= view.countdown then
			number.Text = view.countdown
			pulse.Scale = 1.24
			number.TextTransparency = 0.75
			settle:Play()
			reveal:Play()
		elseif not center.Visible then
			number.Text = ""
		end
		if personal or current.state == "Results" then
			if banner.Visible then
				enter:Cancel()
				exit:Cancel()
				banner.Visible = false
			end
		elseif announcement then
			enter:Cancel()
			exit:Cancel()
			headline.Text = announcement:gsub(".", "%0 "):sub(1, -2)
			banner.GroupTransparency = 1
			banner.Visible = true
			enter:Play()
		end
	end
	local function destroy()
		for _, connection in connections do connection:Disconnect() end
		results.destroy()
		enter:Destroy()
		exit:Destroy()
		settle:Destroy()
		reveal:Destroy()
		screen:Destroy()
	end
	return { screen = screen, update = update, destroy = destroy }
end

local disconnect: (() -> ())? = nil

function MatchStatusUI.stop()
	if disconnect then
		disconnect()
		disconnect = nil
	end
end

function MatchStatusUI.start()
	if disconnect or not game:GetService("RunService"):IsStudio() then
		return
	end

	local http = game:GetService("HttpService")
	local player = game:GetService("Players").LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local status = game:GetService("ReplicatedStorage"):WaitForChild("MatchStatus") :: StringValue
	if disconnect then
		return
	end

	local camera = require(script.Parent.EliminationCamera).new(player)
	local snapshot: Snapshot? = nil
	local previous: View? = nil
	local display: typeof(createDisplay(playerGui, player))? = nil
	local tickThread: thread? = nil
	local function cancelTick()
		if tickThread then
			task.cancel(tickThread)
			tickThread = nil
		end
	end

	local function refresh()
		cancelTick()
		local current = snapshot
		if not current then
			return
		end
		local now = workspace:GetServerTimeNow()
		local view = MatchStatusUI.describe(current, player:GetAttribute("MatchRoundId"), now)
		if not view then
			camera.set(false)
			if display then
				local old = display
				display = nil
				old.destroy()
			end
			return
		end
		if not display then
			display = createDisplay(playerGui, player)
		end
		local credited = player:GetAttribute("ResultRoundId") == current.roundId
		-- MatchRoundId can clear before Results arrives. A preserved avatar
		-- must keep its camera during that gap. Only stats require credit.
		local eliminated = credited and player:GetAttribute("Eliminated") == true
		local provisional = current.state == "Active" and view.mode == "LateJoin" and not player.Character and not eliminated
		local watching = provisional or (current.state == "Active" and eliminated)
		local winnerView = current.winnerUserId == player.UserId and (credited or player.Character ~= nil)
		camera.set(watching or (current.state == "Results" and not winnerView), current.roundId, provisional)
		display.update(view, MatchStatusUI.announcement(previous, view), current)
		previous = view

		-- Wake at the next visible second. Re-read server time after any scheduling delay.
		local remaining = (current.deadline or now) - now
		if view.timer ~= "" and remaining > 0 then
			tickThread = task.delay(remaining - math.ceil(remaining) + 1, function()
				tickThread = nil
				refresh()
			end)
		end
	end

	local function readStatus()
		local ok, value = pcall(http.JSONDecode, http, status.Value)
		if not ok or type(value) ~= "table" or type(value.revision) ~= "number" then
			return
		end
		if not snapshot or value.revision > snapshot.revision then
			snapshot = value
			refresh()
		end
	end

	local statusChanged = status.Changed:Connect(readStatus)
	local attributes = {}
	for _, name in { "MatchRoundId", "ResultRoundId", "Placement", "SurvivalSeconds", "Eliminated" } do
		table.insert(attributes, player:GetAttributeChangedSignal(name):Connect(refresh))
	end
	-- A character load may clear PlayerGui. Rebuild only if this exact HUD was removed.
	local removed = playerGui.ChildRemoved:Connect(function(child)
		if display and child == display.screen then
			local old = display
			display = nil
			old.destroy()
			refresh()
		end
	end)
	disconnect = function()
		statusChanged:Disconnect()
		for _, connection in attributes do connection:Disconnect() end
		camera.destroy()
		removed:Disconnect()
		cancelTick()
		if display then
			display.destroy()
		end
	end
	readStatus()
end

return MatchStatusUI
