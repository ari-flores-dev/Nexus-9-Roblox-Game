--!strict
-- Last Bastion: co-op survival against endless rounds of giants. Points, prices, tonics,
-- power-ups and round scaling. Change numbers here, not in gameplay code.
return table.freeze({
	startingPoints = 500,
	startingLoadout = table.freeze({ "KestrelPistol", "RigSabres" }),
	maxGuns = 2, -- buying a third gun swaps out the one in your hands
	maxTonics = 4,

	preRoundSeconds = 10, -- before round 1
	betweenRoundsSeconds = 12,
	bleedOutSeconds = 30,
	reviveSeconds = 4,
	soloSelfReviveSeconds = 6, -- Second Wind, playing alone
	soloSelfRevives = 3,
	downedCrawlSpeed = 5,
	downedHealth = 30, -- health shown while downed (giants ignore downed soldiers)
	reviveHealthFraction = 0.5,
	bulletScale = 1.6, -- guns hit giants harder here than in PvP, so round 1 isn't a slog

	Points = table.freeze({
		hit = 10, -- any hit that doesn't kill
		kill = 60,
		coreKill = 100, -- the killing blow on the Boiler Core
		meleeKill = 130, -- the killing blow with the Rig Sabres
		bossKill = 500, -- to everyone
		wardenKill = 2000, -- to everyone
		repairPlank = 10,
		repairCapPerRound = 500,
		doublePayMultiplier = 2,
	}),

	-- Rounds. Count and health follow a curve close to the classic formula: gentle for the first
	-- ten rounds, then steadily harder.
	Rounds = table.freeze({
		baseCount = 6,
		countPerRound = 2.4,
		countSquared = 0.07,
		extraPlayerCount = 0.5, -- each extra player adds 50% more giants
		maxCount = 140,
		maxAlive = 18,
		maxAlivePerExtraPlayer = 2,
		maxAliveCap = 24,
		spawnInterval = 1.6, -- seconds between spawns, early rounds
		minSpawnInterval = 0.45,
		-- Health: +healthPerRound each round up to round 9, then x healthGrowth per round.
		baseHealth = 150,
		healthPerRound = 100,
		healthGrowth = 1.1,
		-- Gaits, in studs per second (a soldier walks 18 and sprints 27). Rounds 1-2 walk; from
		-- round 3 a growing share speedwalks (all of them by round 5); from round 6 a growing
		-- share sprints (all of them by round 8).
		walkSpeed = 8,
		speedwalkSpeed = 15,
		sprintSpeed = 24,
		speedwalkFrom = 3,
		speedwalkAll = 5,
		sprintFrom = 6,
		sprintAll = 8,
		hitDamage = 55, -- every giant hit on a soldier (three hits down without Ironhide)
		bossHitDamage = 90,
		wardenHitDamage = 80,
		lurcherFromRound = 4, -- 4 m Lurchers mix in from here
		lurcherShare = 0.3,
		lurcherHealthMultiplier = 1.6,
		bossEvery = 8, -- a Ravager joins every 8th round
		bossHealthMultiplier = 14,
		bossHealthPerPlayer = 0.5, -- +50% per extra player
		wardenEvery = 30, -- the 50 m Warden joins every 30th round
		wardenHealth = 60000,
		wardenHealthPerPlayer = 0.5,
		dropChance = 0.025, -- chance a kill drops a power-up
		maxDropsPerRound = 4,
	}),

	-- Tonics (perks). `needsPower` dispensers stay dark until the Power is on.
	Tonics = table.freeze({
		Ironhide = table.freeze({
			displayName = "Ironhide Tonic",
			blurb = "Double health",
			price = 2500,
			needsPower = true,
			color = Color3.fromRGB(196, 58, 48),
		}),
		Quickhand = table.freeze({
			displayName = "Quickhand Tonic",
			blurb = "Reload twice as fast",
			price = 3000,
			needsPower = true,
			color = Color3.fromRGB(74, 170, 92),
		}),
		Hammerfall = table.freeze({
			displayName = "Hammerfall Tonic",
			blurb = "Fire faster and hit harder",
			price = 2000,
			needsPower = true,
			color = Color3.fromRGB(226, 160, 52),
		}),
		SecondWind = table.freeze({
			displayName = "Second Wind Tonic",
			blurb = "Revive faster. Alone: get back up by yourself",
			price = 1500,
			soloPrice = 500,
			needsPower = false,
			color = Color3.fromRGB(80, 150, 214),
		}),
		Fleetfoot = table.freeze({
			displayName = "Fleetfoot Tonic",
			blurb = "Sprint faster, slide farther",
			price = 2000,
			needsPower = true,
			color = Color3.fromRGB(230, 214, 120),
		}),
		Bellows = table.freeze({
			displayName = "Bellows Tonic",
			blurb = "More Steam for the Skyhook Rig, and it refills faster",
			price = 2000,
			needsPower = true,
			color = Color3.fromRGB(90, 230, 210),
		}),
	}),
	TonicOrder = table.freeze({ "Ironhide", "Quickhand", "Hammerfall", "SecondWind", "Fleetfoot", "Bellows" }),
	TonicEffects = table.freeze({
		ironhideHealth = 300,
		quickhandReload = 0.5,
		hammerfallFireRate = 0.75, -- fire interval multiplier
		hammerfallDamage = 1.35,
		fleetfootSpeed = 1.15,
		bellowsSteam = 1.6,
		secondWindReviveSeconds = 2,
	}),

	forgePrice = 5000,
	forgeSeconds = 4,
	forgeCollectSeconds = 15,
	forgedAmmoPrice = 4500, -- buying ammo off the wall for a forged gun
	fortuneCratePrice = 950,
	fortuneCrateSeconds = 4,
	fortuneCrateCollectSeconds = 12,
	-- What the Fortune Crate can hand out, with weights.
	FortunePool = table.freeze({
		{ id = "ThresherGun", weight = 3 },
		{ id = "TrenchSweeper", weight = 4 },
		{ id = "IronsideRifle", weight = 4 },
		{ id = "BulldogRevolver", weight = 4 },
		{ id = "DrumTrenchGun", weight = 4 },
		{ id = "HarrierCarbine", weight = 3 },
		{ id = "LeverCarbine", weight = 3 },
		{ id = "BlastPikes", weight = 3 },
	}),

	-- Power-ups dropped by giants. They float for dropLifetime seconds.
	dropLifetime = 26,
	PowerUps = table.freeze({
		FullMunitions = table.freeze({
			displayName = "Full Munitions",
			blurb = "All ammo refilled",
			color = Color3.fromRGB(120, 200, 90),
		}),
		Deathblow = table.freeze({
			displayName = "Deathblow",
			blurb = "Every hit kills",
			seconds = 30,
			color = Color3.fromRGB(230, 230, 230),
		}),
		DoublePay = table.freeze({
			displayName = "Double Pay",
			blurb = "Double points",
			seconds = 30,
			color = Color3.fromRGB(240, 200, 70),
		}),
		Firestorm = table.freeze({
			displayName = "Firestorm",
			blurb = "Every giant burns",
			points = 400,
			color = Color3.fromRGB(255, 120, 40),
		}),
		MasonsMark = table.freeze({
			displayName = "Mason's Mark",
			blurb = "Every barricade rebuilt",
			points = 200,
			color = Color3.fromRGB(170, 130, 90),
		}),
	}),
	PowerUpOrder = table.freeze({ "FullMunitions", "Deathblow", "DoublePay", "Firestorm", "MasonsMark" }),

	barricadePlanks = 5,
	plankTearSeconds = 1.3, -- how long a giant takes to rip off one plank
	plankRepairSeconds = 0.6,
})
