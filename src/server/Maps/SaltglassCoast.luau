--!strict
-- Saltglass Coast: a sea fort on a white-sand shore. Whitewashed houses with blue roofs, salt
-- pans glittering in the sun, net lofts, a gun battery and a striped lighthouse on the point.
-- Beyond the south wall the beach runs down to the open sea, where a pier and a few ships
-- ride at anchor; chalk cliffs close in the land side. Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local SAND = Color3.fromRGB(222, 204, 160)
local LIMESTONE = Color3.fromRGB(214, 204, 176)
local WHITEWASH = Color3.fromRGB(240, 236, 226)
local SEA_ROOF = Color3.fromRGB(58, 112, 140)
local HULL = Color3.fromRGB(74, 52, 40)
local SALT = Color3.fromRGB(246, 246, 240)
local SEA_Z = 360 -- where the beach meets the water

-- A lighthouse: a tapering striped tower, a lantern room with a gallery, and a beam light.
local function lighthouse(parent: Instance, position: Vector3, height: number, base: number)
	local model = Build.model("Lighthouse", parent)
	local bands = 8
	for i = 0, bands - 1 do
		Build.column(
			model,
			height / bands + 0.1,
			base * (1 - i * 0.05),
			position + Vector3.new(0, (i + 0.5) * height / bands, 0),
			if i % 2 == 0 then WHITEWASH else Palette.Dominion,
			M.SmoothPlastic
		)
	end
	local top = position + Vector3.new(0, height, 0)
	Build.column(model, 1.2, base * 0.9, top + Vector3.new(0, 0.6, 0), Palette.Iron, M.Metal)
	local lamp = Build.column(
		model,
		8,
		base * 0.5,
		top + Vector3.new(0, 5, 0),
		Palette.Lamp,
		M.Glass,
		{ Transparency = 0.2 }
	)
	Build.light(lamp, Palette.Lamp, 60, 2)
	for i = 0, 5 do
		Build.column(
			model,
			2,
			base * 0.5 * (1 - i / 6) + 0.5,
			top + Vector3.new(0, 10 + i * 2, 0),
			Palette.Soot,
			M.Metal
		)
	end
	Build.part(
		model,
		Vector3.new(4, 7, 1),
		CFrame.new(position + Vector3.new(0, 3.5, -base / 2)),
		Palette.Timber,
		M.WoodPlanks
	)
end

-- A whitewashed house with a sea-blue roof.
local function whiteHouse(town: Model, plot: Fort.Plot, rng: Random)
	Props.house(town, plot.cframe, plot.width, plot.depth, {
		stories = rng:NextInteger(1, 2),
		roof = if rng:NextNumber() < 0.7 then SEA_ROOF else Palette.RoofTile,
		plaster = WHITEWASH,
		chimney = rng:NextNumber() < 0.5,
		flatRoof = rng:NextNumber() < 0.35,
	})
end

-- The salt store: a long, low warehouse with big doors.
local function saltStore(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("SaltStore", parent)
	Build.part(model, Vector3.new(width, 20, depth), cframe * CFrame.new(0, 10, 0), LIMESTONE, M.Limestone)
	Props.gableRoof(model, cframe * CFrame.new(0, 20, 0), width + 2, depth + 2, SEA_ROOF, 28)
	for z = -depth / 2 + 10, depth / 2 - 10, 20 do
		Build.part(
			model,
			Vector3.new(0.6, 14, 10),
			cframe * CFrame.new(width / 2 + 0.3, 7, z),
			Palette.Wood,
			M.WoodPlanks
		)
	end
	for _, s in { -1, 1 } do
		Build.part(model, Vector3.new(8, 4, 8), cframe * CFrame.new(width / 2 + 5, 2, s * 12), SALT, M.Sand)
	end
end

-- The coast battery: a casemate with a walkable gun deck and three guns facing the sea.
local function battery(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Battery", parent)
	Build.part(model, Vector3.new(width, 18, depth), cframe * CFrame.new(0, 9, 0), LIMESTONE, M.Limestone)
	Build.part(
		model,
		Vector3.new(width + 2, 1.2, depth + 2),
		cframe * CFrame.new(0, 18.6, 0),
		Palette.Stone,
		M.Slate
	)
	for _, x in { -width / 2 + 0.5, width / 2 - 0.5 } do
		Build.part(model, Vector3.new(1, 4, depth + 2), cframe * CFrame.new(x, 21, 0), LIMESTONE, M.Limestone)
	end
	Build.part(
		model,
		Vector3.new(width + 2, 4, 1),
		cframe * CFrame.new(0, 21, -depth / 2 - 0.5),
		LIMESTONE,
		M.Limestone
	)
	for _, x in { -18, 0, 18 } do
		Props.cannon(model, cframe * CFrame.new(x, 19.2, -depth / 2 + 6))
	end
	for x = -width / 2 + 8, width / 2 - 8, 10 do
		Build.part(
			model,
			Vector3.new(4, 6, 0.4),
			cframe * CFrame.new(x, 8, -depth / 2 - 0.2),
			Palette.Soot,
			M.Slate
		)
	end
end

-- A net loft: a tall timber rack hung with fishing nets, with a platform on top.
local function netLoft(parent: Instance, position: Vector3, size: number, height: number)
	local model = Build.model("NetLoft", parent)
	for _, x in { -size / 2, size / 2 } do
		for _, z in { -size / 2, size / 2 } do
			Build.part(
				model,
				Vector3.new(1.2, height, 1.2),
				CFrame.new(position + Vector3.new(x, height / 2, z)),
				Palette.Timber,
				M.Wood
			)
		end
	end
	for y = 10, height - 4, 10 do
		Build.part(
			model,
			Vector3.new(size, 0.4, size),
			CFrame.new(position + Vector3.new(0, y, 0)),
			Palette.Wood,
			M.WoodPlanks
		)
		Build.part(
			model,
			Vector3.new(size - 1, 8, 0.2),
			CFrame.new(position + Vector3.new(0, y - 4.5, 0)),
			Color3.fromRGB(120, 130, 110),
			M.Fabric,
			{ Transparency = 0.35, CanCollide = false }
		)
	end
	Props.gableRoof(model, CFrame.new(position + Vector3.new(0, height, 0)), size + 1, size + 1, SEA_ROOF, 34)
end

-- A three-masted ship riding at anchor, hull along the cframe's Z axis.
local function ship(parent: Instance, cframe: CFrame, length: number)
	local model = Build.model("Ship", parent)
	Build.part(
		model,
		Vector3.new(length * 0.24, 12, length),
		cframe * CFrame.new(0, 2, 0),
		HULL,
		M.WoodPlanks
	)
	Build.part(
		model,
		Vector3.new(length * 0.2, 4, length * 0.3),
		cframe * CFrame.new(0, 10, length * 0.33),
		HULL,
		M.WoodPlanks
	)
	local bow = Instance.new("WedgePart")
	bow.Anchored = true
	bow.Size = Vector3.new(length * 0.24, 12, length * 0.16)
	bow.CFrame = cframe * CFrame.new(0, 2, -length * 0.58) * CFrame.Angles(0, math.pi, 0)
	bow.Color = HULL
	bow.Material = M.WoodPlanks
	bow.Parent = model
	for i, z in { -0.28, 0, 0.26 } do
		local h = if i == 2 then 70 else 56
		Build.column(
			model,
			h,
			1.6,
			(cframe * CFrame.new(0, 8 + h / 2, z * length)).Position,
			Palette.Timber,
			M.Wood
		)
		for y = 0, 2 do
			local width = length * 0.34 * (1 - y * 0.2)
			Build.part(
				model,
				Vector3.new(width, 12, 0.4),
				cframe * CFrame.new(0, 20 + y * 15, z * length),
				Palette.Canvas,
				M.Fabric
			)
		end
	end
end

-- The shore: beach, sea, cliffs, a pier and ships.
local function shore(model: Model, rng: Random)
	Props.ground(model, Vector3.new(0, 0, -180), Vector2.new(1600, 1080), SAND, M.Sand)
	-- The beach slopes gently into the sea.
	Fort.slope(model, -12, SEA_Z, SEA_Z + 60, 1600, SAND, M.Sand)
	Build.part(
		model,
		Vector3.new(1600, 4, 1000),
		CFrame.new(0, -14, SEA_Z + 560),
		Color3.fromRGB(150, 140, 110),
		M.Sand
	)
	workspace.Terrain:FillBlock(
		CFrame.new(0, -6, SEA_Z + 520),
		Vector3.new(1600, 12, 1080),
		Enum.Material.Water
	)
	-- The pier, from the main gate out over the water.
	local pier = Build.model("Pier", model)
	Build.part(pier, Vector3.new(16, 1.4, 260), CFrame.new(0, 1, SEA_Z + 20), Palette.Wood, M.WoodPlanks)
	for z = SEA_Z - 100, SEA_Z + 140, 16 do
		for _, x in { -7, 7 } do
			Build.part(pier, Vector3.new(1.4, 18, 1.4), CFrame.new(x, -8, z), Palette.Timber, M.Wood)
		end
	end
	Build.part(pier, Vector3.new(50, 1.4, 20), CFrame.new(0, 1, SEA_Z + 150), Palette.Wood, M.WoodPlanks)
	ship(model, CFrame.new(-140, -2, SEA_Z + 200) * CFrame.Angles(0, math.rad(80), 0), 120)
	ship(model, CFrame.new(90, -2, SEA_Z + 190) * CFrame.Angles(0, math.rad(-70), 0), 100)
	ship(model, CFrame.new(420, -2, SEA_Z + 420) * CFrame.Angles(0, math.rad(20), 0), 140)
	-- Rowboats pulled up on the sand.
	for _ = 1, 10 do
		local spot = Vector3.new(rng:NextNumber(-500, 500), 1, rng:NextNumber(SEA_Z - 90, SEA_Z - 20))
		if math.abs(spot.X) > 30 then
			Build.part(
				model,
				Vector3.new(5, 2, 14),
				CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber() * math.pi, math.rad(8)),
				HULL,
				M.WoodPlanks
			)
		end
	end
	-- Chalk cliffs and dunes around the land side.
	for i = 0, 18 do
		local angle = math.pi + i / 18 * math.pi -- the northern half
		local spot = Vector3.new(math.cos(angle) * 640, 0, math.sin(angle) * 560)
		local h = rng:NextNumber(90, 170)
		Build.part(
			model,
			Vector3.new(220, h, 90),
			CFrame.lookAt(spot, Vector3.new(0, 0, 0))
				* CFrame.new(0, h / 2 - 10, 0)
				* CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, 0),
			Color3.fromRGB(226, 222, 206),
			M.Limestone
		)
		Build.part(
			model,
			Vector3.new(222, 4, 92),
			CFrame.lookAt(spot, Vector3.new(0, 0, 0)) * CFrame.new(0, h - 10, 0),
			Color3.fromRGB(110, 140, 80),
			M.Grass
		)
	end
	for _ = 1, 20 do
		local spot = Vector3.new(rng:NextNumber(-560, 560), 0, rng:NextNumber(-400, SEA_Z - 120))
		if math.max(math.abs(spot.X), math.abs(spot.Z)) > 250 then
			Build.squash(
				Build.ball(model, 1, CFrame.new(spot), SAND, M.Sand),
				Vector3.new(rng:NextNumber(40, 90), rng:NextNumber(10, 20), rng:NextNumber(30, 60))
			)
		end
	end
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		whiteHouse(town, plot, rng)
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			saltStore(town, plot.cframe, plot.width, plot.depth)
		else
			battery(town, plot.cframe, plot.width, plot.depth)
		end
	elseif plot.zone == "Chapel" then
		lighthouse(town, plot.cframe.Position, 120, plot.width)
	elseif plot.zone == "Square" then
		Props.tower(town, plot.cframe.Position, plot.width, 64, SEA_ROOF)
	elseif plot.zone == "Garrison" then
		-- A signal mast with yardarms.
		Build.column(town, 90, 2, plot.cframe.Position + Vector3.new(0, 45, 0), Palette.Timber, M.Wood)
		for _, y in { 50, 70, 86 } do
			Build.part(
				town,
				Vector3.new(24 - y / 8, 1, 1),
				CFrame.new(plot.cframe.Position + Vector3.new(0, y, 0)),
				Palette.Timber,
				M.Wood
			)
		end
		Build.part(
			town,
			Vector3.new(8, 1, 8),
			CFrame.new(plot.cframe.Position + Vector3.new(0, 60, 0)),
			Palette.Wood,
			M.WoodPlanks
		)
	else
		netLoft(town, plot.cframe.Position, plot.width, 48)
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "SaltglassCoast",
		modeId = modeId,
		seed = 5531,
		zoneNames = {
			Square = "Market Steps",
			Tannery = "Salt Pans",
			Millrace = "Net Lofts",
			Chapel = "Lighthouse Point",
			Garrison = "Coast Battery",
			Keep = "Sea Keep",
		},
		look = {
			wall = LIMESTONE,
			wallMaterial = M.Limestone,
			trim = Color3.fromRGB(176, 166, 140),
			ground = SAND,
			groundMaterial = M.Sand,
			street = Color3.fromRGB(196, 184, 150),
			streetMaterial = M.Cobblestone,
			roof = SEA_ROOF,
			banner = Palette.Ribbon,
		},
		building = building,
	})
	local rng = Random.new(5532)
	shore(fort.model, rng)
	local town = fort.town
	-- Salt pans: shallow white squares with timber edges.
	fort.scatter("Tannery", 8, 9, function(position)
		Build.part(
			town,
			Vector3.new(16, 0.6, 16),
			CFrame.new(position + Vector3.new(0, 0.3, 0)),
			SALT,
			M.Sand
		)
		for _, s in { -1, 1 } do
			Build.part(
				town,
				Vector3.new(17, 1, 1),
				CFrame.new(position + Vector3.new(0, 0.5, s * 8)),
				Palette.Wood,
				M.Wood
			)
			Build.part(
				town,
				Vector3.new(1, 1, 17),
				CFrame.new(position + Vector3.new(s * 8, 0.5, 0)),
				Palette.Wood,
				M.Wood
			)
		end
	end)
	-- Upturned boats, anchors, rope coils and crates.
	fort.scatter(nil, 10, 6, function(position, r)
		Build.part(
			town,
			Vector3.new(5, 2.4, 14),
			CFrame.new(position + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, r:NextNumber() * math.pi, 0),
			HULL,
			M.WoodPlanks
		)
	end)
	fort.scatter(nil, 14, 6, function(position, r)
		Props.clutter(town, CFrame.new(position), r:NextInteger(1, 9999))
	end)
	fort.scatter(nil, 8, 6, function(position, r)
		Props.stall(town, CFrame.new(position) * CFrame.Angles(0, r:NextNumber() * math.pi * 2, 0), SEA_ROOF)
	end)
	return Fort.info("SaltglassCoast", fort, "SeaBreeze", function()
		workspace.Terrain:Clear()
	end)
end
