--!strict
-- The four infantry classes. Tuning values match the design doc; edit here, not in code.
-- Every loadout has four slots: 1 primary, 2 sidearm, 3 Blast Pikes, 4 Rig Sabres.
-- Abilities are listed for later; until they land each class has a passive (see `passive`).
local Types = require(script.Parent.Parent.Types)

local Classes: { [Types.ClassId]: Types.ClassDef } = {
	Fusilier = {
		id = "Fusilier",
		displayName = "Fusilier",
		role = "Frontline assault",
		passive = "Fast-firing Lever Carbine",
		startingWeapon = "LeverCarbine",
		loadout = { "LeverCarbine", "KestrelPistol", "BlastPikes", "RigSabres" },
		abilities = { "FragGrenade", "SteamDash", "SmokeCanister" },
		steamCapacity = 100,
		hookRange = 60,
	},
	Grenadier = {
		id = "Grenadier",
		displayName = "Grenadier",
		role = "Heavy, anti-armor",
		passive = "Carries 10 spare Blast Pikes",
		startingWeapon = "DrumTrenchGun",
		loadout = { "DrumTrenchGun", "KestrelPistol", "BlastPikes", "RigSabres" },
		abilities = { "SnareShell", "RivetedShield", "StickyCharge" },
		steamCapacity = 100,
		hookRange = 60,
		pikeReserve = 10,
	},
	FieldOfficer = {
		id = "FieldOfficer",
		displayName = "Field Officer",
		role = "Support, healing, buffs",
		passive = "Heals teammates nearby",
		startingWeapon = "LeverCarbine",
		loadout = { "LeverCarbine", "KestrelPistol", "BlastPikes", "RigSabres" },
		abilities = { "MedicFlare", "RallyBanner", "FastRevive" },
		steamCapacity = 100,
		hookRange = 60,
	},
	SkyhookRanger = {
		id = "SkyhookRanger",
		displayName = "Skyhook Ranger",
		role = "Recon, sniper, giant hunter",
		passive = "150 Steam and longer hooks",
		startingWeapon = "HarrierCarbine",
		loadout = { "HarrierCarbine", "KestrelPistol", "BlastPikes", "RigSabres" },
		abilities = { "SpotterScope", "TripwireMine", "DoubleHookDash" },
		steamCapacity = 150,
		hookRange = 80,
	},
}

return table.freeze({
	Order = table.freeze({ "Fusilier", "Grenadier", "FieldOfficer", "SkyhookRanger" }),
	Default = "Fusilier",
	ById = table.freeze(Classes),
})
