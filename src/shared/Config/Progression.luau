--!strict
-- Leveling rules. XP(n) = 800 + 120 * (n - 1) is the XP needed to go from level n to n + 1.
local Progression = {
	MaxAccountLevel = 100,
	MaxClassLevel = 30,
	WinBonus = 0.25,
	ScripPerMatch = 150,
}

function Progression.xpForLevel(level: number): number
	return 800 + 120 * (level - 1)
end

-- Returns the level reached with a total amount of XP, and the XP into that level.
function Progression.levelFromTotalXp(totalXp: number, maxLevel: number?): (number, number)
	local cap = maxLevel or Progression.MaxAccountLevel
	local level = 1
	local remaining = math.max(totalXp, 0)
	while level < cap do
		local needed = Progression.xpForLevel(level)
		if remaining < needed then
			break
		end
		remaining -= needed
		level += 1
	end
	return level, remaining
end

return table.freeze(Progression)
