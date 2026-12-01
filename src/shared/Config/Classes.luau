--!strict
-- The four infantry classes. Tuning values match the design doc; edit here, not in code.
local Types = require(script.Parent.Parent.Types)

local Classes: { [Types.ClassId]: Types.ClassDef } = {
	Fusilier = {
		id = "Fusilier",
		displayName = "Fusilier",
		role = "Frontline assault",
		startingWeapon = "LeverCarbine",
		abilities = { "FragGrenade", "SteamDash", "SmokeCanister" },
		steamCapacity = 100,
	},
	Grenadier = {
		id = "Grenadier",
		displayName = "Grenadier",
		role = "Heavy, anti-armor",
		startingWeapon = "DrumTrenchGun",
		abilities = { "SnareShell", "RivetedShield", "StickyCharge" },
		steamCapacity = 100,
	},
	FieldOfficer = {
		id = "FieldOfficer",
		displayName = "Field Officer",
		role = "Support, healing, buffs",
		startingWeapon = "ServiceRevolver",
		abilities = { "MedicFlare", "RallyBanner", "FastRevive" },
		steamCapacity = 100,
	},
	SkyhookRanger = {
		id = "SkyhookRanger",
		displayName = "Skyhook Ranger",
		role = "Recon, sniper, giant hunter",
		startingWeapon = "MarksmanRifle",
		abilities = { "SpotterScope", "TripwireMine", "DoubleHookDash" },
		steamCapacity = 150,
	},
}

return table.freeze(Classes)
