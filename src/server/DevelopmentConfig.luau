--!strict
-- Stop Studio play, change this toggle, then start a fresh playtest.
local DevelopmentConfig = {
	SoloTestingEnabled = true,
}

function DevelopmentConfig.resolve(soloRequested: boolean)
	local solo = game:GetService("RunService"):IsStudio() and soloRequested
	return table.freeze({
		soloTesting = solo,
		minimumPlayers = if solo then 1 else 2,
		maximumPlayers = 4, -- One protected pad per entrant.
		countdownSeconds = if solo then 3 else 5,
		spawnTimeoutSeconds = 15, -- Shared by the entire round.
		activeSeconds = if solo then 600 else 60,
		-- Future last-survivor checks must respect this policy before ending a round.
		winnerDetectionEnabled = not solo,
		testArenaEnabled = true,
		arenaSize = 200,
		hudEnabled = true,
		resultsSeconds = 5, -- Reserved for the prototype's later Results state.
	})
end

return table.freeze(DevelopmentConfig)
