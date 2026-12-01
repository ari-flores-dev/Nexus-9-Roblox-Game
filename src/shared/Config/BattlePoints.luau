--!strict
-- Battle Points earned per action, and the score streaks they buy.
local Types = require(script.Parent.Parent.Types)

local Rewards = table.freeze({
	Elimination = 100,
	Assist = 50,
	HealPer50 = 10,
	Revive = 75,
	ObjectiveCapture = 250,
	ObjectiveDefend = 150,
	BoilerCoreBreak = 200,
	BigTargetKill = 500, -- giant, vehicle or hero
	SpotAssist = 25,
})

local Streaks: { [Types.StreakId]: Types.StreakDef } = {
	FlamethrowerTrooper = {
		id = "FlamethrowerTrooper",
		displayName = "Flamethrower Trooper",
		cost = 1500,
		teamLimit = 3,
		health = 300,
	},
	LandshipTank = {
		id = "LandshipTank",
		displayName = "Landship Tank",
		cost = 3500,
		teamLimit = 1,
		health = 3000,
	},
	Vessel = {
		id = "Vessel",
		displayName = "Vessel Transformation",
		cost = 4500,
		teamLimit = 1,
		durationSeconds = 60,
		health = 4000,
	},
	Zeppelin = {
		id = "Zeppelin",
		displayName = "Zeppelin",
		cost = 5500,
		teamLimit = 1,
		durationSeconds = 90,
		health = 6000,
	},
	Hero = {
		id = "Hero",
		displayName = "Hero",
		cost = 6000,
		teamLimit = 1,
		health = 1000,
	},
}

return table.freeze({
	Rewards = Rewards,
	Streaks = table.freeze(Streaks),
	DeathKeepFraction = 0.5, -- unspent BP are halved on death
})
