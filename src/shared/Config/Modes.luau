--!strict
-- Game modes and maps: names for the vote screen, which maps each mode plays on, and the
-- tuning for each PvP mode. Breakthrough's own tuning lives in Config/Match; Last Bastion's in
-- Config/Bastion. Change numbers here, not in gameplay code.
return table.freeze({
	-- The mode and map of the first match after the server starts. Later matches are voted on.
	First = table.freeze({ mode = "Bastion", map = "Emberwall" }),
	-- Seconds the vote stays open (it closes early once every player has voted).
	voteSeconds = 15,
	-- How many choices the vote offers (one is always Last Bastion when it has a map).
	voteChoices = 4,

	Order = table.freeze({ "Breakthrough", "Payload", "KingOfTheHill", "TeamDeathmatch", "Bastion" }),
	Modes = table.freeze({
		Breakthrough = table.freeze({
			displayName = "Breakthrough",
			blurb = "Attackers take objectives phase by phase; defenders hold the line.",
			symmetric = false,
			maps = table.freeze({ "RailYards" }),
		}),
		Payload = table.freeze({
			displayName = "Payload",
			blurb = "Escort the Boiler Wagon down the line, checkpoint by checkpoint.",
			symmetric = false,
			maps = table.freeze({ "RailYards", "Stonegate" }),
		}),
		KingOfTheHill = table.freeze({
			displayName = "King of the Hill",
			blurb = "Hold the hill alone to score. The hill moves every so often.",
			symmetric = true,
			maps = table.freeze({ "RailYards", "Stonegate" }),
		}),
		TeamDeathmatch = table.freeze({
			displayName = "Team Deathmatch",
			blurb = "First team to the kill target wins.",
			symmetric = true,
			maps = table.freeze({ "RailYards", "Stonegate" }),
		}),
		Bastion = table.freeze({
			displayName = "Last Bastion",
			blurb = "Co-op survival against endless waves of giants. Earn points, open the town, light the Power.",
			symmetric = true,
			pve = true,
			maps = table.freeze({ "Emberwall" }),
		}),
	}),

	Maps = table.freeze({
		RailYards = table.freeze({
			displayName = "Rail Yards",
			blurb = "Freight sheds, cranes and the clock tower of Nexus 9.",
		}),
		Stonegate = table.freeze({
			displayName = "Stonegate Garrison",
			blurb = "A garrison city crowded against the inner gate of a great wall.",
		}),
		Emberwall = table.freeze({
			displayName = "Emberwall",
			blurb = "A walled frontier town on the edge of the wilds.",
		}),
	}),

	Payload = table.freeze({
		startSeconds = 240, -- attackers' clock
		bonusSecondsPerCheckpoint = 150,
		pushRadius = 14, -- studs from the wagon that count as escorting it
		speed = 4.2, -- studs per second with one attacker
		extraAttackerSpeed = 0.2, -- each extra attacker adds 20%, up to maxSpeedMultiplier
		maxSpeedMultiplier = 1.6,
		rollbackAfterSeconds = 12, -- with no attackers near it this long, it rolls back
		rollbackSpeed = 1.6,
	}),

	KingOfTheHill = table.freeze({
		matchSeconds = 600,
		scoreToWin = 150,
		pointsPerSecond = 1,
		hillRadius = 18,
		hillHeight = 26,
		hillSeconds = 70, -- the hill moves this often
		hillWarningSeconds = 10,
	}),

	TeamDeathmatch = table.freeze({
		matchSeconds = 600,
		killsToWin = 75,
	}),
})
