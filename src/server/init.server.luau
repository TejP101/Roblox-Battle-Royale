--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

if RunService:IsStudio() then
	-- Only the server can admit and spawn entrants after the countdown.
	Players.CharacterAutoLoads = false
	local MatchService = require(script.MatchService)
	MatchService.start()
end
