--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

if RunService:IsStudio() then
	-- Keep the baseplate empty until a later session explicitly spawns entrants.
	Players.CharacterAutoLoads = false
	local MatchService = require(script.MatchService)
	MatchService.start()
end
