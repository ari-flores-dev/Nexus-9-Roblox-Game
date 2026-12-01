--!strict
-- GiantService: runs the AI Colossus in the freight lot, applies hits to it, and respawns it
-- from the Aether Well after it falls. Player Vessel transformations come in step 3.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Colossus = require(script.Parent.Parent.Giants.Colossus)

local GiantService = {}

local giants: { Colossus.Colossus } = {}
local world: any

local function spawnColossus()
	local arena = world.arena
	table.insert(giants, Colossus.new(arena.giantSpawn, workspace, arena.roamMin, arena.roamMax))
end

function GiantService:Init(services: { [string]: any })
	world = services.WorldService
end

function GiantService:Start()
	spawnColossus()
	RunService.Heartbeat:Connect(function(dt: number)
		for i = #giants, 1, -1 do
			local giant = giants[i]
			Colossus.step(giant, dt)
			if giant.dead and giant.deadTime >= Combat.Colossus.respawnSeconds then
				Colossus.destroy(giant)
				table.remove(giants, i)
				spawnColossus()
			end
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

function GiantService:Damage(
	giant: Colossus.Colossus,
	part: BasePart,
	base: number,
	kind: CombatMath.DamageKind
): Colossus.DamageResult?
	return Colossus.damage(giant, part, base, kind)
end

return GiantService
