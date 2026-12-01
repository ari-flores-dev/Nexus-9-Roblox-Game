--!strict
-- Robux products. Asset ids are 0 until the products are created on the Creator Dashboard (step 4).
-- Rule: nothing here may change damage, health, speed, Steam or Battle Points.
return table.freeze({
	DeveloperProducts = table.freeze({
		XpBooster30 = { productId = 0, priceRobux = 49, boosterSeconds = 30 * 60, multiplier = 2 },
		XpBooster120 = { productId = 0, priceRobux = 149, boosterSeconds = 120 * 60, multiplier = 2 },
		SquadBooster = { productId = 0, priceRobux = 99, teamXpBonus = 0.25 },
		CogsSmall = { productId = 0, priceRobux = 80, cogs = 100 },
		CogsMedium = { productId = 0, priceRobux = 400, cogs = 550 },
		CogsLarge = { productId = 0, priceRobux = 1000, cogs = 1500 },
	}),
	GamePasses = table.freeze({
		WarChest = { gamePassId = 0, priceRobux = 399, scripBonus = 0.10, extraLoadoutSlots = 2 },
	}),
})
