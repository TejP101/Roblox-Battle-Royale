--!strict
-- Evaluate once per batch, after all departures from that step are counted.
local MatchRules = {}

function MatchRules.outcome(alive: number, expired: boolean, winnerDetectionEnabled: boolean): string?
	if not winnerDetectionEnabled then
		if alive == 0 then
			return "TrainingEliminated"
		end
		return if expired then "TrainingComplete" else nil
	end
	if alive == 1 then
		return "Victory"
	end
	return if alive == 0 or expired then "Draw" else nil
end

return table.freeze(MatchRules)
