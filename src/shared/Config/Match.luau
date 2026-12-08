--!strict
-- Match layer tuning: teams, Breakthrough timers, capture speeds, respawns and bots.
-- Change numbers here, not in gameplay code. Objective and spawn positions live in
-- src/server/World/Frontline.luau, next to the props they belong to.
return table.freeze({
	Factions = table.freeze({
		BrassConcord = table.freeze({
			id = "BrassConcord",
			displayName = "Brass Concord",
			shortName = "Concord",
			teamColor = "Gold", -- Roblox BrickColor name for the Team object
		}),
		IronDominion = table.freeze({
			id = "IronDominion",
			displayName = "Iron Dominion",
			shortName = "Dominion",
			teamColor = "Crimson",
		}),
	}),
	-- Breakthrough: the Dominion attack, the Concord defend Nexus 9.
	Attackers = "IronDominion",
	Defenders = "BrassConcord",

	teamSize = 12, -- per team; bots fill the empty slots
	fillWithBots = true,

	preMatchSeconds = 12, -- pick a class while the countdown runs
	postMatchSeconds = 15, -- results screen, then a new match starts
	respawnSeconds = 6,
	spawnProtectionSeconds = 2.5,

	Breakthrough = table.freeze({
		startSeconds = 300, -- attackers' clock at the start
		bonusSecondsPerPhase = 210, -- added each time the attackers finish a phase
		captureRadius = 16, -- studs from the objective's center, flat distance
		captureHeight = 24, -- how far above or below the objective still counts
		-- Seconds for one attacker to finish an objective alone. More attackers go faster.
		phaseCaptureSeconds = table.freeze({ 20, 26, 34 }),
		extraAttackerSpeed = 0.25, -- each extra attacker adds 25% speed, up to maxSpeedMultiplier
		maxSpeedMultiplier = 2,
		defenderDrainMultiplier = 0.6, -- defenders alone on it undo progress at this fraction
		defendRadius = 40, -- a kill this close to an active objective earns ObjectiveDefend
	}),

	-- Wild Colossi are neutral threats that both teams can farm for Battle Points. Each roster
	-- line keeps `count` of that kind on the field: the first rises `firstAfter` seconds into
	-- the battle, and each one that falls is replaced `respawn` seconds later. Small kinds come
	-- in packs; the 50 m Warden is a late-match event that walks the whole map.
	WildColossus = table.freeze({
		roster = table.freeze({
			table.freeze({ kind = "Gnasher", count = 3, firstAfter = 35, respawn = 40 }),
			table.freeze({ kind = "Lurcher", count = 2, firstAfter = 50, respawn = 50 }),
			table.freeze({ kind = "Stalker", count = 1, firstAfter = 75, respawn = 90 }),
			table.freeze({ kind = "Brawler", count = 1, firstAfter = 110, respawn = 100 }),
			table.freeze({ kind = "Colossus", count = 1, firstAfter = 150, respawn = 120 }),
			table.freeze({ kind = "Ironback", count = 1, firstAfter = 200, respawn = 140 }),
			table.freeze({ kind = "Behemoth", count = 1, firstAfter = 260, respawn = 160 }),
			table.freeze({ kind = "Warden", count = 1, firstAfter = 360, respawn = 240, wholeMap = true }),
		}),
	}),

	assistWindowSeconds = 10, -- damage this recent earns an Assist when someone else gets the kill

	-- Field Officers slowly heal teammates near them (their passive until abilities land).
	officerAura = table.freeze({ radius = 22, healPerSecond = 8 }),

	Bots = table.freeze({
		thinkSeconds = 0.2,
		sightRange = 170,
		reactionSeconds = 0.45, -- delay before a bot fires at someone it just spotted
		aimErrorDegrees = 2.6, -- plus more at long range
		fireIntervalMultiplier = 1.5, -- bots fire a bit slower than players can
		repathSeconds = 5,
		-- Chance a bot of each class flies with the Skyhook Rig.
		rigChance = table.freeze({ SkyhookRanger = 1, Fusilier = 0.65, FieldOfficer = 0.4, Grenadier = 0.3 }),
		names = table.freeze({
			BrassConcord = table.freeze({
				"Pvt. Abernathy",
				"Cpl. Lindqvist",
				"Pvt. Osei",
				"Sgt. Marlowe",
				"Pvt. Dubois",
				"Pvt. Kowal",
				"Cpl. Haddad",
				"Pvt. Ferreira",
				"Pvt. Nakamura",
				"Sgt. Whitcombe",
				"Pvt. Brennan",
				"Pvt. Castellanos",
			}),
			IronDominion = table.freeze({
				"Gfr. Albrecht",
				"Uffz. Varga",
				"Gfr. Rautio",
				"Fw. Steinmetz",
				"Gfr. Novak",
				"Gfr. Halvorsen",
				"Uffz. Petrescu",
				"Gfr. Lindgren",
				"Gfr. Moravec",
				"Fw. Ostrander",
				"Gfr. Brandt",
				"Gfr. Szabo",
			}),
		}),
	}),
})
