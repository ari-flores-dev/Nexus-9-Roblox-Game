--!strict
-- Greybox version of the Rail Yards map, built from parts at server start.
-- Layout (north is -Z): the Dominion attack from the south trenches toward the clock tower in
-- the north (see Frontline.luau for the Breakthrough objectives and spawns), the wild Colossus
-- roams the open freight lot in the middle, and train sheds, cranes, smokestacks and the clock tower give
-- the Skyhook Rig plenty to hook onto.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Arena = {}

export type Info = {
	model: Model,
	spawn: CFrame,
	giantSpawn: CFrame,
	roamMin: Vector3, -- the Colossus stays inside this box on the ground
	roamMax: Vector3,
	dummySpots: { CFrame },
}

local M = Enum.Material

local function ground(parent: Instance)
	Build.part(
		parent,
		Vector3.new(1000, 4, 1000),
		CFrame.new(0, -2, 0),
		Palette.Mud,
		M.Ground,
		{ Name = "Ground" }
	)
	-- Freight lot: the open no-man's land where the Colossus walks.
	Build.part(
		parent,
		Vector3.new(230, 0.4, 400),
		CFrame.new(0, 0.2, 0),
		Palette.Concrete,
		M.Concrete,
		{ Name = "FreightLot" }
	)
end

local function tracks(parent: Instance, x: number, z1: number, z2: number)
	local length = z2 - z1
	local mid = (z1 + z2) / 2
	for _, side in { -2.4, 2.4 } do
		Build.part(
			parent,
			Vector3.new(0.5, 0.6, length),
			CFrame.new(x + side, 0.7, mid),
			Palette.Iron,
			M.Metal
		)
	end
	for z = z1, z2, 5 do
		Build.part(parent, Vector3.new(7, 0.4, 1.3), CFrame.new(x, 0.4, z), Palette.Wood, M.WoodPlanks)
	end
end

local function boxcar(parent: Instance, cframe: CFrame, color: Color3)
	local car = Build.model("Boxcar", parent)
	Build.part(car, Vector3.new(10, 9, 28), cframe * CFrame.new(0, 6.5, 0), color, M.WoodPlanks)
	Build.part(car, Vector3.new(11, 0.8, 29), cframe * CFrame.new(0, 11.4, 0), Palette.Iron, M.CorrodedMetal)
	Build.part(car, Vector3.new(10.4, 1, 28.4), cframe * CFrame.new(0, 2.2, 0), Palette.Soot, M.Metal)
	for _, z in { -10, -6, 6, 10 } do
		for _, x in { -4.6, 4.6 } do
			Build.cylinder(car, 0.8, 3, cframe * CFrame.new(x, 1.6, z), Palette.Gunmetal, M.Metal)
		end
	end
	Build.part(car, Vector3.new(10.2, 6, 6), cframe * CFrame.new(0, 6, 0), Palette.DarkBrass, M.Metal)
end

local function shed(parent: Instance, center: Vector3, width: number, height: number, length: number)
	local model = Build.model("TrainShed", parent)
	Build.part(
		model,
		Vector3.new(width, height, length),
		CFrame.new(center + Vector3.new(0, height / 2, 0)),
		Palette.Brick,
		M.Brick
	)
	-- Gable roof from two tilted plates.
	local angle = math.rad(24)
	local half = width / 2
	local plateWidth = half / math.cos(angle) + 1
	local rise = (half / 2) * math.tan(angle)
	for _, sign in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(plateWidth, 1, length + 4),
			CFrame.new(center + Vector3.new(sign * half / 2, height + rise, 0))
				* CFrame.Angles(0, 0, -sign * angle),
			Palette.Iron,
			M.CorrodedMetal
		)
	end
	Build.part(
		model,
		Vector3.new(1.6, 1.6, length + 4),
		CFrame.new(center + Vector3.new(0, height + 2 * rise + 0.4, 0)),
		Palette.Brass,
		M.Metal
	)
	-- Window bands and buttresses along both long walls.
	for _, sign in { -1, 1 } do
		local x = center.X + sign * (half + 0.2)
		for z = center.Z - length / 2 + 12, center.Z + length / 2 - 12, 18 do
			Build.part(model, Vector3.new(0.6, 9, 10), CFrame.new(x, height * 0.6, z), Palette.Soot, M.Glass)
			Build.part(
				model,
				Vector3.new(2.4, height, 2.4),
				CFrame.new(x + sign, height / 2, z + 9),
				Palette.Stone,
				M.Slate
			)
		end
	end
	-- Big doors on both ends.
	for _, sign in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(width * 0.5, height * 0.65, 0.6),
			CFrame.new(center.X, height * 0.325, center.Z + sign * (length / 2 + 0.2)),
			Palette.Soot,
			M.Metal
		)
	end
	return model
end

local function warehouse(parent: Instance, position: Vector3, size: Vector3, color: Color3)
	local model = Build.model("Warehouse", parent)
	Build.part(model, size, CFrame.new(position + Vector3.new(0, size.Y / 2, 0)), color, M.Brick)
	-- Parapet so the roof reads as a ledge to land on.
	Build.part(
		model,
		Vector3.new(size.X + 1.5, 2, size.Z + 1.5),
		CFrame.new(position + Vector3.new(0, size.Y + 0.6, 0)),
		Palette.Stone,
		M.Slate
	)
	Build.part(
		model,
		Vector3.new(size.X - 2, 1, size.Z - 2),
		CFrame.new(position + Vector3.new(0, size.Y + 1.2, 0)),
		Palette.Soot,
		M.Asphalt
	)
	Build.column(
		model,
		10,
		2.4,
		position + Vector3.new(size.X / 4, size.Y + 6, size.Z / 4),
		Palette.Brick,
		M.Brick
	)
	return model
end

local function smokestack(parent: Instance, position: Vector3, height: number, diameter: number)
	local model = Build.model("Smokestack", parent)
	Build.column(model, height, diameter, position + Vector3.new(0, height / 2, 0), Palette.Brick, M.Brick)
	for y = 12, height - 6, 18 do
		Build.column(model, 1.6, diameter + 1, position + Vector3.new(0, y, 0), Palette.Brass, M.Metal)
	end
	local cap = Build.column(
		model,
		3,
		diameter + 2,
		position + Vector3.new(0, height + 1.5, 0),
		Palette.Soot,
		M.Metal
	)
	local top = Instance.new("Attachment")
	-- The cylinder's axis is its local X, so turn the attachment until its +Y points up.
	top.CFrame = CFrame.new(1.5, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
	top.Parent = cap
	Build.smoke(top, Color3.fromRGB(60, 55, 52), 6, 14)
	return model
end

local function crane(parent: Instance, x1: number, x2: number, z: number, height: number)
	local model = Build.model("GantryCrane", parent)
	for _, x in { x1, x2 } do
		for _, dz in { -5, 5 } do
			Build.part(
				model,
				Vector3.new(3, height, 3),
				CFrame.new(x, height / 2, z + dz),
				Palette.DarkBrass,
				M.Metal
			)
		end
		Build.part(model, Vector3.new(3, 2, 14), CFrame.new(x, height * 0.5, z), Palette.DarkBrass, M.Metal)
	end
	local span = math.abs(x2 - x1)
	local mid = (x1 + x2) / 2
	Build.part(
		model,
		Vector3.new(span + 8, 5, 14),
		CFrame.new(mid, height + 2.5, z),
		Palette.Iron,
		M.DiamondPlate
	)
	-- Trolley and a hanging hook block mid-air: a hook point over open ground.
	Build.part(model, Vector3.new(8, 3, 10), CFrame.new(mid + 10, height - 1, z), Palette.Brass, M.Metal)
	Build.column(model, 22, 0.4, Vector3.new(mid + 10, height - 13, z), Palette.Soot, M.Metal)
	Build.part(model, Vector3.new(5, 4, 5), CFrame.new(mid + 10, height - 26, z), Palette.Gunmetal, M.Metal)
	return model
end

local function clockTower(parent: Instance, position: Vector3)
	local model = Build.model("ClockTower", parent)
	local function at(y: number): CFrame
		return CFrame.new(position + Vector3.new(0, y, 0))
	end
	Build.part(model, Vector3.new(34, 100, 34), at(50), Palette.Brick, M.Brick)
	for _, dx in { -17, 17 } do
		for _, dz in { -17, 17 } do
			Build.part(
				model,
				Vector3.new(5, 104, 5),
				CFrame.new(position + Vector3.new(dx, 52, dz)),
				Palette.Stone,
				M.Slate
			)
		end
	end
	Build.part(model, Vector3.new(46, 2, 46), at(101), Palette.Stone, M.Slate) -- balcony
	Build.part(model, Vector3.new(30, 30, 30), at(117), Palette.Stone, M.Slate)
	for i = 0, 3 do
		local facing = CFrame.Angles(0, i * math.pi / 2, 0)
		local face = at(118) * facing * CFrame.new(0, 0, -15.6)
		Build.cylinder(
			model,
			1,
			22,
			face * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Parchment,
			M.SmoothPlastic
		)
		Build.cylinder(
			model,
			1.4,
			24,
			face * CFrame.new(0, 0, 0.2) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Brass,
			M.Metal
		)
		Build.part(model, Vector3.new(1, 8, 0.4), face * CFrame.new(0, 3.5, -0.8), Palette.Soot, M.Metal)
		Build.part(
			model,
			Vector3.new(1, 6, 0.4),
			face * CFrame.new(2.2, -1.2, -0.8) * CFrame.Angles(0, 0, math.rad(-70)),
			Palette.Soot,
			M.Metal
		)
	end
	Build.part(model, Vector3.new(34, 4, 34), at(134), Palette.Iron, M.CorrodedMetal)
	Build.part(model, Vector3.new(24, 6, 24), at(139), Palette.Iron, M.CorrodedMetal)
	Build.part(model, Vector3.new(14, 8, 14), at(146), Palette.Iron, M.CorrodedMetal)
	Build.column(model, 30, 2, position + Vector3.new(0, 165, 0), Palette.Brass, M.Metal)
	local lamp = Build.ball(model, 3, at(181), Palette.Glow, M.Neon)
	Build.light(lamp, Palette.Glow, 30, 2)
	return model
end

local function waterTower(parent: Instance, position: Vector3)
	local model = Build.model("WaterTower", parent)
	for _, dx in { -7, 7 } do
		for _, dz in { -7, 7 } do
			Build.part(
				model,
				Vector3.new(2, 40, 2),
				CFrame.new(position + Vector3.new(dx, 20, dz)),
				Palette.Wood,
				M.Wood
			)
		end
	end
	Build.column(model, 16, 20, position + Vector3.new(0, 48, 0), Palette.Copper, M.Metal)
	Build.column(model, 4, 14, position + Vector3.new(0, 58, 0), Palette.Iron, M.CorrodedMetal)
	return model
end

-- A stylized tree: a leaning trunk and soft clusters of leaf balls, two greens for shading.
local function tree(parent: Instance, position: Vector3, scale: number)
	local model = Build.model("Tree", parent)
	local lean = CFrame.Angles(math.rad(4), 0, math.rad(-3))
	local trunkHeight = 14 * scale
	Build.part(
		model,
		Vector3.new(1.6 * scale, trunkHeight, 1.6 * scale),
		CFrame.new(position) * lean * CFrame.new(0, trunkHeight / 2, 0),
		Palette.Bark,
		M.Wood
	)
	local crown = (CFrame.new(position) * lean * CFrame.new(0, trunkHeight, 0)).Position
	local clusters: { { offset: Vector3, size: number, color: Color3 } } = {
		{ offset = Vector3.new(0, 2, 0), size = 11, color = Palette.Leaf },
		{ offset = Vector3.new(4, 0, 2), size = 8, color = Palette.Leaf },
		{ offset = Vector3.new(-4, -0.5, -1), size = 8, color = Palette.Leaf },
		{ offset = Vector3.new(1, 4.5, -2), size = 7, color = Palette.LeafLight },
		{ offset = Vector3.new(-2, 3.5, 3), size = 6, color = Palette.LeafLight },
	}
	for _, c in clusters do
		Build.ball(model, c.size * scale, CFrame.new(crown + c.offset * scale), c.color, M.Grass, {
			CanCollide = false,
		})
	end
	return model
end

-- A cloth banner hanging from a brass pole: saturated accent color against the brick.
local function banner(parent: Instance, cframe: CFrame, color: Color3)
	local model = Build.model("Banner", parent)
	Build.cylinder(model, 9, 0.4, cframe * CFrame.new(0, 0, 0), Palette.Brass, M.Metal)
	Build.part(model, Vector3.new(7, 12, 0.2), cframe * CFrame.new(0, -6.2, 0), color, M.Fabric, {
		CanCollide = false,
	})
	Build.part(model, Vector3.new(7, 1, 0.25), cframe * CFrame.new(0, -11.4, 0), Palette.Brass, M.Fabric, {
		CanCollide = false,
	})
	Build.part(
		model,
		Vector3.new(2.4, 2.4, 0.25),
		cframe * CFrame.new(0, -5, -0.05) * CFrame.Angles(0, 0, math.rad(45)),
		Palette.Parchment,
		M.Fabric,
		{
			CanCollide = false,
		}
	)
	return model
end

local function sandbags(parent: Instance, from: Vector3, count: number)
	for i = 0, count - 1 do
		for row = 0, 2 do
			local offset = Vector3.new(i * 3.2 + (row % 2) * 1.6, 0.6 + row * 1.1, 0)
			Build.part(parent, Vector3.new(3, 1.1, 1.8), CFrame.new(from + offset), Palette.Canvas, M.Fabric)
		end
	end
end

function Arena.supplyCrate(parent: Instance, cframe: CFrame): Model
	local crate = Build.model("SupplyCrate", parent)
	local body =
		Build.part(crate, Vector3.new(4, 3, 4), cframe * CFrame.new(0, 1.5, 0), Palette.Wood, M.WoodPlanks)
	for _, y in { 0.4, 2.6 } do
		Build.part(crate, Vector3.new(4.2, 0.3, 4.2), cframe * CFrame.new(0, y, 0), Palette.Brass, M.Metal)
	end
	local gauge =
		Build.part(crate, Vector3.new(1, 1.6, 0.3), cframe * CFrame.new(0, 1.5, -2.1), Palette.Aether, M.Neon)
	Build.light(gauge, Palette.Aether, 10, 1)
	crate.PrimaryPart = body
	CollectionService:AddTag(crate, "SupplyCrate")
	return crate
end

local function aetherWell(parent: Instance, position: Vector3)
	local model = Build.model("AetherWell", parent)
	for i = 0, 11 do
		local angle = i / 12 * math.pi * 2
		local offset = Vector3.new(math.cos(angle) * 15, 1.5, math.sin(angle) * 15)
		Build.part(
			model,
			Vector3.new(4, 3, 6),
			CFrame.lookAt(position + offset, position + Vector3.new(0, 1.5, 0)),
			Palette.Stone,
			M.Slate
		)
	end
	local pool = Build.cylinder(
		model,
		0.3,
		26,
		CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Aether,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(pool, Palette.Aether, 40, 2)
	local mist = Build.smoke(pool, Palette.Aether, 10, 10)
	mist.Speed = NumberRange.new(2, 5)
	mist.LightEmission = 0.6
	mist.EmissionDirection = Enum.NormalId.Right -- the pool's local +X points up
	return model
end

function Arena.build(parent: Instance): Info
	local model = Build.model("Arena", parent)
	ground(model)

	-- Rail lines on both sides of the lot, with parked boxcars as low cover.
	for _, x in { -125, 125 } do
		tracks(model, x, -300, 300)
	end
	boxcar(model, CFrame.new(-125, 0.6, 140), Palette.Dominion)
	boxcar(model, CFrame.new(-125, 0.6, -60), Palette.Wood)
	boxcar(model, CFrame.new(125, 0.6, 60), Palette.Wood)
	boxcar(model, CFrame.new(125, 0.6, -150), Palette.Dominion)

	shed(model, Vector3.new(-175, 0, 0), 50, 36, 240)
	shed(model, Vector3.new(175, 0, 0), 50, 36, 240)

	crane(model, -112, 112, 60, 55)
	crane(model, -112, 112, -130, 65)

	clockTower(model, Vector3.new(0, 0, -260))
	waterTower(model, Vector3.new(-90, 0, -225))

	warehouse(model, Vector3.new(-80, 0, 225), Vector3.new(40, 28, 30), Palette.Brick)
	warehouse(model, Vector3.new(85, 0, 230), Vector3.new(34, 44, 34), Palette.Stone)
	warehouse(model, Vector3.new(90, 0, -230), Vector3.new(44, 34, 30), Palette.Brick)
	warehouse(model, Vector3.new(-250, 0, 200), Vector3.new(40, 50, 60), Palette.Stone)
	warehouse(model, Vector3.new(250, 0, -200), Vector3.new(40, 40, 60), Palette.Brick)

	smokestack(model, Vector3.new(-230, 0, -60), 95, 10)
	smokestack(model, Vector3.new(230, 0, 90), 85, 9)
	smokestack(model, Vector3.new(140, 0, -260), 75, 8)

	-- Trees and banners: soft greens and saturated cloth against the industrial greys.
	local trees: { { at: Vector3, scale: number } } = {
		{ at = Vector3.new(-40, 0, 330), scale = 1.1 },
		{ at = Vector3.new(45, 0, 335), scale = 1 },
		{ at = Vector3.new(-150, 0, 285), scale = 1.3 },
		{ at = Vector3.new(160, 0, 290), scale = 1.2 },
		{ at = Vector3.new(210, 0, 260), scale = 1.4 },
		{ at = Vector3.new(-215, 0, 120), scale = 1.2 },
	}
	for _, spot in trees do
		tree(model, spot.at, spot.scale)
	end
	for _, side in { -1, 1 } do
		local x = side * 200.6
		for _, z in { -80, 0, 80 } do
			local face = if side < 0 then math.pi / 2 else -math.pi / 2
			banner(
				model,
				CFrame.new(x, 30, z) * CFrame.Angles(0, face, 0),
				if z == 0 then Palette.Ribbon elseif side < 0 then Palette.Concord else Palette.Dominion
			)
		end
	end
	for _, x in { -12, 12 } do
		banner(model, CFrame.new(x, 92, -277.6), Palette.Concord)
	end

	-- Trench line in front of spawn.
	sandbags(model, Vector3.new(-60, 0, 270), 14)
	sandbags(model, Vector3.new(16, 0, 270), 14)

	Arena.supplyCrate(model, CFrame.new(16, 0, 300))
	Arena.supplyCrate(model, CFrame.new(-106, 0, 30))
	Arena.supplyCrate(model, CFrame.new(0, 102, -238))
	Arena.supplyCrate(model, CFrame.new(-175, 48.3, 40))
	Arena.supplyCrate(model, CFrame.new(175, 48.3, -40))

	aetherWell(model, Vector3.new(0, 0, -40))

	-- The defenders' last line north of the clock tower: walls and a crate.
	sandbags(model, Vector3.new(-50, 0, -300), 10)
	sandbags(model, Vector3.new(20, 0, -300), 10)
	warehouse(model, Vector3.new(-110, 0, -330), Vector3.new(36, 30, 28), Palette.Brick)
	warehouse(model, Vector3.new(110, 0, -335), Vector3.new(30, 38, 30), Palette.Stone)

	return {
		model = model,
		spawn = CFrame.new(0, 3, 300),
		giantSpawn = CFrame.new(0, 0.4, -40) * CFrame.Angles(0, math.pi, 0),
		roamMin = Vector3.new(-100, 0.4, -180),
		roamMax = Vector3.new(100, 0.4, 180),
		dummySpots = {
			CFrame.new(-18, 0, 250) * CFrame.Angles(0, math.pi, 0),
			CFrame.new(0, 0, 240) * CFrame.Angles(0, math.pi, 0),
			CFrame.new(18, 0, 250) * CFrame.Angles(0, math.pi, 0),
			CFrame.new(-125, 12.4, 140) * CFrame.Angles(0, math.pi / 2, 0),
		},
	}
end

-- Golden-hour light with cool shadows: grounded, semi-realistic materials under a painterly,
-- anime-leaning grade (warm key light, blue-violet shade, soft bloom, light shafts).
-- Only adds effects that are not already in Lighting. See docs/ART_DIRECTION.md.
function Arena.light(lighting: Lighting)
	lighting.ClockTime = 17.2
	lighting.GeographicLatitude = 35
	lighting.Brightness = 3
	lighting.Ambient = Color3.fromRGB(58, 62, 92)
	lighting.OutdoorAmbient = Color3.fromRGB(118, 124, 168)
	lighting.ColorShift_Top = Color3.fromRGB(255, 214, 160)
	lighting.ColorShift_Bottom = Color3.fromRGB(70, 80, 140)
	lighting.EnvironmentDiffuseScale = 0.6
	lighting.EnvironmentSpecularScale = 0.7
	lighting.ShadowSoftness = 0.25
	lighting.GlobalShadows = true

	local function ensure(className: string, name: string): Instance
		local existing = lighting:FindFirstChild(name)
		if existing then
			return existing
		end
		local created = Instance.new(className)
		created.Name = name
		created.Parent = lighting
		return created
	end

	local atmosphere = ensure("Atmosphere", "Nexus9Atmosphere") :: Atmosphere
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(255, 196, 150)
	atmosphere.Decay = Color3.fromRGB(110, 120, 180)
	atmosphere.Glare = 0.8
	atmosphere.Haze = 1.4

	local grade = ensure("ColorCorrectionEffect", "Nexus9Grade") :: ColorCorrectionEffect
	grade.Saturation = 0.12
	grade.Contrast = 0.14
	grade.Brightness = 0.02
	grade.TintColor = Color3.fromRGB(255, 244, 232)

	local bloom = ensure("BloomEffect", "Nexus9Bloom") :: BloomEffect
	bloom.Intensity = 0.9
	bloom.Size = 30
	bloom.Threshold = 1.1

	local rays = ensure("SunRaysEffect", "Nexus9SunRays") :: SunRaysEffect
	rays.Intensity = 0.07
	rays.Spread = 0.6

	-- A soft blur on the far distance gives the painted-backdrop feel.
	local depth = ensure("DepthOfFieldEffect", "Nexus9Depth") :: DepthOfFieldEffect
	depth.FarIntensity = 0.18
	depth.FocusDistance = 120
	depth.InFocusRadius = 160
	depth.NearIntensity = 0

	local sky = ensure("Sky", "Nexus9Sky") :: Sky
	sky.SunAngularSize = 16
	sky.MoonAngularSize = 8
	sky.StarCount = 0
	sky.CelestialBodiesShown = true
end

return Arena
