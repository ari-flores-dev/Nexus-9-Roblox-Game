--!strict
-- Frontline: the Breakthrough layout on the Rail Yards map. Builds the objective props
-- (Signal Box, Freight Office, two Aether Pumps, the Grand Boiler), each with a capture ring
-- and a pennant that fills in the attackers' color, plus the cover at each team's spawns.
--
-- The Dominion attack from the south trenches (+Z) toward the clock tower in the north (-Z).
-- Each phase moves both teams' spawns forward.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Arena = require(script.Parent.Arena)
local Build = require(script.Parent.Build)

local Frontline = {}

local M = Enum.Material

export type Objective = {
	id: string, -- "A" to "E"
	name: string,
	position: Vector3, -- center of the capture ring, on the ground
	model: Model,
	ring: BasePart,
	pennant: BasePart,
}

export type SpawnArea = { center: CFrame, halfSize: Vector2 }

export type Phase = {
	name: string,
	verb: string, -- what attackers are doing on the objectives ("Capturing")
	objectives: { Objective },
	spawns: { [string]: SpawnArea }, -- faction id -> where that team spawns this phase
}

export type Layout = { phases: { Phase } }

local function area(x: number, z: number, faceNorth: boolean, halfX: number, halfZ: number): SpawnArea
	local yaw = if faceNorth then 0 else math.pi
	return { center = CFrame.new(x, 3, z) * CFrame.Angles(0, yaw, 0), halfSize = Vector2.new(halfX, halfZ) }
end

-- A flag pole with a pennant and a flat ring on the ground that marks the capture radius.
local function marker(model: Model, position: Vector3, poleOffset: Vector3): (BasePart, BasePart)
	local radius = Match.Breakthrough.captureRadius
	local ring = Build.cylinder(
		model,
		0.2,
		radius * 2,
		CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Parchment,
		M.Neon,
		{ Name = "CaptureRing", CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 0.82 }
	)
	local base = position + poleOffset
	Build.column(model, 22, 0.5, base + Vector3.new(0, 11, 0), Palette.Brass, M.Metal)
	Build.ball(model, 1.2, CFrame.new(base + Vector3.new(0, 22.4, 0)), Palette.Brass, M.Metal)
	local pennant = Build.part(
		model,
		Vector3.new(0.2, 5, 8),
		CFrame.new(base + Vector3.new(0, 18.5, 4.2)),
		Palette.Concord,
		M.Fabric,
		{ Name = "Pennant", CanCollide = false, CanQuery = false }
	)
	return ring, pennant
end

-- A: a brick signal cabin on a raised plinth, with a lever frame and a semaphore mast.
local function signalBox(parent: Instance, position: Vector3): Model
	local model = Build.model("SignalBox", parent)
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(position + Vector3.new(x, y, z))
	end
	Build.part(model, Vector3.new(18, 6, 12), at(-14, 3, 0), Palette.Brick, M.Brick)
	Build.part(model, Vector3.new(16, 9, 10), at(-14, 10.5, 0), Palette.Wood, M.WoodPlanks)
	Build.part(model, Vector3.new(16.4, 4, 0.4), at(-14, 11, 5.1), Palette.Soot, M.Glass)
	Build.part(model, Vector3.new(19, 1, 13), at(-14, 15.5, 0), Palette.Iron, M.CorrodedMetal)
	-- Steps up the side so it is a fighting position, not just a box.
	for i = 0, 4 do
		Build.part(model, Vector3.new(4, 1.2, 2), at(-3, 0.6 + i * 1.2, -5 + i * 2), Palette.Stone, M.Slate)
	end
	Build.column(model, 26, 0.8, position + Vector3.new(12, 13, -8), Palette.Iron, M.Metal)
	Build.part(model, Vector3.new(0.4, 1.2, 6), at(12, 24, -5), Palette.Dominion, M.SmoothPlastic)
	-- Low sandbag cover around the ring.
	for _, offset in { Vector3.new(6, 0, 10), Vector3.new(-8, 0, 12), Vector3.new(10, 0, -12) } do
		Build.part(model, Vector3.new(8, 3, 2), at(offset.X, 1.5, offset.Z), Palette.Canvas, M.Fabric)
	end
	return model
end

-- B: a two-storey freight office with a loading dock and stacked crates.
local function freightOffice(parent: Instance, position: Vector3): Model
	local model = Build.model("FreightOffice", parent)
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(position + Vector3.new(x, y, z))
	end
	Build.part(model, Vector3.new(20, 18, 14), at(16, 9, 2), Palette.Stone, M.Brick)
	Build.part(model, Vector3.new(21, 1.2, 15), at(16, 18.6, 2), Palette.Soot, M.Asphalt)
	Build.part(model, Vector3.new(0.4, 5, 10), at(5.8, 12, 2), Palette.Soot, M.Glass)
	Build.part(model, Vector3.new(10, 3, 16), at(1, 1.5, 2), Palette.Wood, M.WoodPlanks) -- loading dock
	for _, spot in { Vector3.new(-9, 0, 8), Vector3.new(-6, 0, -9), Vector3.new(-12, 0, -4) } do
		Build.part(model, Vector3.new(4, 4, 4), at(spot.X, 2, spot.Z), Palette.Wood, M.WoodPlanks)
		Build.part(
			model,
			Vector3.new(3.6, 3.6, 3.6),
			at(spot.X + 0.3, 5.8, spot.Z),
			Palette.Wood,
			M.WoodPlanks
		)
	end
	return model
end

-- C and D: a brass Aether pump. Pistons, a flywheel and a glowing feed pipe.
local function aetherPump(parent: Instance, position: Vector3, side: number): Model
	local model = Build.model("AetherPump", parent)
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(position + Vector3.new(x * side, y, z))
	end
	Build.part(model, Vector3.new(16, 2, 12), at(-12, 1, 0), Palette.Concrete, M.Concrete)
	Build.column(model, 14, 8, position + Vector3.new(-14 * side, 9, 0), Palette.Brass, M.Metal)
	Build.column(model, 1.6, 9, position + Vector3.new(-14 * side, 16.6, 0), Palette.DarkBrass, M.Metal)
	for _, z in { -3, 3 } do
		Build.column(model, 10, 1.4, position + Vector3.new(-8.5 * side, 7, z), Palette.Iron, M.Metal)
	end
	Build.cylinder(model, 1.2, 10, at(-8, 9, 0) * CFrame.Angles(0, math.pi / 2, 0), Palette.Iron, M.Metal)
	local pipe = Build.cylinder(
		model,
		22,
		1.8,
		at(-14, 2.2, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(0, 0, 0),
		Palette.Aether,
		M.Neon
	)
	Build.light(pipe, Palette.Aether, 18, 1.2)
	-- A riveted iron wall to fight around.
	Build.part(model, Vector3.new(2, 6, 14), at(9, 3, 6), Palette.Iron, M.CorrodedMetal)
	return model
end

-- E: the Grand Boiler, a huge riveted boiler with a furnace mouth and its own stack.
local function grandBoiler(parent: Instance, position: Vector3): Model
	local model = Build.model("GrandBoiler", parent)
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(position + Vector3.new(x, y, z))
	end
	local body = Build.cylinder(model, 34, 18, at(0, 11, -18), Palette.Iron, M.CorrodedMetal)
	for x = -14, 14, 7 do
		Build.cylinder(model, 1, 18.6, at(x, 11, -18), Palette.Brass, M.Metal)
	end
	for _, x in { -12, 12 } do
		Build.part(model, Vector3.new(4, 4, 14), at(x, 2, -18), Palette.Stone, M.Slate)
	end
	local furnace = Build.part(model, Vector3.new(8, 6, 1), at(0, 7, -8.6), Palette.Glow, M.Neon)
	Build.light(furnace, Palette.Glow, 28, 2.5)
	Build.column(model, 30, 5, position + Vector3.new(8, 32, -18), Palette.Brick, M.Brick)
	local cap = Build.column(model, 2, 6.4, position + Vector3.new(8, 47.5, -18), Palette.Soot, M.Metal)
	local top = Instance.new("Attachment")
	top.CFrame = CFrame.new(1, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
	top.Parent = cap
	Build.smoke(top, Color3.fromRGB(70, 62, 58), 8, 12)
	-- Gauges and valves along the front.
	for _, x in { -9, 9 } do
		local gauge = Build.cylinder(
			model,
			0.4,
			2.4,
			at(x, 12, -8.9) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Parchment,
			M.SmoothPlastic
		)
		gauge.Name = "Gauge"
	end
	-- Coal bunkers as cover in front of it.
	for _, x in { -14, 14 } do
		Build.part(model, Vector3.new(8, 4, 5), at(x, 2, 6), Palette.Soot, M.Slate)
	end
	body.Name = "BoilerBody"
	return model
end

-- Sandbag walls and a supply crate at each spawn so it is not bare ground.
local function spawnCover(parent: Instance, center: Vector3, faceNorth: boolean)
	local model = Build.model("SpawnCover", parent)
	local ahead = if faceNorth then -1 else 1
	Arena.supplyCrate(model, CFrame.new(center + Vector3.new(22, 0, ahead * 10)))
	for _, x in { -30, -10, 10, 30 } do
		local wall = center + Vector3.new(x, 0, ahead * 18)
		for row = 0, 2 do
			Build.part(
				model,
				Vector3.new(12, 1.1, 2),
				CFrame.new(wall + Vector3.new((row % 2) * 1.5, 0.6 + row * 1.1, 0)),
				Palette.Canvas,
				M.Fabric
			)
		end
	end
	return model
end

function Frontline.build(parent: Instance, withSpawnCover: boolean?): Layout
	local folder = Build.model("Frontline", parent)

	local function objective(
		id: string,
		name: string,
		position: Vector3,
		model: Model,
		pole: Vector3
	): Objective
		model.Name = `Objective_{id}`
		local ring, pennant = marker(model, position, pole)
		return { id = id, name = name, position = position, model = model, ring = ring, pennant = pennant }
	end

	local a = Vector3.new(-55, 0, 150)
	local b = Vector3.new(58, 0, 160)
	local c = Vector3.new(-72, 0, -62)
	local d = Vector3.new(72, 0, -62)
	local e = Vector3.new(0, 0, -200)

	local phase1 = {
		objective("A", "Signal Box", a, signalBox(folder, a), Vector3.new(6, 0, -3)),
		objective("B", "Freight Office", b, freightOffice(folder, b), Vector3.new(-4, 0, -6)),
	}
	local phase2 = {
		objective("C", "West Aether Pump", c, aetherPump(folder, c, 1), Vector3.new(8, 0, -6)),
		objective("D", "East Aether Pump", d, aetherPump(folder, d, -1), Vector3.new(-8, 0, -6)),
	}
	local phase3 = {
		objective("E", "Grand Boiler", e, grandBoiler(folder, e), Vector3.new(14, 0, 4)),
	}

	local attackers = Match.Attackers
	local defenders = Match.Defenders
	local phases: { Phase } = {
		{
			name = "Seize the Rail Yard",
			verb = "Seizing",
			objectives = phase1,
			spawns = {
				[attackers] = area(0, 300, true, 45, 12),
				[defenders] = area(0, 10, false, 50, 10),
			},
		},
		{
			name = "Sabotage the Aether Pumps",
			verb = "Sabotaging",
			objectives = phase2,
			spawns = {
				[attackers] = area(0, 115, true, 50, 10),
				[defenders] = area(0, -175, false, 55, 10),
			},
		},
		{
			name = "Plant charges on the Grand Boiler",
			verb = "Planting charges",
			objectives = phase3,
			spawns = {
				[attackers] = area(0, -85, true, 60, 10),
				[defenders] = area(0, -325, false, 50, 12),
			},
		},
	}

	-- Cover at every spawn, facing the fight (only in Breakthrough; it would block other
	-- modes' routes).
	if withSpawnCover ~= false then
		for _, phase in phases do
			for team, spawn in phase.spawns do
				spawnCover(folder, spawn.center.Position - Vector3.new(0, 3, 0), team == attackers)
			end
		end
	end

	return { phases = phases }
end

-- Hides every capture ring (modes other than Breakthrough keep the props as scenery).
function Frontline.hideRings(layout: Layout)
	for _, phase in layout.phases do
		for _, objective in phase.objectives do
			objective.ring.Transparency = 1
		end
	end
end

-- A random spot inside a spawn area.
function Frontline.spawnPoint(spawn: SpawnArea, rng: Random): CFrame
	local x = rng:NextNumber(-spawn.halfSize.X, spawn.halfSize.X)
	local z = rng:NextNumber(-spawn.halfSize.Y, spawn.halfSize.Y)
	return spawn.center * CFrame.new(x, 0, z)
end

return Frontline
