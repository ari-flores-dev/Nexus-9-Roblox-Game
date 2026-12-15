--!strict
-- Stonegate Garrison: a garrison city crowded against the inner gate of a great wall.
-- North (-Z) is the wall: 130 studs of stone with a sealed gate between two gatehouse towers,
-- cannons on the walkway, and every face hookable. The Brass Concord hold the gate court; the
-- Iron Dominion come up from the ruined outer gatehouse in the south. Between them: the main
-- avenue, a fountain plaza, a canal with three bridges, a bell tower, the barracks and rows of
-- half-timbered houses to run across with the Skyhook Rig.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Arena = require(script.Parent.Parent.World.Arena)

local M = Enum.Material
local WALL_Z = -270
local WALL_HEIGHT = 130
local CANAL_Z1, CANAL_Z2 = 110, 124

type SpawnArea = { center: CFrame, halfSize: Vector2 }

local function area(x: number, z: number, faceNorth: boolean, halfX: number, halfZ: number): SpawnArea
	local yaw = if faceNorth then 0 else math.pi
	return { center = CFrame.new(x, 3, z) * CFrame.Angles(0, yaw, 0), halfSize = Vector2.new(halfX, halfZ) }
end

local function greatWall(model: Model)
	-- Two long sections with the gatehouse between them.
	Props.curtainWall(
		model,
		Vector3.new(-320, 0, WALL_Z),
		Vector3.new(-34, 0, WALL_Z),
		WALL_HEIGHT,
		40,
		Vector3.new(0, 0, -1)
	)
	Props.curtainWall(
		model,
		Vector3.new(34, 0, WALL_Z),
		Vector3.new(320, 0, WALL_Z),
		WALL_HEIGHT,
		40,
		Vector3.new(0, 0, -1)
	)
	-- Gatehouse: two towers and the sealed gate (an iron portcullis over stone).
	for _, x in { -46, 46 } do
		Build.part(
			model,
			Vector3.new(26, WALL_HEIGHT + 30, 50),
			CFrame.new(x, (WALL_HEIGHT + 30) / 2, WALL_Z),
			Palette.WallStone,
			M.Cobblestone
		)
		for i = 0, 3 do
			Build.part(
				model,
				Vector3.new(5, 6, 5),
				CFrame.new(x - 9 + i * 6, WALL_HEIGHT + 33, WALL_Z - 22),
				Palette.WallStone,
				M.Cobblestone
			)
		end
		Props.banner(
			model,
			CFrame.new(x, WALL_HEIGHT + 10, WALL_Z + 25.4) * CFrame.Angles(0, math.pi, 0),
			Palette.Concord,
			34
		)
	end
	Build.part(
		model,
		Vector3.new(68, WALL_HEIGHT - 60, 40),
		CFrame.new(0, 60 + (WALL_HEIGHT - 60) / 2, WALL_Z),
		Palette.WallStone,
		M.Cobblestone
	)
	Build.part(model, Vector3.new(66, 60, 30), CFrame.new(0, 30, WALL_Z - 4), Palette.Soot, M.Slate)
	for x = -30, 30, 6 do
		Build.part(
			model,
			Vector3.new(1.2, 60, 1.2),
			CFrame.new(x, 30, WALL_Z + 11.5),
			Palette.Iron,
			M.CorrodedMetal
		)
	end
	for y = 6, 56, 8 do
		Build.part(
			model,
			Vector3.new(66, 1.2, 1.2),
			CFrame.new(0, y, WALL_Z + 11.5),
			Palette.Iron,
			M.CorrodedMetal
		)
	end
	-- Cannons along the walkway.
	for _, x in { -260, -200, -140, -90, 90, 140, 200, 260 } do
		Props.cannon(model, CFrame.new(x, WALL_HEIGHT, WALL_Z - 10))
	end
	-- Scaffolding against the inner face: ledges to mantle up, and plenty to hook.
	for _, x in { -180, 180 } do
		for level = 1, 5 do
			Build.part(
				model,
				Vector3.new(30, 1, 8),
				CFrame.new(x, level * 22, WALL_Z + 24),
				Palette.Wood,
				M.WoodPlanks
			)
			for _, dx in { -14, 14 } do
				Build.part(
					model,
					Vector3.new(1, 22, 1),
					CFrame.new(x + dx, level * 22 - 11, WALL_Z + 27.5),
					Palette.Timber,
					M.Wood
				)
			end
		end
	end
end

local function canal(model: Model)
	-- The ground is split around the canal; terrain water fills it.
	Props.ground(
		model,
		Vector3.new(0, 0, (WALL_Z - 40 + CANAL_Z1) / 2),
		Vector2.new(700, CANAL_Z1 - (WALL_Z - 40)),
		Palette.Mud,
		M.Ground
	)
	Props.ground(
		model,
		Vector3.new(0, 0, (CANAL_Z2 + 340) / 2),
		Vector2.new(700, 340 - CANAL_Z2),
		Palette.Mud,
		M.Ground
	)
	Build.part(
		model,
		Vector3.new(700, 2, CANAL_Z2 - CANAL_Z1),
		CFrame.new(0, -9, (CANAL_Z1 + CANAL_Z2) / 2),
		Palette.Stone,
		M.Slate,
		{ Name = "CanalBed" }
	)
	for _, z in { CANAL_Z1 - 1, CANAL_Z2 + 1 } do
		Build.part(model, Vector3.new(700, 1.6, 2), CFrame.new(0, 0.8, z), Palette.WallStone, M.Cobblestone)
	end
	local terrain = workspace.Terrain
	terrain:FillBlock(
		CFrame.new(0, -5, (CANAL_Z1 + CANAL_Z2) / 2),
		Vector3.new(700, 6, CANAL_Z2 - CANAL_Z1),
		Enum.Material.Water
	)
	-- Bridges: a stone deck with parapets and an arch underneath.
	for _, x in { -120, 0, 120 } do
		local width = if x == 0 then 30 else 18
		Build.part(
			model,
			Vector3.new(width, 1.4, 22),
			CFrame.new(x, 0.3, (CANAL_Z1 + CANAL_Z2) / 2),
			Palette.WallStone,
			M.Cobblestone
		)
		for _, side in { -1, 1 } do
			Build.part(
				model,
				Vector3.new(1.2, 3, 22),
				CFrame.new(x + side * (width / 2 - 0.6), 2, (CANAL_Z1 + CANAL_Z2) / 2),
				Palette.WallStone,
				M.Cobblestone
			)
		end
		Build.part(
			model,
			Vector3.new(width - 4, 4, 3),
			CFrame.new(x, -2.6, (CANAL_Z1 + CANAL_Z2) / 2),
			Palette.Stone,
			M.Slate
		)
	end
end

local function streets(model: Model)
	Props.street(model, Vector3.new(0, 0, -240), Vector3.new(0, 0, 300), 28) -- the avenue
	Build.part(
		model,
		Vector3.new(150, 0.32, 160),
		CFrame.new(0, 0.16, -10),
		Palette.Cobble,
		M.Cobblestone,
		{ Name = "Plaza" }
	)
	Build.part(
		model,
		Vector3.new(170, 0.32, 85),
		CFrame.new(0, 0.16, -210),
		Palette.Cobble,
		M.Cobblestone,
		{ Name = "GateCourt" }
	)
	for _, z in { -130, 180 } do
		Props.street(model, Vector3.new(-300, 0, z), Vector3.new(300, 0, z), 16)
	end
	for _, x in { -110, 110 } do
		Props.street(model, Vector3.new(x, 0, -245), Vector3.new(x, 0, 300), 16)
	end
end

local function houses(model: Model, rng: Random)
	local folder = Build.model("Houses", model)
	local N, S, E, W =
		Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)
	local tall = NumberRange.new(2, 3)
	local row = function(a: Vector3, b: Vector3, facing: Vector3, depth: number, stories: NumberRange?)
		Props.row(folder, rng, a, b, facing, depth, stories)
	end
	-- Gate court: tall rows on both sides, facing in.
	row(Vector3.new(-84, 0, -244), Vector3.new(-84, 0, -142), E, 16, tall)
	row(Vector3.new(84, 0, -142), Vector3.new(84, 0, -244), W, 16, tall)
	-- Around the plaza (north strip, west and east strips, south strip).
	row(Vector3.new(-76, 0, -96), Vector3.new(-20, 0, -96), S, 22, tall)
	row(Vector3.new(20, 0, -96), Vector3.new(76, 0, -96), S, 22, tall)
	row(Vector3.new(-80, 0, 70), Vector3.new(-80, 0, -88), E, 18)
	row(Vector3.new(80, 0, -88), Vector3.new(80, 0, 70), W, 18)
	row(Vector3.new(-76, 0, 74), Vector3.new(-62, 0, 74), N, 20)
	row(Vector3.new(20, 0, 74), Vector3.new(76, 0, 74), N, 20)
	-- West and east districts: four rows a side between the cross street and the canal, with
	-- a back lane and alleys for flanking, then rows by the canal and the south cross street.
	for _, side in { -1, 1 } do
		local inward = Vector3.new(-side, 0, 0) -- toward the avenue
		local outward = Vector3.new(side, 0, 0)
		row(Vector3.new(side * 118, 0, -122), Vector3.new(side * 118, 0, 102), inward, 20)
		row(Vector3.new(side * 162, 0, -122), Vector3.new(side * 162, 0, 102), outward, 18, tall)
		row(Vector3.new(side * 190, 0, -122), Vector3.new(side * 190, 0, 102), inward, 18)
		row(Vector3.new(side * 240, 0, -122), Vector3.new(side * 240, 0, 102), outward, 18)
		row(Vector3.new(side * 120, 0, -142), Vector3.new(side * 150, 0, -142), S, 20, tall)
		row(Vector3.new(side * 230, 0, 132), Vector3.new(side * 120, 0, 132), N, 18)
		row(Vector3.new(side * 100, 0, 132), Vector3.new(side * 16, 0, 132), N, 18)
		row(Vector3.new(side * 230, 0, 172), Vector3.new(side * 120, 0, 172), S, 18)
		row(Vector3.new(side * 100, 0, 172), Vector3.new(side * 16, 0, 172), S, 18)
		row(Vector3.new(side * 230, 0, 188), Vector3.new(side * 120, 0, 188), N, 22)
		row(Vector3.new(side * 100, 0, 188), Vector3.new(side * 56, 0, 188), N, 22)
	end
end

local function landmarks(model: Model, rng: Random)
	-- Bell tower in the north-west district.
	Props.tower(model, Vector3.new(-175, 0, -195), 20, 110, Palette.RoofSlate)
	-- Barracks: a long flat-roofed block with a parade yard (north-east).
	local barracks = Build.model("Barracks", model)
	Build.part(barracks, Vector3.new(90, 30, 34), CFrame.new(175, 15, -205), Palette.Brick, M.Brick)
	Build.part(barracks, Vector3.new(92, 1.4, 36), CFrame.new(175, 30.7, -205), Palette.Soot, M.Slate)
	for x = 135, 215, 16 do
		Build.part(
			barracks,
			Vector3.new(4, 6, 0.4),
			CFrame.new(x, 20, -187.8),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.3 }
		)
	end
	Props.banner(barracks, CFrame.new(175, 28, -187.6) * CFrame.Angles(0, math.pi, 0), Palette.Concord, 16)
	-- The Aether cistern in the plaza, where wild giants rise.
	local cistern = Build.model("AetherCistern", model)
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		Build.part(
			cistern,
			Vector3.new(4, 3, 6),
			CFrame.lookAt(
				Vector3.new(-45 + math.cos(angle) * 14, 1.5, 75 + math.sin(angle) * 14),
				Vector3.new(-45, 1.5, 75)
			),
			Palette.Stone,
			M.Slate
		)
	end
	local pool = Build.cylinder(
		cistern,
		0.3,
		24,
		CFrame.new(-45, 0.5, 75) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Aether,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(pool, Palette.Aether, 36, 1.8)
	Props.fountain(model, Vector3.new(0, 0, 10))
	-- Market stalls and clutter.
	local colors = { Palette.Concord, Palette.Ribbon, Palette.Dominion, Palette.Leaf }
	for i, x in { -68, -46, -24, 24, 46, 68 } do
		Props.stall(model, CFrame.new(x, 0, -72) * CFrame.Angles(0, math.pi, 0), colors[i % #colors + 1])
	end
	for i = 1, 30 do
		local x = rng:NextNumber(-260, 260)
		local z = rng:NextNumber(-230, 290)
		-- Keep the avenue, plaza and canal clear.
		if math.abs(x) < 40 or (z > CANAL_Z1 - 6 and z < CANAL_Z2 + 6) then
			continue
		end
		Props.clutter(model, CFrame.new(x, 0, z), i)
	end
	for z = -200, 280, 40 do
		for _, x in { -17, 17 } do
			if z < CANAL_Z1 - 8 or z > CANAL_Z2 + 8 then
				Props.lamp(model, Vector3.new(x, 0, z))
			end
		end
	end
	-- Trees along the canal promenade.
	for x = -260, 260, 45 do
		if math.abs(x) > 30 and math.abs(math.abs(x) - 120) > 18 then
			Props.tree(model, Vector3.new(x, 0, CANAL_Z1 - 6), 0.8)
		end
	end
end

local function southGate(model: Model)
	-- The ruined outer gatehouse where the Dominion come in: broken towers and sandbag lines.
	for _, x in { -40, 40 } do
		Build.part(model, Vector3.new(24, 46, 24), CFrame.new(x, 23, 310), Palette.WallStone, M.Cobblestone)
		Build.part(
			model,
			Vector3.new(14, 10, 14),
			CFrame.new(x + 3, 50, 312) * CFrame.Angles(0.2, 0.3, 0.1),
			Palette.WallStone,
			M.Cobblestone
		)
	end
	for _, x in { -300, 52 } do
		Build.part(
			model,
			Vector3.new(248, 30, 12),
			CFrame.new(x + 124, 15, 322),
			Palette.WallStone,
			M.Cobblestone
		)
	end
	for i = 0, 3 do
		local x = -54 + i * 30
		for r = 0, 2 do
			Build.part(
				model,
				Vector3.new(12, 1.1, 2),
				CFrame.new(x + (r % 2) * 1.5, 0.6 + r * 1.1, 250),
				Palette.Canvas,
				M.Fabric
			)
		end
	end
	Arena.supplyCrate(model, CFrame.new(30, 0, 285))
	Arena.supplyCrate(model, CFrame.new(-30, 0, -225))
end

return function(parent: Instance, _modeId: string): any
	local model = Build.model("Stonegate", parent)
	local rng = Random.new(4171)
	canal(model)
	streets(model)
	greatWall(model)
	houses(model, rng)
	landmarks(model, rng)
	southGate(model)
	-- Side walls so nobody runs off the map.
	for _, x in { -320, 320 } do
		Props.curtainWall(
			model,
			Vector3.new(x, 0, WALL_Z),
			Vector3.new(x, 0, 322),
			60,
			14,
			Vector3.new(if x < 0 then -1 else 1, 0, 0)
		)
	end

	local south, north = Match.Attackers, Match.Defenders -- Dominion south, Concord north
	return {
		id = "Stonegate",
		model = model,
		lighting = "CoolMorning",
		overview = { center = Vector3.new(0, 0, 0), radius = 300, height = 170 },
		spawns = {
			[south] = area(0, 272, true, 46, 12),
			[north] = area(0, -215, false, 50, 14),
		},
		hills = {
			Vector3.new(-40, 0, -30),
			Vector3.new(150, 0, -150),
			Vector3.new(-160, 0, 225),
			Vector3.new(120, 0, CANAL_Z1 + 7),
			Vector3.new(-150, 0, -130),
		},
		payload = {
			path = {
				Vector3.new(0, 0, 248),
				Vector3.new(0, 0, 130),
				Vector3.new(0, 0, 70),
				Vector3.new(30, 0, 40),
				Vector3.new(30, 0, -20),
				Vector3.new(0, 0, -50),
				Vector3.new(0, 0, -130),
				Vector3.new(0, 0, -196),
			},
			checkpoints = { 3, 6, 8 },
			spawns = {
				{ [south] = area(0, 285, true, 46, 10), [north] = area(-40, -40, false, 30, 20) },
				{ [south] = area(0, 160, true, 40, 10), [north] = area(0, -215, false, 50, 14) },
				{ [south] = area(0, 40, true, 40, 12), [north] = area(-30, -228, false, 40, 10) },
			},
		},
		wild = {
			giantSpawn = CFrame.new(-45, 0.4, 75) * CFrame.Angles(0, math.pi, 0),
			roamMin = Vector3.new(-65, 0.4, -150),
			roamMax = Vector3.new(65, 0.4, 95),
			wholeMin = Vector3.new(-220, 0.4, -235),
			wholeMax = Vector3.new(220, 0.4, 290),
			wardenEntry = CFrame.new(220, 0.4, 0) * CFrame.Angles(0, math.pi / 2, 0),
		},
		cleanup = function()
			workspace.Terrain:Clear()
		end,
	}
end
