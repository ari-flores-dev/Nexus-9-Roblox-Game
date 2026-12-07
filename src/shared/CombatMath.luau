--!strict
-- Pure damage math shared by client (for previews) and server (for real damage).
local Combat = require(script.Parent.Config.Combat)

local CombatMath = {}

export type Zone = "Core" | "Limb" | "Body"
export type DamageKind = "Bullet" | "Blade" | "Blast"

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

-- The Rig Sabres hit harder the faster you are moving.
function CombatMath.bladeMultiplier(speed: number): number
	local blade = Combat.Blade
	local t = math.clamp((speed - blade.bonusStartSpeed) / blade.bonusSpeedRange, 0, 1)
	return 1 + t * (blade.maxSpeedMultiplier - 1)
end

-- Damage a Colossus takes from a hit on the given zone.
function CombatMath.colossusDamage(base: number, kind: DamageKind, zone: Zone): number
	local tuning = Combat.Colossus
	local core = zone == "Core"
	local multiplier = if kind == "Blade"
		then (if core then tuning.coreBladeMultiplier else tuning.bodyBladeMultiplier)
		elseif kind == "Blast" then (if core
			then tuning.coreBlastMultiplier
			else tuning.bodyBlastMultiplier)
		else (if core then tuning.coreBulletMultiplier else tuning.bodyBulletMultiplier)
	return math.floor(base * multiplier + 0.5)
end

return CombatMath
