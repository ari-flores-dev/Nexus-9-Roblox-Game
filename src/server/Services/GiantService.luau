-- GiantService: runs the wild Colossi and applies hits to them. During a battle MatchService
-- turns them on (SetWild); the roster in Config/Match decides which kinds rise from the Aether
-- Well, how many, when, and how soon a fallen one is replaced. Player Vessels come later.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Colossus = require(script.Parent.Parent.Giants.Colossus)

local GiantService = {}

-- One roster place: a kind that should be on the field, and when it may next rise.
type Slot = { kind: string, wholeMap: boolean, giant: Colossus.Colossus?, nextAt: number }

local giants: { Colossus.Colossus } = {}
local slots: { Slot } = {}
local world: any
local wildEnabled = false
local rng = Random.new()

-- The 50 m Warden walks the whole map; everything else stays around the freight lot.
local WHOLE_MAP_MIN = Vector3.new(-260, 0.4, -330)
local WHOLE_MAP_MAX = Vector3.new(260, 0.4, 320)

local function spawnColossus(slot: Slot)
	local arena = world.arena
	local spawn: CFrame
	local roamMin, roamMax = arena.roamMin, arena.roamMax
	if slot.wholeMap then
		-- Wades in from beyond the east sheds.
		spawn = CFrame.new(330, 0.4, -120) * CFrame.Angles(0, math.pi / 2, 0)
		roamMin, roamMax = WHOLE_MAP_MIN, WHOLE_MAP_MAX
	else
		-- Climbs out of the Aether Well, a little off center so packs don't stack.
		local angle = rng:NextNumber() * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0, 10)
		spawn = arena.giantSpawn + offset
	end
	local giant = Colossus.new(slot.kind, spawn, workspace, roamMin, roamMax)
	slot.giant = giant
	table.insert(giants, giant)
end

function GiantService:Init(services: { [string]: any })
	world = services.WorldService
end

-- Turns wild Colossi on (each roster line starts after its firstAfter, plus `delaySeconds`)
-- or off (removes them all).
function GiantService:SetWild(on: boolean, delaySeconds: number?)
	wildEnabled = on
	for _, giant in giants do
		Colossus.destroy(giant)
	end
	table.clear(giants)
	table.clear(slots)
	if not on then
		return
	end
	local now = os.clock()
	for _, line in Match.WildColossus.roster do
		for i = 1, line.count do
			table.insert(slots, {
				kind = line.kind,
				wholeMap = line.wholeMap == true,
				giant = nil,
				-- Packs trickle in a few seconds apart.
				nextAt = now + (delaySeconds or 0) + line.firstAfter + (i - 1) * 6,
			})
		end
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
			end
		end
		if not wildEnabled then
			return
		end
		local now = os.clock()
		for _, slot in slots do
			local giant = slot.giant
			if giant and giant.dead then
				-- It fell: schedule the replacement.
				slot.giant = nil
				local line
				for _, entry in Match.WildColossus.roster do
					if entry.kind == slot.kind then
						line = entry
					end
				end
				slot.nextAt = now + (if line then line.respawn else 120)
			elseif not giant and now >= slot.nextAt then
				spawnColossus(slot)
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
