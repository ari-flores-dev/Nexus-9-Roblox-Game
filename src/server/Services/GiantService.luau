--!strict
-- GiantService: runs every Colossus on the field and applies hits to them.
--   Wild giants (PvP): during a battle MatchService turns them on (SetWild); the roster in
--   Config/Match decides which kinds rise on the current map, how many, when, and how soon a
--   fallen one is replaced. Maps without a `wild` section have none.
--   Horde giants (Last Bastion): the mode spawns them with Spawn and steers them itself.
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
local folder: Folder

-- Called when a horde giant's body is cleared (after it fell), so the mode can forget it.
GiantService.onRemoved = nil :: ((Colossus.Colossus) -> ())?

local function spawnWild(slot: Slot)
	local wild = world.map and world.map.wild
	if not wild then
		return
	end
	local spawn: CFrame
	local roamMin, roamMax = wild.roamMin, wild.roamMax
	if slot.wholeMap then
		spawn = wild.wardenEntry
		roamMin, roamMax = wild.wholeMin, wild.wholeMax
	else
		-- Rises a little off center so packs don't stack.
		local angle = rng:NextNumber() * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0, 10)
		spawn = wild.giantSpawn + offset
	end
	local giant = Colossus.new(slot.kind, spawn, folder, roamMin, roamMax)
	slot.giant = giant
	table.insert(giants, giant)
end

function GiantService:Init(services: { [string]: any })
	world = services.WorldService
	folder = Instance.new("Folder")
	folder.Name = "Colossi"
	folder.Parent = workspace
end

-- Removes every giant, wild or horde, right away.
function GiantService:ClearAll()
	for _, giant in giants do
		Colossus.destroy(giant)
	end
	table.clear(giants)
	table.clear(slots)
end

-- Turns wild Colossi on (each roster line starts after its firstAfter, plus `delaySeconds`)
-- or off (removes them all).
function GiantService:SetWild(on: boolean, delaySeconds: number?)
	wildEnabled = on and world.map ~= nil and world.map.wild ~= nil
	self:ClearAll()
	if not wildEnabled then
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

-- Spawns one giant for a mode to control (Last Bastion). The mode sets its brain and goal.
function GiantService:Spawn(
	kind: string,
	at: CFrame,
	roamMin: Vector3,
	roamMax: Vector3,
	options: Colossus.Options?
): Colossus.Colossus
	local giant = Colossus.new(kind, at, folder, roamMin, roamMax, options)
	table.insert(giants, giant)
	return giant
end

function GiantService:All(): { Colossus.Colossus }
	return giants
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
				local removed = GiantService.onRemoved
				if removed then
					removed(giant)
				end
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
				spawnWild(slot)
			end
		end
	end)
end

-- Returns the Colossus that `part` belongs to, if any.
function GiantService:FromPart(part: Instance): Colossus.Colossus?
	if not part:IsDescendantOf(folder) then
		return nil
	end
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
