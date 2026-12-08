--!strict
-- GiantService: runs the wild Colossus in the freight lot and applies hits to it. During a
-- match, MatchService decides when one rises from the Aether Well (SetWild); after it falls,
-- another rises once the respawn delay has passed. Player Vessels come in a later increment.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Colossus = require(script.Parent.Parent.Giants.Colossus)

local GiantService = {}

local giants: { Colossus.Colossus } = {}
local world: any
local wildEnabled = false
local nextWildAt: number? = nil -- os.clock() time when the next wild Colossus rises

local function spawnColossus()
	local arena = world.arena
	table.insert(giants, Colossus.new(arena.giantSpawn, workspace, arena.roamMin, arena.roamMax))
end

function GiantService:Init(services: { [string]: any })
	world = services.WorldService
end

-- Turns wild Colossi on (the first rises after `delaySeconds`) or off (removes them all).
function GiantService:SetWild(on: boolean, delaySeconds: number?)
	wildEnabled = on
	if on then
		nextWildAt = os.clock() + (delaySeconds or 0)
	else
		nextWildAt = nil
		for _, giant in giants do
			Colossus.destroy(giant)
		end
		table.clear(giants)
	end
end

function GiantService:Start()
	RunService.Heartbeat:Connect(function(dt: number)
		for i = #giants, 1, -1 do
			local giant = giants[i]
			Colossus.step(giant, dt)
			-- Leave the fallen body up for a while, then clear it.
			if giant.dead and giant.deadTime >= Combat.Colossus.respawnSeconds then
				Colossus.destroy(giant)
				table.remove(giants, i)
				if wildEnabled then
					local wait =
						math.max(0, Match.WildColossus.respawnSeconds - Combat.Colossus.respawnSeconds)
					nextWildAt = os.clock() + wait
				end
			end
		end
		if wildEnabled and nextWildAt and os.clock() >= nextWildAt and #giants == 0 then
			nextWildAt = nil
			spawnColossus()
		end
	end)
end

-- Returns the Colossus that `part` belongs to, if any.
function GiantService:FromPart(part: Instance): Colossus.Colossus?
	for _, giant in giants do
		if part:IsDescendantOf(giant.rig.model) then
			return giant
		end
	end
	return nil
end

-- The nearest living Colossus within `range` of `position`, with its Boiler Core part.
function GiantService:Nearest(position: Vector3, range: number): (Model?, BasePart?)
	local best: Colossus.Colossus? = nil
	local bestDistance = range
	for _, giant in giants do
		if not giant.dead then
			local distance = (giant.rig.root.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = giant, distance
			end
		end
	end
	if best then
		return best.rig.model, best.rig.core
	end
	return nil, nil
end

function GiantService:Damage(
	giant: Colossus.Colossus,
	part: BasePart,
	base: number,
	kind: CombatMath.DamageKind
): Colossus.DamageResult?
	return Colossus.damage(giant, part, base, kind)
end

return GiantService
