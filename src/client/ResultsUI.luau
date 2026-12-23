--!strict
-- One reusable local card. Only the server's current-round participants get personal stats.
local ResultsUI = {}

type Standing = { userId: number, placement: number, survivalSeconds: number, eliminated: boolean }
type Status = {
	state: string, roundId: number, outcome: string?, aliveCount: number, soloTesting: boolean,
	winnerUserId: number?, winnerName: string?, standings: { Standing }?,
}
type Card = { kind: string, stats: string, detail: string }
local titles: { [string]: string } = {
	Victory = "VICTORY", Defeat = "DEFEAT", Draw = "DRAW", Eliminated = "ELIMINATED",
	TrainingComplete = "TRAINING COMPLETE", TrainingEliminated = "TRAINING ENDED",
}

local function timeText(seconds: number): string
	return ("%02d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

local function personal(row: Standing, outcome: string?): string
	local rank = if outcome == "Draw" and row.placement == 1 then "TIED" else "#" .. tostring(row.placement)
	return ("%s    /    SURVIVED %s"):format(rank, timeText(row.survivalSeconds))
end

local function standing(status: Status, player: Player): Standing?
	if player:GetAttribute("ResultRoundId") ~= status.roundId then return nil end
	if status.state == "Results" then
		for _, row in status.standings or {} do
			if row.userId == player.UserId then return row end
		end
	elseif status.state == "Active" and player:GetAttribute("Eliminated") then
		local place = player:GetAttribute("Placement")
		local seconds = player:GetAttribute("SurvivalSeconds")
		-- Final deaths can replicate before the Draw snapshot. Wait for its
		-- outcome so the elimination reveal cannot briefly claim first place.
		if place == 1 and not status.soloTesting then return nil end
		if place and seconds then
			return { userId = player.UserId, placement = place, survivalSeconds = seconds, eliminated = true }
		end
	end
	return nil
end

type Block = (Instance, string, number, number, number, number, Color3, number?, number?) -> Frame
type Label = (Instance, string, number, number, number, Color3) -> TextLabel

function ResultsUI.new(screen: ScreenGui, block: Block, label: Label)
	local gold = Color3.fromRGB(255, 201, 77)
	local red = Color3.fromRGB(248, 72, 65)
	local steel = Color3.fromRGB(191, 208, 225)
	local white = Color3.fromRGB(248, 249, 250)
	local amber = Color3.fromRGB(255, 170, 35)
	local dark = Color3.fromRGB(17, 21, 28)
	local panel = Instance.new("CanvasGroup")
	panel.Name = "Results"
	panel.Size = UDim2.fromOffset(480, 208)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.Parent = screen
	local scale = Instance.new("UIScale", panel)
	local intro = game:GetService("TweenService"):Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Quart),
		{ GroupTransparency = 0 })

	-- Angled, inset plates and emblems use only local GUI primitives.
	local function plate(y: number, width: number, height: number, edge: Color3)
		local span = width - height
		for inset = 0, 1 do
			local h = height - 2 * inset
			local color = if inset == 0 then edge else dark
			block(panel, "Band", 0, y, span, h, color)
			for _, side in { -1, 1 } do
				block(panel, "Tip", side * span / 2, y, h / math.sqrt(2), h / math.sqrt(2), color, 0, 45)
			end
		end
	end

	local function emblem(kind: string, color: Color3)
		local icon = block(panel, "Emblem", 0, -62, 100, 76, dark, 1)
		local function line(x: number, y: number, w: number, h: number, angle: number)
			block(icon, kind, x, y, w, h, color, 0, angle)
		end
		for _, s in { -1, 1 } do
			if kind == "Victory" then
				line(s * 26, -19, 16, 4, 0)
				line(s * 30, -10, 4, 21, s * 20)
				line(s * 21, 1, 17, 4, -s * 30)
				line(s * 13, -11, 9, 32, s * 14)
			elseif kind == "Defeat" then
				line(s * 17, -26, 29, 6, s * 19)
				line(s * 27, -6, 6, 36, s * 12)
				line(s * 14, 19, 6, 32, s * 43)
				line(s * 13, -5, 13, 29, s * 12)
				line(s * 10, 10, 9, 14, s * 30)
			elseif kind == "Draw" then
				line(s * 12, 0, 16, 53, 0)
				line(s * 39, -6, 28, 6, 0)
				line(s * 35, 5, 20, 5, 0)
			else
				for _, y in { -12, 10 } do line(s * 15, y, 41, 10, -s * 36) end
			end
		end
		if kind == "Defeat" then
			-- Carve a jagged split across the two shield halves.
			block(icon, "Crack", 1, -19, 6, 28, dark, 0, 24)
			block(icon, "Crack", 1, -3, 6, 16, dark, 0, -48)
			block(icon, "Crack", 2, 13, 6, 28, dark, 0, 20)
		elseif kind == "Victory" then
			line(0, -11, 25, 33, 0)
			line(0, 13, 7, 23, 0)
			line(0, 24, 26, 5, 0)
			line(0, 29, 34, 5, 0)
		end
	end

	local function clearArtwork()
		intro:Cancel()
		for _, child in panel:GetChildren() do
			if child ~= scale then child:Destroy() end
		end
	end

	local last = ""
	local function paint(card: Card)
		local kind = card.kind
		local key = kind .. card.stats .. card.detail
		if key == last then return end
		last = key
		clearArtwork()
		local training = kind == "TrainingComplete" or kind == "TrainingEliminated"
		local color = if training then amber elseif kind == "Victory" then gold
			elseif kind == "Draw" then steel else red
		if kind ~= "Eliminated" then emblem(kind, color) end
		plate(8, 474, 60, color)
		if not training then
			for _, s in { -1, 1 } do
				for _, x in { 166, 181 } do
					for _, d in { -1, 1 } do
						block(panel, "Chevron", s * x, 8 + d * 6, 21, 6, color, 0, -s * d * 48)
					end
				end
			end
		end
		local title = label(panel, "Title", 8, if training then 390 else 300,
			if training or kind == "Eliminated" then 34 else 46, if training or kind == "Draw" then white else color)
		title.Text = titles[kind]
		title.TextScaled = true
		plate(55, 380, 34, steel)
		local stats = label(panel, "Stats", 55, 332, 19, white)
		stats.Font = Enum.Font.Code
		stats.Text = card.stats
		if card.detail ~= "" then
			plate(88, 324, 30, steel)
			local detail = label(panel, "Detail", 88, 280, 17, white)
			detail.Font = Enum.Font.Code
			detail.TextScaled = true
			detail.Text = card.detail
		end
		panel.GroupTransparency = 1
		panel.Visible = true
		intro:Play()
	end

	local pending: thread? = nil
	local shownRound: number? = nil
	local final: Card? = nil
	local function clear()
		if pending then task.cancel(pending) end
		pending, final, shownRound = nil, nil, nil
		if last ~= "" then clearArtwork() end
		last = ""
		panel.Visible = false
	end

	local function update(status: Status, player: Player): boolean
		if shownRound ~= status.roundId then clear() end
		local row = standing(status, player)
		if not row then
			if panel.Visible then clear() end
			return false
		end
		local stats = personal(row, status.outcome)
		-- A last death can arrive in the same snapshot as Results. Give it
		-- one short reveal before replacing it with the final outcome.
		if row.eliminated and not shownRound then
			paint({ kind = "Eliminated", stats = stats, detail = "" })
			pending = task.delay(1.5, function()
				pending = nil
				if final then paint(final) end
			end)
		end
		shownRound = status.roundId
		if status.state == "Results" and status.outcome then
			local kind, detail = status.outcome, ""
			if kind == "Victory" and status.winnerUserId ~= player.UserId then
				kind, detail = "Defeat", "WINNER   " .. (status.winnerName or "")
			elseif kind == "Draw" then
				detail = if status.aliveCount == 0 then "NO SURVIVORS"
					else ("%d SURVIVORS  /  TIME LIMIT"):format(status.aliveCount)
			elseif kind == "TrainingComplete" or kind == "TrainingEliminated" then
				stats = "SOLO TEST    /    " .. timeText(row.survivalSeconds)
			end
			final = { kind = kind, stats = stats, detail = detail }
			if not pending then paint(final) end
		end
		return true
	end
	local function destroy()
		clear()
		intro:Destroy()
	end
	return { panel = panel, scale = scale, update = update, destroy = destroy }
end

return ResultsUI
