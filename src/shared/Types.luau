--!strict
-- Shared type definitions used by client and server.

export type ClassId = "Fusilier" | "Grenadier" | "FieldOfficer" | "SkyhookRanger"
export type FactionId = "BrassConcord" | "IronDominion"
export type StreakId = "FlamethrowerTrooper" | "LandshipTank" | "Vessel" | "Zeppelin" | "Hero"

export type ClassDef = {
	id: ClassId,
	displayName: string,
	role: string,
	passive: string,
	startingWeapon: string,
	loadout: { string }, -- slots 1 to 4
	abilities: { string },
	steamCapacity: number,
	hookRange: number,
	pikeReserve: number?,
}

export type StreakDef = {
	id: StreakId,
	displayName: string,
	cost: number,
	teamLimit: number,
	durationSeconds: number?,
	health: number,
}

return nil
