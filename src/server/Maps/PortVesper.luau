--!strict
-- Port Vesper: a walled ward of a smoky harbor city, at night. Brick tenements packed shoulder
-- to shoulder with flat roofs to run across, factory chimneys, a clock tower, a festival stage
-- hung with bunting, and the army depot. Past the east wall are the quays, cranes and a
-- steam warship; the rest of the city's lights go on to the west. The Power lights the lamps,
-- which matters more here than anywhere. Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local BRICK = Color3.fromRGB(128, 64, 50)
local DARK_BRICK = Color3.fromRGB(96, 50, 42)
local SOOTY = Color3.fromRGB(60, 58, 62)
local QUAY_X = 330 -- where the quay meets the water, east of town

-- A brick factory chimney with iron bands and a smoking top.
local function chimney(parent: Instance, position: Vector3, height: number, base: number)
	local model = Build.model("Chimney", parent)
	Build.part(
		model,
		Vector3.new(base + 4, 10, base + 4),
		CFrame.new(position + Vector3.new(0, 5, 0)),
		DARK_BRICK,
		M.Brick
	)
	Build.column(model, height, base, position + Vector3.new(0, height / 2, 0), BRICK, M.Brick)
	for y = 20, height - 6, 18 do
		Build.column(model, 1, base + 0.6, position + Vector3.new(0, y, 0), Palette.Iron, M.Metal)
	end
	local top = Build.column(model, 4, base + 1.4, position + Vector3.new(0, height + 1, 0), SOOTY, M.Slate)
	local smoke = Instance.new("Attachment")
	smoke.Position = Vector3.new(2, 0, 0)
	smoke.Parent = top
	Build.smoke(smoke, Color3.fromRGB(50, 48, 52), 6, 14)
end

-- A tenement: three or four brick stories with a flat, walkable roof and lit windows.
local function tenement(town: Model, plot: Fort.Plot, rng: Random)
	Props.house(town, plot.cframe, plot.width, plot.depth, {
		stories = rng:NextInteger(2, 3),
		roof = Palette.RoofSlate,
		plaster = if rng:NextNumber() < 0.6 then BRICK else DARK_BRICK,
		chimney = true,
		flatRoof = rng:NextNumber() < 0.7,
	})
end

-- The festival stage: a raised platform under a proscenium arch with curtains and bunting.
local function stage(parent: Instance, cframe: CFrame)
	local model = Build.model("FestivalStage", parent)
	Build.part(model, Vector3.new(26, 4, 16), cframe * CFrame.new(0, 2, 0), Palette.Wood, M.WoodPlanks)
	for _, x in { -13, 13 } do
		Build.part(model, Vector3.new(3, 22, 3), cframe * CFrame.new(x, 11, 6), Palette.DarkBrass, M.Metal)
	end
	Build.part(model, Vector3.new(30, 4, 3), cframe * CFrame.new(0, 24, 6), Palette.DarkBrass, M.Metal)
	Fort.sign(model, cframe * CFrame.new(0, 24, 4.4), Vector2.new(20, 3), "GRAND FESTIVAL")
	for _, x in { -9, 9 } do
		Build.part(model, Vector3.new(7, 18, 0.4), cframe * CFrame.new(x, 13, 7), Palette.Dominion, M.Fabric)
	end
	for i = 0, 2 do
		local light = Build.part(
			model,
			Vector3.new(1.6, 1.6, 1.6),
			cframe * CFrame.new(-8 + i * 8, 21.5, 4.5),
			Palette.Lamp,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(light, Palette.Lamp, 22, 1.4)
	end
	-- Bunting strung out over the square.
	for i = -3, 3 do
		Build.part(
			model,
			Vector3.new(1.4, 1.8, 0.2),
			cframe * CFrame.new(i * 4, 25, -14 + math.abs(i)),
			if i % 2 == 0 then Palette.Concord else Palette.Ribbon,
			M.Fabric,
			{ CanCollide = false }
		)
	end
	return model
end

-- The army depot: a brick warehouse with a sawtooth roof and loading doors.
local function depot(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Depot", parent)
	Build.part(model, Vector3.new(width, 24, depth), cframe * CFrame.new(0, 12, 0), BRICK, M.Brick)
	for x = -width / 2 + 6, width / 2 - 6, 12 do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.Size = Vector3.new(12, 8, depth)
		wedge.CFrame = cframe * CFrame.new(x, 28, 0) * CFrame.Angles(0, math.pi / 2, 0)
		wedge.Color = SOOTY
		wedge.Material = M.Slate
		wedge.Parent = model
	end
	for x = -width / 2 + 8, width / 2 - 8, 14 do
		Build.part(
			model,
			Vector3.new(9, 12, 0.6),
			cframe * CFrame.new(x, 6, -depth / 2 - 0.3),
			Palette.Gunmetal,
			M.CorrodedMetal
		)
	end
	Props.banner(model, cframe * CFrame.new(0, 23, -depth / 2 - 0.4), Palette.Dominion, 14)
end

-- A clock hall: a brick hall with a lantern-lit clock tower over the door.
local function clockHall(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("ClockHall", parent)
	Build.part(model, Vector3.new(width, 26, depth), cframe * CFrame.new(0, 13, 0), DARK_BRICK, M.Brick)
	Props.gableRoof(model, cframe * CFrame.new(0, 26, 0), width + 2, depth + 2, Palette.RoofSlate, 36)
	local tower =
		Props.tower(model, (cframe * CFrame.new(0, 0, -depth / 2 + 6)).Position, 12, 80, Palette.RoofSlate)
	local face = Build.cylinder(
		tower,
		0.6,
		8,
		cframe * CFrame.new(0, 66, -depth / 2 - 0.3) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Parchment,
		M.SmoothPlastic
	)
	Build.light(face, Palette.Lamp, 16, 0.7)
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		tenement(town, plot, rng)
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			clockHall(town, plot.cframe, plot.width, plot.depth)
		else
			depot(town, plot.cframe, plot.width, plot.depth)
		end
	elseif plot.zone == "Square" then
		Props.tower(town, plot.cframe.Position, plot.width, 70, Palette.RoofSlate)
	else
		chimney(town, plot.cframe.Position, rng:NextNumber(90, 120), plot.width * 0.7)
	end
end

-- A dockside crane: a lattice tower with a jib out over the water.
local function crane(parent: Instance, position: Vector3, yaw: number)
	local model = Build.model("Crane", parent)
	local base = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	for _, x in { -5, 5 } do
		for _, z in { -5, 5 } do
			Build.part(model, Vector3.new(1.4, 60, 1.4), base * CFrame.new(x, 30, z), Palette.Copper, M.Metal)
		end
	end
	for y = 8, 56, 12 do
		Build.part(model, Vector3.new(11, 1, 11), base * CFrame.new(0, y, 0), Palette.Copper, M.Metal)
	end
	Build.part(model, Vector3.new(3, 3, 70), base * CFrame.new(0, 62, -22), Palette.Copper, M.Metal)
	Build.part(model, Vector3.new(8, 8, 10), base * CFrame.new(0, 64, 6), Palette.Gunmetal, M.Metal)
	Build.part(model, Vector3.new(0.4, 30, 0.4), base * CFrame.new(0, 46, -54), Palette.Soot, M.Metal)
	Build.part(model, Vector3.new(4, 3, 4), base * CFrame.new(0, 30, -54), Palette.Iron, M.Metal)
end

-- A steam warship: a long iron hull, a superstructure, funnels and turrets. Bow toward -Z.
local function warship(parent: Instance, cframe: CFrame, length: number)
	local model = Build.model("Warship", parent)
	local beam = length * 0.16
	Build.part(model, Vector3.new(beam, 14, length), cframe * CFrame.new(0, 1, 0), Palette.Gunmetal, M.Metal)
	Build.part(
		model,
		Vector3.new(beam + 0.4, 2, length + 0.4),
		cframe * CFrame.new(0, -5, 0),
		Palette.Dominion,
		M.Metal
	)
	Build.part(
		model,
		Vector3.new(beam * 0.6, 14, length * 0.3),
		cframe * CFrame.new(0, 15, 0.05 * length),
		Palette.Iron,
		M.Metal
	)
	Build.part(
		model,
		Vector3.new(beam * 0.4, 10, length * 0.1),
		cframe * CFrame.new(0, 27, -0.05 * length),
		Palette.Iron,
		M.Metal
	)
	for _, z in { 0.05, 0.16 } do
		local funnel = Build.column(
			model,
			22,
			beam * 0.3,
			(cframe * CFrame.new(0, 31, z * length)).Position,
			SOOTY,
			M.Metal
		)
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(11, 0, 0)
		top.Parent = funnel
		Build.smoke(top, Color3.fromRGB(50, 48, 52), 5, 12)
	end
	for _, z in { -0.36, -0.22, 0.34 } do
		local turret = cframe * CFrame.new(0, 10, z * length)
		Build.column(model, 6, beam * 0.5, turret.Position, Palette.Iron, M.Metal)
		for _, x in { -1.4, 1.4 } do
			Build.cylinder(
				model,
				beam * 0.6,
				1.2,
				turret
					* CFrame.new(x, 1, (if z < 0 then -1 else 1) * beam * 0.4)
					* CFrame.Angles(0, math.pi / 2, 0),
				Palette.Gunmetal,
				M.Metal
			)
		end
	end
	Build.column(model, 50, 1.4, (cframe * CFrame.new(0, 45, -0.1 * length)).Position, Palette.Iron, M.Metal)
end

-- The city around the ward: quays, water and warehouses east; rows of dark blocks west.
local function harbor(model: Model, rng: Random)
	Props.ground(
		model,
		Vector3.new(-235, 0, 0),
		Vector2.new(1130, 1600),
		Color3.fromRGB(84, 80, 78),
		M.Cobblestone
	)
	Build.part(
		model,
		Vector3.new(1000, 4, 1600),
		CFrame.new(QUAY_X + 520, -16, 0),
		Color3.fromRGB(40, 44, 50),
		M.Slate
	)
	workspace.Terrain:FillBlock(
		CFrame.new(QUAY_X + 520, -8, 0),
		Vector3.new(1040, 12, 1600),
		Enum.Material.Water
	)
	Build.part(model, Vector3.new(4, 16, 1600), CFrame.new(QUAY_X + 2, -6, 0), DARK_BRICK, M.Brick)
	-- Piers, cranes, the warship and freighters.
	for _, z in { -300, -120, 60, 240 } do
		Build.part(model, Vector3.new(120, 2, 26), CFrame.new(QUAY_X + 60, 0, z), Palette.Wood, M.WoodPlanks)
		for x = QUAY_X + 8, QUAY_X + 116, 18 do
			for _, dz in { -11, 11 } do
				Build.part(
					model,
					Vector3.new(1.6, 18, 1.6),
					CFrame.new(x, -9, z + dz),
					Palette.Timber,
					M.Wood
				)
			end
		end
	end
	for _, z in { -360, -220, -40, 140, 320 } do
		crane(model, Vector3.new(QUAY_X - 16, 0, z), -math.pi / 2)
	end
	warship(model, CFrame.new(QUAY_X + 150, 0, -30), 240)
	warship(model, CFrame.new(QUAY_X + 420, 0, 300) * CFrame.Angles(0, math.rad(30), 0), 200)
	-- Warehouses along the quay.
	for z = -560, 560, 70 do
		if math.abs(z) > 230 then -- leave the ground before the east breaches clear
			local h = rng:NextNumber(20, 34)
			Build.part(
				model,
				Vector3.new(50, h, 56),
				CFrame.new(QUAY_X - 60, h / 2, z),
				if rng:NextNumber() < 0.5 then BRICK else DARK_BRICK,
				M.Brick
			)
		end
	end
	-- The city to the west and around: blocks with lit windows.
	local blocks = Build.model("CityBlocks", model)
	for gx = -8, 2 do
		for gz = -8, 8 do
			local center = Vector3.new(gx * 80, 0, gz * 80)
			local edge = math.max(math.abs(center.X), math.abs(center.Z))
			if edge > 250 and edge < 720 and center.X < QUAY_X - 100 and rng:NextNumber() < 0.85 then
				local w, d = rng:NextNumber(40, 60), rng:NextNumber(40, 60)
				local h = rng:NextNumber(30, 70)
				Build.part(
					blocks,
					Vector3.new(w, h, d),
					CFrame.new(center + Vector3.new(0, h / 2, 0)),
					if rng:NextNumber() < 0.5 then BRICK else DARK_BRICK,
					M.Brick
				)
				for y = 10, h - 6, 10 do
					if rng:NextNumber() < 0.6 then
						Build.part(
							blocks,
							Vector3.new(w + 0.3, 2.4, d * rng:NextNumber(0.3, 0.8)),
							CFrame.new(center + Vector3.new(0, y, 0)),
							Palette.Lamp,
							M.Neon,
							{ Transparency = 0.35 }
						)
					end
				end
				if rng:NextNumber() < 0.15 then
					chimney(blocks, center + Vector3.new(0, h, 0), rng:NextNumber(30, 50), 5)
				end
			end
		end
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "PortVesper",
		modeId = modeId,
		seed = 6643,
		zoneNames = {
			Square = "Festival Square",
			Tannery = "Ration Lanes",
			Millrace = "Canal Ward",
			Chapel = "Clock Ward",
			Garrison = "Army Depot",
			Keep = "Customs Keep",
		},
		look = {
			wall = DARK_BRICK,
			wallMaterial = M.Brick,
			trim = SOOTY,
			ground = Color3.fromRGB(70, 66, 64),
			groundMaterial = M.Cobblestone,
			street = Color3.fromRGB(92, 88, 86),
			streetMaterial = M.Cobblestone,
			roof = Palette.RoofSlate,
			banner = Palette.Dominion,
		},
		building = building,
	})
	local rng = Random.new(6644)
	harbor(fort.model, rng)
	local town = fort.town
	if fort.free(Vector3.new(44, 0, 142), 12) then
		fort.claim(Vector3.new(44, 0, 142), 13)
		stage(town, CFrame.new(44, 0, 142) * CFrame.Angles(0, Fort.WEST, 0))
	end
	-- Washing lines, handcarts, coal heaps and crates in the lanes.
	fort.scatter(nil, 14, 6, function(position, r)
		Props.clutter(town, CFrame.new(position), r:NextInteger(1, 9999))
	end)
	fort.scatter(nil, 10, 5, function(position, r)
		Build.squash(
			Build.ball(town, 1, CFrame.new(position), Palette.Soot, M.Slate),
			Vector3.new(r:NextNumber(6, 9), r:NextNumber(3, 5), r:NextNumber(6, 9))
		)
	end)
	fort.scatter(nil, 10, 7, function(position, r)
		local yaw = r:NextNumber() * math.pi
		for _, s in { -1, 1 } do
			Build.part(
				town,
				Vector3.new(0.5, 12, 0.5),
				CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.new(s * 6, 6, 0),
				Palette.Timber,
				M.Wood
			)
		end
		for i = -2, 2 do
			Build.part(
				town,
				Vector3.new(2, 3, 0.2),
				CFrame.new(position) * CFrame.Angles(0, yaw, 0) * CFrame.new(i * 2.2, 9.5, 0),
				if i % 2 == 0 then Palette.Parchment else Palette.Ribbon,
				M.Fabric,
				{ CanCollide = false }
			)
		end
	end)
	fort.scatter(nil, 6, 5, function(position)
		Props.lamp(town, position)
	end)
	if fort.bastionMode then
		Props.setLamps(town, false)
	end
	return Fort.info("PortVesper", fort, "HarborNight", function()
		workspace.Terrain:Clear()
	end)
end
