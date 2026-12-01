--!strict
-- Core combat and Skyhook Rig tuning.
return table.freeze({
	Soldier = table.freeze({
		maxHealth = 150,
		regenDelaySeconds = 5,
		reviveWindowSeconds = 10,
	}),
	Rig = table.freeze({
		hookRange = 60, -- studs
		hookCost = 5, -- Steam per hook shot
		boostCostPerSecond = 25,
		groundRefillPerSecond = 10,
		maxSpeed = 120, -- studs per second; the server corrects anything faster
		airborneSpreadMultiplier = 1.3,
		flameSteamDrainMultiplier = 2,
	}),
	Colossus = table.freeze({
		coreLanceMultiplier = 5,
		coreBulletMultiplier = 2,
		limbCrippleDamage = 400,
		coreShiftHealthFraction = 0.3,
		coreSpots = table.freeze({ "Neck", "Chest", "LeftShoulder", "RightShoulder", "LowerBack" }),
	}),
	Hero = table.freeze({
		maxHealth = 1000,
	}),
})
