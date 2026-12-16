--!strict
-- Harrow Ridge: a trench battlefield under a fort on the ridge. The old citadel town sits on
-- the high ground with a fire trench along its south wall; below the ridge, the slope is
-- strung with barbed wire and the lowland is no-man's-land: shell craters, shattered trees, a
-- wrecked landship and a fallen steam walker as tall as a giant. The Iron Dominion's trenches
-- zigzag across the far side. An observation balloon hangs over the fort and a dig site on the
-- ridge glows with Aether crystals.
--
-- PvP: the Dominion go over the top from their trenches and storm the ridge; the Concord hold
-- the fort. The Boiler Wagon rolls up the slope, through the main gate and into the citadel.
-- Last Bastion: the fort is sealed and the giants come up out of the trenches.
-- The fort itself is built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local LOW = -36 -- the lowland's height
local RIDGE_Z = 240 -- where the plateau ends and the slope begins
local FOOT_Z = 440 -- where the slope meets the lowland
local MUD = Color3.fromRGB(86, 72, 58)
local DARK_MUD = Color3.fromRGB(60, 50, 42)
local SANDBAG = Color3.fromRGB(150, 134, 100)
local CONCRETE = Color3.fromRGB(122, 118, 110)
local OLIVE = Color3.fromRGB(88, 92, 66)
local WIRE = Color3.fromRGB(60, 58, 56)

-- Ground height outside the fort.
local function groundY(z: number): number
	if z <= RIDGE_Z then
		return 0
	elseif z >= FOOT_Z then
		return LOW
	end
	return LOW * (z - RIDGE_Z) / (FOOT_Z - RIDGE_Z)
end

local function at(x: number, z: number): Vector3
	return Vector3.new(x, groundY(z), z)
end

-- Keep-out spots for the scenery outside (spawns, hills, the wagon's road).
local keepOut: { { number } } = {}
local function clear(position: Vector3, radius: number): boolean
	if math.abs(position.X) < 16 + radius and position.Z > 190 then
		return false -- the road up to the main gate
	end
	for _, k in keepOut do
		local dx, dz = position.X - k[1], position.Z - k[2]
		if dx * dx + dz * dz < (k[3] + radius) ^ 2 then
			return false
		end
	end
	return true
end

-- A straight run of trench: earth berms with sandbag tops on both sides of a duckboard floor,
-- timber revetments and a firing step on the `front` side. Skips the wagon road.
local function trenchRun(parent: Instance, a: Vector3, b: Vector3, front: Vector3)
	local along = b - a
	local length = along.Magnitude
	if length < 1 then
		return
	end
	local frame = CFrame.lookAt((a + b) / 2, b)
	local width = 8
	for _, side in { -1, 1 } do
		local offset = frame.RightVector * side * (width / 2 + 3)
		local isFront = offset:Dot(front) > 0
		local h = if isFront then 6 else 4.5
		Build.part(
			parent,
			Vector3.new(6, h, length + 6),
			frame * CFrame.new(side * (width / 2 + 3), h / 2, 0),
			MUD,
			M.Ground
		)
		for k = 0, 1 do
			Build.part(
				parent,
				Vector3.new(4.4, 1.4, length + 4),
				frame * CFrame.new(side * (width / 2 + 3 - k * 0.6), h + 0.7 + k * 1.4, 0),
				SANDBAG,
				M.Fabric
			)
		end
		for t = -length / 2 + 2, length / 2 - 2, 6 do
			Build.part(
				parent,
				Vector3.new(0.6, h, 0.6),
				frame * CFrame.new(side * (width / 2 + 0.2), h / 2, t),
				Palette.Timber,
				M.Wood
			)
		end
		if isFront then
			Build.part(
				parent,
				Vector3.new(2, 1.6, length),
				frame * CFrame.new(side * (width / 2 - 1), 0.8, 0),
				Palette.Wood,
				M.WoodPlanks
			)
		end
	end
	Build.part(parent, Vector3.new(3, 0.4, length), frame * CFrame.new(0, 0.2, 0), Palette.Wood, M.WoodPlanks)
end

-- Crossings left open in every trench line: the wagon road at x = 0 and two side paths, so
-- soldiers (and bots) can get across without climbing.
local CROSSINGS = { { 0, 18 }, { -170, 12 }, { 170, 12 } }
local function crossing(x1: number, x2: number): boolean
	for _, c in CROSSINGS do
		if x1 < c[1] + c[2] and x2 > c[1] - c[2] then
			return true
		end
	end
	return false
end

-- A zigzag trench line along x at `z` from `x1` to `x2`, facing `front` (+Z or -Z), with the
-- crossings left open.
local function trenchLine(parent: Instance, x1: number, x2: number, z: number, front: Vector3, rng: Random)
	local x = x1
	local zig = 0
	while x < x2 do
		local nx = math.min(x2, x + rng:NextNumber(30, 46))
		local nz = z + zig
		if not crossing(x, nx) then
			trenchRun(parent, at(x, nz), at(nx, nz), front)
		end
		local nextZig = if zig == 0 then (if rng:NextNumber() < 0.5 then -10 else 10) else 0
		if nx < x2 and not crossing(nx, nx) then
			trenchRun(parent, at(nx, nz), at(nx, z + nextZig), front)
		end
		x = nx
		zig = nextZig
	end
end

-- A shell crater: a dark muddy bowl with a raised rim and a puddle.
local function crater(parent: Instance, position: Vector3, radius: number, rng: Random)
	local model = Build.model("Crater", parent)
	Build.cylinder(
		model,
		0.5,
		radius * 2,
		CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		DARK_MUD,
		M.Mud
	)
	for i = 0, 9 do
		local angle = i / 10 * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		Build.part(
			model,
			Vector3.new(radius * 0.7, rng:NextNumber(1.6, 3.2), radius * 0.5),
			CFrame.lookAt(position + dir * radius, position + dir * radius * 2)
				* CFrame.new(0, 0.8, 0)
				* CFrame.Angles(math.rad(-14), 0, 0),
			MUD,
			M.Ground
		)
	end
	if rng:NextNumber() < 0.6 then
		Build.cylinder(
			model,
			0.3,
			radius * 1.1,
			CFrame.new(position + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(70, 74, 70),
			M.Glass,
			{ Transparency = 0.3, CanCollide = false }
		)
	end
end

-- A belt of barbed wire on X-shaped pickets along a line.
local function wire(parent: Instance, a: Vector3, b: Vector3)
	local model = Build.model("BarbedWire", parent)
	local along = b - a
	local frame = CFrame.lookAt((a + b) / 2, b)
	for t = 0, along.Magnitude, 7 do
		local p = a + along.Unit * t
		for _, s in { -1, 1 } do
			Build.part(
				model,
				Vector3.new(0.4, 6, 0.4),
				CFrame.lookAt(p, p + along) * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, s * math.rad(28)),
				Palette.Timber,
				M.Wood
			)
		end
	end
	for _, y in { 1.2, 2.6, 4 } do
		Build.part(
			model,
			Vector3.new(0.12, 0.12, along.Magnitude),
			frame * CFrame.new(0, y, 0),
			WIRE,
			M.Metal,
			{ CanCollide = false }
		)
	end
end

-- A shattered tree: a bare trunk with a splintered top and a couple of stubs.
local function deadTree(parent: Instance, position: Vector3, rng: Random)
	local h = rng:NextNumber(14, 34)
	local lean = CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, math.rad(rng:NextNumber(-8, 8)))
	local base = CFrame.new(position) * lean
	Build.part(parent, Vector3.new(2, h, 2), base * CFrame.new(0, h / 2, 0), DARK_MUD, M.Wood)
	Build.part(
		parent,
		Vector3.new(1, 3, 1),
		base * CFrame.new(0.4, h + 1, 0) * CFrame.Angles(0, 0, 0.4),
		DARK_MUD,
		M.Wood
	)
	for _ = 1, 2 do
		local y = rng:NextNumber(h * 0.4, h * 0.85)
		Build.part(
			parent,
			Vector3.new(0.7, 0.7, rng:NextNumber(4, 7)),
			base
				* CFrame.new(0, y, 0)
				* CFrame.Angles(math.rad(-30), rng:NextNumber() * math.pi * 2, 0)
				* CFrame.new(0, 0, -2.5),
			DARK_MUD,
			M.Wood
		)
	end
end

-- A wrecked landship: a rhomboid hull with track runs, a side gun sponson and a tilt.
local function landship(parent: Instance, cframe: CFrame)
	local model = Build.model("Landship", parent)
	Build.part(model, Vector3.new(12, 10, 30), cframe * CFrame.new(0, 5, 0), OLIVE, M.DiamondPlate)
	for _, x in { -7.5, 7.5 } do
		Build.part(
			model,
			Vector3.new(3, 12, 34),
			cframe * CFrame.new(x, 6, 0),
			Palette.Gunmetal,
			M.CorrodedMetal
		)
		for _, z in { -17, 17 } do
			Build.part(
				model,
				Vector3.new(3, 8, 8),
				cframe * CFrame.new(x, 8, z) * CFrame.Angles(math.rad(if z < 0 then 45 else -45), 0, 0),
				Palette.Gunmetal,
				M.CorrodedMetal
			)
		end
		Build.part(model, Vector3.new(2, 4, 5), cframe * CFrame.new(x * 1.35, 6, -2), OLIVE, M.DiamondPlate)
		Build.cylinder(
			model,
			6,
			1,
			cframe
				* CFrame.new(x * 1.35 + (if x < 0 then -3 else 3), 6.5, -3)
				* CFrame.Angles(0, math.rad(if x < 0 then 20 else -20), 0),
			Palette.Gunmetal,
			M.Metal
		)
	end
	local smoke = Instance.new("Attachment")
	smoke.Parent =
		Build.part(model, Vector3.new(2, 2, 2), cframe * CFrame.new(0, 11, 6), Palette.Soot, M.Slate)
	Build.smoke(smoke, Color3.fromRGB(60, 58, 58), 3, 8)
end

-- A fallen steam walker: a huge kneeling machine of iron and brass, one arm planted in the mud.
-- Tall enough to swing from.
local function walker(parent: Instance, cframe: CFrame)
	local model = Build.model("SteamWalker", parent)
	local hip = cframe * CFrame.new(0, 34, 0)
	for _, x in { -12, 12 } do
		Build.part(
			model,
			Vector3.new(7, 30, 7),
			cframe
				* CFrame.new(x, 15, if x < 0 then 10 else -6)
				* CFrame.Angles(math.rad(if x < 0 then -40 else 10), 0, 0),
			Palette.Iron,
			M.CorrodedMetal
		)
		Build.part(
			model,
			Vector3.new(8, 10, 14),
			cframe * CFrame.new(x, 4, if x < 0 then 22 else -8),
			Palette.Gunmetal,
			M.Metal
		)
	end
	Build.part(
		model,
		Vector3.new(34, 26, 24),
		hip * CFrame.new(0, 12, 0) * CFrame.Angles(math.rad(-12), 0, math.rad(6)),
		Palette.Iron,
		M.CorrodedMetal
	)
	Build.cylinder(
		model,
		22,
		16,
		hip * CFrame.new(0, 30, 4) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, math.rad(80)),
		Palette.Copper,
		M.Metal
	)
	local eye = Build.part(
		model,
		Vector3.new(10, 4, 1),
		hip * CFrame.new(0, 22, -12.6),
		Palette.Glow,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(eye, Palette.Glow, 30, 1)
	-- One arm propped on the ground, the other hanging.
	Build.part(
		model,
		Vector3.new(6, 36, 6),
		hip * CFrame.new(-22, 0, -10) * CFrame.Angles(math.rad(-25), 0, math.rad(-12)),
		Palette.Iron,
		M.CorrodedMetal
	)
	Build.part(model, Vector3.new(10, 6, 12), cframe * CFrame.new(-26, 3, -26), Palette.Gunmetal, M.Metal)
	Build.part(
		model,
		Vector3.new(6, 30, 6),
		hip * CFrame.new(22, 0, 0) * CFrame.Angles(math.rad(10), 0, math.rad(8)),
		Palette.Iron,
		M.CorrodedMetal
	)
	for _, x in { -6, 6 } do
		local stack =
			Build.column(model, 16, 3, (hip * CFrame.new(x, 34, 10)).Position, Palette.Soot, M.Metal)
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(8, 0, 0)
		top.Parent = stack
		Build.smoke(top, Color3.fromRGB(80, 76, 74), 2, 10)
	end
end

-- An observation balloon: a gas bag on a cable from a winch lorry.
local function balloon(parent: Instance, position: Vector3, height: number)
	local model = Build.model("Balloon", parent)
	Build.part(model, Vector3.new(8, 5, 14), CFrame.new(position + Vector3.new(0, 2.5, 0)), OLIVE, M.Metal)
	Build.cylinder(model, 4, 4, CFrame.new(position + Vector3.new(0, 6, 3)), Palette.Iron, M.Metal)
	local top = position + Vector3.new(6, height, -10)
	local cable = top - (position + Vector3.new(0, 6, 3))
	Build.part(
		model,
		Vector3.new(0.3, 0.3, cable.Magnitude),
		CFrame.lookAt(position + Vector3.new(0, 6, 3) + cable / 2, top),
		WIRE,
		M.Metal,
		{ CanCollide = false }
	)
	Build.squash(
		Build.ball(model, 1, CFrame.new(top + Vector3.new(0, 12, 0)), Color3.fromRGB(170, 160, 130), M.Fabric),
		Vector3.new(26, 22, 50)
	)
	for _, s in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(1, 10, 10),
			CFrame.new(top + Vector3.new(s * 9, 12, 22)),
			Color3.fromRGB(150, 140, 110),
			M.Fabric
		)
	end
	Build.part(
		model,
		Vector3.new(1, 10, 10),
		CFrame.new(top + Vector3.new(0, 20, 22)),
		Color3.fromRGB(150, 140, 110),
		M.Fabric
	)
	Build.part(model, Vector3.new(4, 3, 4), CFrame.new(top), Palette.Wood, M.WoodPlanks)
end

-- The dig site: spoil heaps, scaffolding and a cluster of glowing Aether crystals.
local function digSite(parent: Instance, position: Vector3, rng: Random)
	local model = Build.model("DigSite", parent)
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		Build.squash(
			Build.ball(model, 1, CFrame.new(position + dir * 30), MUD, M.Ground),
			Vector3.new(22, rng:NextNumber(8, 14), 16)
		)
	end
	for i = 0, 6 do
		local angle = rng:NextNumber() * math.pi * 2
		local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0, 10)
		local h = rng:NextNumber(6, 16)
		local crystal = Build.part(
			model,
			Vector3.new(2.4, h, 2.4),
			CFrame.new(position + offset + Vector3.new(0, h / 2 - 1, 0))
				* CFrame.Angles(
					math.rad(rng:NextNumber(-25, 25)),
					rng:NextNumber() * 3,
					math.rad(rng:NextNumber(-25, 25))
				),
			Palette.Aether,
			M.Neon
		)
		if i % 2 == 0 then
			Build.light(crystal, Palette.Aether, 26, 1.2)
		end
	end
	for _, x in { -14, 14 } do
		for _, z in { -14, 14 } do
			Build.part(
				model,
				Vector3.new(1, 26, 1),
				CFrame.new(position + Vector3.new(x, 13, z)),
				Palette.Timber,
				M.Wood
			)
		end
	end
	for _, y in { 12, 24 } do
		Build.part(
			model,
			Vector3.new(30, 1, 4),
			CFrame.new(position + Vector3.new(0, y, -14)),
			Palette.Wood,
			M.WoodPlanks
		)
		Build.part(
			model,
			Vector3.new(30, 1, 4),
			CFrame.new(position + Vector3.new(0, y, 14)),
			Palette.Wood,
			M.WoodPlanks
		)
	end
	Build.part(
		model,
		Vector3.new(1.4, 1.4, 30),
		CFrame.new(position + Vector3.new(0, 26, 0)),
		Palette.Iron,
		M.Metal
	)
	Fort.sign(
		model,
		CFrame.new(position + Vector3.new(0, 30, 16)),
		Vector2.new(16, 3),
		"EXCAVATION 9",
		"KEEP OUT"
	)
end

-- Inside the fort ------------------------------------------------------------------------------

-- A Nissen hut: a corrugated half-cylinder with end walls and a door.
local function nissen(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Hut", parent)
	Build.cylinder(model, depth, width, cframe * CFrame.Angles(0, math.pi / 2, 0), OLIVE, M.CorrodedMetal)
	Build.part(
		model,
		Vector3.new(4, 7, 0.6),
		cframe * CFrame.new(0, 3.5, -depth / 2 - 0.3),
		Palette.Timber,
		M.WoodPlanks
	)
	for _, x in { -width / 4, width / 4 } do
		Build.part(
			model,
			Vector3.new(3, 2.4, 0.4),
			cframe * CFrame.new(x, 4.5, -depth / 2 - 0.2),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.4 }
		)
	end
	for _, s in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(2.6, 3, depth),
			cframe * CFrame.new(s * (width / 2 + 0.6), 1.5, 0),
			SANDBAG,
			M.Fabric
		)
	end
end

-- A concrete blockhouse with a flat roof, firing slits and a radio mast.
local function blockhouse(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Blockhouse", parent)
	Build.part(model, Vector3.new(width, 16, depth), cframe * CFrame.new(0, 8, 0), CONCRETE, M.Concrete)
	Build.part(
		model,
		Vector3.new(width + 2, 2, depth + 2),
		cframe * CFrame.new(0, 17, 0),
		CONCRETE,
		M.Concrete
	)
	for z = -depth / 2 + 6, depth / 2 - 6, 8 do
		for _, x in { -width / 2 - 0.1, width / 2 + 0.1 } do
			Build.part(model, Vector3.new(0.4, 1.4, 5), cframe * CFrame.new(x, 11, z), Palette.Soot, M.Slate)
		end
	end
	Build.part(model, Vector3.new(1, 70, 1), cframe * CFrame.new(0, 53, 0), Palette.Iron, M.Metal)
	for _, y in { 40, 60, 80 } do
		Build.part(model, Vector3.new(14, 0.4, 0.4), cframe * CFrame.new(0, y, 0), Palette.Iron, M.Metal)
	end
end

-- The ammunition dump: an earth-covered magazine and stacked shell crates.
local function magazine(parent: Instance, cframe: CFrame, width: number, depth: number, rng: Random)
	local model = Build.model("Magazine", parent)
	Build.part(
		model,
		Vector3.new(width * 0.6, 12, depth),
		cframe * CFrame.new(-width * 0.15, 6, 0),
		CONCRETE,
		M.Concrete
	)
	Build.squash(
		Build.ball(model, 1, cframe * CFrame.new(-width * 0.15, 12, 0), MUD, M.Ground),
		Vector3.new(width * 0.66, 12, depth + 4)
	)
	Build.part(
		model,
		Vector3.new(8, 9, 0.6),
		cframe * CFrame.new(-width * 0.15, 4.5, -depth / 2 - 0.3),
		Palette.Gunmetal,
		M.CorrodedMetal
	)
	for i = 0, 7 do
		local x = width * 0.25 + (i % 4) * 5 - 6
		local z = (i // 4) * 8 - 4
		local stack = rng:NextInteger(1, 3)
		for k = 0, stack - 1 do
			Build.part(
				model,
				Vector3.new(4.4, 2.4, 6),
				cframe * CFrame.new(x, 1.2 + k * 2.4, z),
				OLIVE,
				M.WoodPlanks
			)
		end
	end
end

-- A lattice observation tower with a roofed platform.
local function obsTower(parent: Instance, position: Vector3, size: number, height: number)
	local model = Build.model("ObservationTower", parent)
	local half = size / 2 - 1
	for _, x in { -half, half } do
		for _, z in { -half, half } do
			Build.part(
				model,
				Vector3.new(1.2, height, 1.2),
				CFrame.new(position + Vector3.new(x, height / 2, z)),
				Palette.Iron,
				M.Metal
			)
		end
	end
	for y = 10, height - 6, 12 do
		for _, r in { math.pi / 4, -math.pi / 4 } do
			Build.part(
				model,
				Vector3.new(0.5, 0.5, size * 1.3),
				CFrame.new(position + Vector3.new(0, y, 0)) * CFrame.Angles(0, r, 0),
				Palette.Iron,
				M.Metal
			)
		end
	end
	Build.part(
		model,
		Vector3.new(size + 4, 1, size + 4),
		CFrame.new(position + Vector3.new(0, height, 0)),
		Palette.Wood,
		M.WoodPlanks
	)
	for i = 0, 3 do
		Build.part(
			model,
			Vector3.new(size + 4, 3, 1),
			CFrame.new(position + Vector3.new(0, height + 2, 0))
				* CFrame.Angles(0, i * math.pi / 2, 0)
				* CFrame.new(0, 0, size / 2 + 1.5),
			SANDBAG,
			M.Fabric
		)
	end
	Build.part(
		model,
		Vector3.new(size + 5, 1, size + 5),
		CFrame.new(position + Vector3.new(0, height + 9, 0)),
		Palette.Gunmetal,
		M.CorrodedMetal
	)
	for _, x in { -half - 2, half + 2 } do
		for _, z in { -half - 2, half + 2 } do
			Build.part(
				model,
				Vector3.new(0.6, 8, 0.6),
				CFrame.new(position + Vector3.new(x, height + 4.5, z)),
				Palette.Timber,
				M.Wood
			)
		end
	end
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		if rng:NextNumber() < 0.7 then
			nissen(town, plot.cframe, math.min(plot.width, 18), plot.depth + 4)
		else
			Props.house(town, plot.cframe, plot.width, plot.depth, {
				stories = 1,
				roof = Palette.RoofSlate,
				plaster = Color3.fromRGB(196, 186, 166),
				chimney = rng:NextNumber() < 0.5,
				flatRoof = rng:NextNumber() < 0.5,
			})
		end
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			blockhouse(town, plot.cframe, plot.width, plot.depth)
		else
			magazine(town, plot.cframe, plot.width, plot.depth, rng)
		end
	elseif plot.zone == "Square" then
		balloon(town, plot.cframe.Position, 150)
	else
		obsTower(town, plot.cframe.Position, plot.width, 56)
	end
end

-- The battlefield outside the walls -------------------------------------------------------------

local function battlefield(model: Model, rng: Random)
	local field = Build.model("Battlefield", model)
	-- The ridge, its slope and the lowland.
	Props.ground(field, Vector3.new(0, 0, (RIDGE_Z - 900) / 2), Vector2.new(1800, RIDGE_Z + 900), MUD, M.Mud)
	Fort.slope(field, LOW, RIDGE_Z, FOOT_Z, 1800, MUD, M.Mud)
	Props.ground(
		field,
		Vector3.new(0, LOW, (FOOT_Z + 1000) / 2),
		Vector2.new(1800, 1000 - FOOT_Z),
		MUD,
		M.Mud
	)
	-- The road up the slope to the main gate, laid with planks.
	for z = 214, FOOT_Z + 220, 12 do
		Build.part(
			field,
			Vector3.new(14, 0.5, 11),
			CFrame.new(at(0, z) + Vector3.new(0, 0.25, 0))
				* CFrame.Angles(
					math.atan2(-LOW, FOOT_Z - RIDGE_Z) * (if z > RIDGE_Z and z < FOOT_Z then 1 else 0),
					0,
					0
				),
			Palette.Wood,
			M.WoodPlanks
		)
	end

	-- The fort's fire trench along the ridge, the Dominion front and support lines below.
	local trenches = Build.model("Trenches", field)
	trenchLine(trenches, -330, 330, 228, Vector3.new(0, 0, 1), rng)
	trenchLine(trenches, -340, 340, 590, Vector3.new(0, 0, -1), rng)
	trenchLine(trenches, -340, 340, 660, Vector3.new(0, 0, -1), rng)
	for _, x in { -220, 140 } do
		trenchRun(trenches, at(x, 600), at(x, 650), Vector3.new(1, 0, 0))
	end
	-- Dugout shelters behind the support line.
	for _, x in { -260, -120, 120, 260 } do
		local p = at(x, 690)
		Build.part(
			field,
			Vector3.new(16, 6, 10),
			CFrame.new(p + Vector3.new(0, 3, 0)),
			Palette.Timber,
			M.WoodPlanks
		)
		Build.squash(
			Build.ball(field, 1, CFrame.new(p + Vector3.new(0, 6, 0)), MUD, M.Ground),
			Vector3.new(22, 8, 14)
		)
	end
	-- Wire on the slope and in no-man's-land.
	for _, z in { 300, 380, 470, 545 } do
		local x = -320
		while x < 320 do
			local nx = x + rng:NextNumber(40, 70)
			if not (x < 20 and nx > -20) then
				wire(
					field,
					at(x, z + rng:NextNumber(-6, 6)),
					at(math.min(nx, 320), z + rng:NextNumber(-6, 6))
				)
			end
			x = nx + rng:NextNumber(8, 20)
		end
	end
	-- Craters, shattered trees and wreckage.
	for _ = 1, 70 do
		local p = at(rng:NextNumber(-330, 330), rng:NextNumber(FOOT_Z + 6, 570))
		local r = rng:NextNumber(5, 11)
		if clear(p, r) then
			crater(field, p, r, rng)
			table.insert(keepOut, { p.X, p.Z, r })
		end
	end
	for _ = 1, 50 do
		local p = at(rng:NextNumber(-400, 400), rng:NextNumber(260, 760))
		if clear(p, 3) then
			deadTree(field, p, rng)
		end
	end
	landship(field, CFrame.new(at(-120, 500)) * CFrame.Angles(math.rad(-6), math.rad(30), math.rad(8)))
	landship(field, CFrame.new(at(230, 470)) * CFrame.Angles(0, math.rad(-60), math.rad(-5)))
	walker(field, CFrame.new(at(110, 540)) * CFrame.Angles(0, math.rad(200), 0))
	-- Field guns behind the Dominion lines and on the ridge.
	for _, x in { -200, -80, 80, 200 } do
		Props.cannon(field, CFrame.new(at(x, 720)) * CFrame.Angles(0, 0, 0))
	end
	for _, x in { -280, 280 } do
		local p = Vector3.new(x, 0, 160)
		Build.part(field, Vector3.new(16, 3, 4), CFrame.new(p + Vector3.new(0, 1.5, 8)), SANDBAG, M.Fabric)
		Props.cannon(field, CFrame.new(p) * CFrame.Angles(0, math.pi, 0))
	end
	-- The dig site on the ridge to the east, and the fallen forest on the far flanks.
	digSite(field, Vector3.new(300, 0, -60), rng)
	for _ = 1, 40 do
		local p = Vector3.new(rng:NextNumber(-700, 700), 0, rng:NextNumber(-700, -260))
		if math.abs(p.X) > 240 or p.Z < -280 then
			deadTree(field, p, rng)
		end
	end
	for i = 0, 11 do
		local angle = math.pi + i / 11 * math.pi
		local spot = Vector3.new(math.cos(angle) * 820, 0, math.sin(angle) * 760)
		Build.squash(
			Build.ball(field, 1, CFrame.new(spot), Color3.fromRGB(72, 70, 66), M.Rock),
			Vector3.new(300, rng:NextNumber(90, 160), 140)
		)
	end
end

-- PvP bounds: invisible walls around the battlefield.
local function bounds(model: Model)
	for _, s in
		{
			{ Vector3.new(-345, 0, 250), Vector3.new(2, 600, 1040) },
			{ Vector3.new(345, 0, 250), Vector3.new(2, 600, 1040) },
			{ Vector3.new(0, 0, -270), Vector3.new(692, 600, 2) },
			{ Vector3.new(0, 0, 770), Vector3.new(692, 600, 2) },
		}
	do
		local wall =
			Build.part(model, s[2], CFrame.new(s[1]), Palette.Aether, M.ForceField, { Name = "Bounds" })
		Fort.invisible(wall, true)
	end
end

return function(parent: Instance, modeId: string): any
	table.clear(keepOut)
	local fort = Fort.build(parent, {
		name = "HarrowRidge",
		modeId = modeId,
		seed = 8861,
		zoneNames = {
			Square = "Parade Ground",
			Tannery = "Field Hospital",
			Millrace = "Motor Pool",
			Chapel = "Signal Post",
			Garrison = "Ammunition Dump",
			Keep = "Old Citadel",
		},
		look = {
			wall = Color3.fromRGB(116, 112, 104),
			wallMaterial = M.Cobblestone,
			trim = Color3.fromRGB(82, 80, 76),
			ground = MUD,
			groundMaterial = M.Mud,
			street = Color3.fromRGB(110, 84, 60),
			streetMaterial = M.WoodPlanks,
			roof = Color3.fromRGB(64, 68, 64),
			banner = Palette.Concord,
		},
		building = building,
		outerWard = false,
	})
	local south, north = Match.Attackers, Match.Defenders
	local area = Fort.area
	local N, S = Fort.NORTH, Fort.SOUTH
	local hills = {
		at(0, 510),
		at(-200, 625),
		at(220, 560),
		Vector3.new(0, 0, 228),
		Vector3.new(0, 0, 4),
	}
	for _, hill in hills do
		if hill.Z > 200 then
			table.insert(keepOut, { hill.X, hill.Z, 16 })
		end
	end
	table.insert(keepOut, { 0, 700, 70 })
	table.insert(keepOut, { 0, 470, 50 })
	local rng = Random.new(8862)
	battlefield(fort.model, rng)
	if not fort.bastionMode then
		bounds(fort.model)
	end
	local town = fort.town
	-- Sandbag emplacements, shell crates, tents and wire rolls in the fort.
	fort.scatter(nil, 16, 5, function(position, r)
		local yaw = r:NextNumber() * math.pi
		for k = 0, 2 do
			Build.part(
				town,
				Vector3.new(10 - k, 1.4, 3),
				CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0.7 + k * 1.4, 0),
				SANDBAG,
				M.Fabric
			)
		end
	end)
	fort.scatter(nil, 12, 5, function(position, r)
		for k = 0, r:NextInteger(1, 3) do
			Build.part(
				town,
				Vector3.new(4.4, 2.4, 6),
				CFrame.new(position + Vector3.new(r:NextNumber(-1, 1), 1.2 + k * 2.4, 0)),
				OLIVE,
				M.WoodPlanks
			)
		end
	end)
	fort.scatter(nil, 10, 8, function(position, r)
		local yaw = r:NextNumber() * math.pi
		local tent = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
		Props.gableRoof(town, tent * CFrame.new(0, 0.5, 0), 10, 14, Color3.fromRGB(130, 124, 96), 52)
	end)
	fort.scatter(nil, 6, 5, function(position, r)
		Props.cannon(town, CFrame.new(position) * CFrame.Angles(0, r:NextNumber() * math.pi * 2, 0))
	end)

	return {
		id = "HarrowRidge",
		model = fort.model,
		lighting = "ShellSmoke",
		overview = { center = Vector3.new(0, 0, 260), radius = 460, height = 230 },
		spawns = {
			[south] = area(0, 700, N, 70, 8, LOW),
			[north] = area(0, -50, S, 26, 10),
		},
		hills = hills,
		payload = {
			path = {
				at(0, 690),
				at(0, 590),
				at(0, FOOT_Z),
				at(0, 340),
				at(0, RIDGE_Z),
				Vector3.new(0, 0, 200),
				Vector3.new(0, 0, 150),
				Vector3.new(0, 0, 100),
				Vector3.new(0, 0, 43),
				Vector3.new(0, 0, 0),
				Vector3.new(0, 0, -40),
				Vector3.new(0, 0, -84),
			},
			checkpoints = { 5, 9, 12 },
			spawns = {
				{ [south] = area(0, 715, N, 60, 6, LOW), [north] = area(0, 150, S, 26, 10) },
				{ [south] = area(0, 470, N, 40, 10, LOW), [north] = area(0, -50, S, 26, 10) },
				{ [south] = area(0, 176, N, 26, 8), [north] = area(-110, -160, Fort.EAST, 14, 12) },
			},
		},
		wild = {
			giantSpawn = CFrame.new(-60, LOW + 0.4, 520),
			roamMin = Vector3.new(-320, LOW + 0.4, FOOT_Z + 20),
			roamMax = Vector3.new(320, LOW + 0.4, 740),
			wholeMin = Vector3.new(-330, LOW + 0.4, FOOT_Z + 10),
			wholeMax = Vector3.new(330, LOW + 0.4, 750),
			wardenEntry = CFrame.new(-700, LOW + 0.4, 600) * CFrame.Angles(0, -math.pi / 2, 0),
		},
		bastion = fort.bastion,
		cleanup = nil,
	}
end
