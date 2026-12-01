--!strict
-- Pure damage math shared by client (for previews) and server (for real damage).
local Combat = require(script.Parent.Config.Combat)

local CombatMath = {}

export type Zone = "Core" | "Limb" | "Body"
export type DamageKind = "Bullet" | "Lance"

-- Bullet damage after range falloff and the headshot bonus.
function CombatMath.bulletDamage(weaponId: string, distance: number, isHead: boolean): number
	local weapon = (Combat.Weapons :: any)[weaponId]
	assert(weapon, `Unknown weapon "{weaponId}"`)
	local t = math.clamp((distance - weapon.falloffStart) / (weapon.falloffEnd - weapon.falloffStart), 0, 1)
	local damage = weapon.damage + (weapon.minDamage - weapon.damage) * t
	if isHead then
		damage *= weapon.headMultiplier
	end
	return math.floor(damage + 0.5)
end

-- The Rivet Lance hits harder the faster you are moving.
function CombatMath.lanceMultiplier(speed: number): number
	local lance = Combat.Lance
	local t = math.clamp((speed - lance.bonusStartSpeed) / lance.bonusSpeedRange, 0, 1)
	return 1 + t * (lance.maxSpeedMultiplier - 1)
end

-- Damage a Colossus takes from a hit on the given zone.
function CombatMath.colossusDamage(base: number, kind: DamageKind, zone: Zone): number
	local tuning = Combat.Colossus
	local multiplier
	if zone == "Core" then
		multiplier = if kind == "Lance" then tuning.coreLanceMultiplier else tuning.coreBulletMultiplier
	else
		multiplier = if kind == "Lance" then tuning.bodyLanceMultiplier else tuning.bodyBulletMultiplier
	end
	return math.floor(base * multiplier + 0.5)
end

return CombatMath
