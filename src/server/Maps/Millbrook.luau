--!strict
-- Millbrook: a farming village in rolling fields, ringed by a timber palisade after the giants
-- came. Thatched cottages, a big red barn, the granary silo and the windmill on the green, which
-- is the tallest thing for miles and the best perch for the Skyhook Rig.
-- Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local THATCH = Color3.fromRGB(200, 164, 92)
local BARN = Color3.fromRGB(150, 54, 44)
local WHEAT = Color3.fromRGB(214, 184, 98)
local FURROW = Color3.fromRGB(96, 74, 50)

-- A windmill: a tapering stone tower, a timber cap and four lattice sails facing -Z.
local function windmill(parent: Instance, cframe: CFrame, height: number)
	local model = Build.model("Windmill", parent)
	local tiers = 6
	for i = 0, tiers - 1 do
		local d = 18 - i * 1.6
		Build.column(
			model,
			height / tiers + 0.2,
			d,
			(cframe * CFrame.new(0, (i + 0.5) * height / tiers, 0)).Position,
			Palette.WallStone,
			M.Cobblestone
		)
	end
	local top = cframe * CFrame.new(0, height, 0)
	Build.part(model, Vector3.new(12, 6, 14), top * CFrame.new(0, 3, 0), Palette.Timber, M.WoodPlanks)
	Props.gableRoof(model, top * CFrame.new(0, 6, 0), 12, 14, THATCH, 38)
	local hub = top * CFrame.new(0, 3, -8)
	Build.cylinder(model, 4, 2.4, hub * CFrame.Angles(0, math.pi / 2, 0), Palette.Iron, M.Metal)
	for i = 0, 3 do
		local arm = hub * CFrame.Angles(0, 0, math.rad(20 + i * 90))
		Build.part(model, Vector3.new(1, 34, 0.8), arm * CFrame.new(0, 17, 0), Palette.Timber, M.Wood)
		Build.part(model, Vector3.new(6, 26, 0.3), arm * CFrame.new(3.6, 20, 0.2), Palette.Canvas, M.Fabric)
	end
	-- A door and a gallery to land on.
	Build.part(model, Vector3.new(4, 8, 1), cframe * CFrame.new(0, 4, -8.6), Palette.Timber, M.WoodPlanks)
	Build.cylinder(
		model,
		1,
		24,
		cframe * CFrame.new(0, height * 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Wood,
		M.WoodPlanks
	)
end

-- A grain silo: a tall corrugated drum with a cone cap and a ladder.
local function silo(parent: Instance, position: Vector3, height: number, diameter: number)
	local model = Build.model("Silo", parent)
	Build.column(
		model,
		height,
		diameter,
		position + Vector3.new(0, height / 2, 0),
		Palette.Concrete,
		M.CorrodedMetal
	)
	for y = 8, height - 4, 10 do
		Build.column(model, 0.8, diameter + 0.6, position + Vector3.new(0, y, 0), Palette.Iron, M.Metal)
	end
	for i = 0, 3 do
		Build.column(
			model,
			3,
			diameter * (1 - i * 0.24),
			position + Vector3.new(0, height + 1.5 + i * 3, 0),
			Palette.RoofTile,
			M.Metal
		)
	end
	Build.part(
		model,
		Vector3.new(2, height, 0.4),
		CFrame.new(position + Vector3.new(0, height / 2, -diameter / 2 - 0.4)),
		Palette.Iron,
		M.Metal
	)
end

-- A haystack: a squat dome of straw.
local function haystack(parent: Instance, position: Vector3, size: number)
	Build.squash(
		Build.ball(parent, size, CFrame.new(position + Vector3.new(0, size * 0.2, 0)), THATCH, M.Grass),
		Vector3.new(size, size * 0.8, size)
	)
end

-- A split-rail fence from `a` to `b`.
local function fence(parent: Instance, a: Vector3, b: Vector3)
	local along = b - a
	local frame = CFrame.lookAt((a + b) / 2, b)
	for _, y in { 1.4, 2.8 } do
		Build.part(
			parent,
			Vector3.new(0.4, 0.4, along.Magnitude),
			frame * CFrame.new(0, y, 0),
			Palette.Wood,
			M.Wood
		)
	end
	for t = 0, along.Magnitude, 8 do
		Build.part(
			parent,
			Vector3.new(0.6, 3.6, 0.6),
			CFrame.new(a + along.Unit * t + Vector3.new(0, 1.8, 0)),
			Palette.Timber,
			M.Wood
		)
	end
end

-- A big red barn: tall walls, a two-pitch roof and a hayloft door.
local function barn(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Barn", parent)
	Build.part(model, Vector3.new(width, 22, depth), cframe * CFrame.new(0, 11, 0), BARN, M.WoodPlanks)
	for _, x in { -width / 2, width / 2 } do
		Build.part(
			model,
			Vector3.new(1, 22, depth + 0.6),
			cframe * CFrame.new(x, 11, 0),
			Palette.Parchment,
			M.Wood
		)
	end
	Props.gableRoof(
		model,
		cframe * CFrame.new(0, 22, 0) * CFrame.Angles(0, math.pi / 2, 0),
		depth + 1,
		width + 2,
		Palette.RoofSlate,
		42
	)
	Build.part(
		model,
		Vector3.new(12, 14, 0.6),
		cframe * CFrame.new(0, 7, -depth / 2 - 0.3),
		Palette.Timber,
		M.WoodPlanks
	)
	for _, s in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(0.6, 17, 0.4),
			cframe * CFrame.new(0, 7, -depth / 2 - 0.7) * CFrame.Angles(0, 0, s * math.rad(40)),
			Palette.Parchment,
			M.Wood
		)
	end
	Build.part(
		model,
		Vector3.new(6, 6, 0.6),
		cframe * CFrame.new(0, 26, -depth / 2 - 0.3),
		Palette.Soot,
		M.WoodPlanks
	)
	return model
end

-- A small stone chapel with a steep roof and a bell-cote.
local function chapel(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Chapel", parent)
	Build.part(
		model,
		Vector3.new(width, 22, depth),
		cframe * CFrame.new(0, 11, 0),
		Palette.WallStone,
		M.Cobblestone
	)
	Props.gableRoof(model, cframe * CFrame.new(0, 22, 0), width + 2, depth + 2, Palette.RoofSlate, 48)
	Build.part(
		model,
		Vector3.new(8, 14, 8),
		cframe * CFrame.new(0, 40, -depth / 2 + 6),
		Palette.WallStone,
		M.Cobblestone
	)
	Build.part(
		model,
		Vector3.new(10, 1.6, 10),
		cframe * CFrame.new(0, 47.5, -depth / 2 + 6),
		Palette.RoofSlate,
		M.Slate
	)
	for z = -depth / 2 + 10, depth / 2 - 8, 10 do
		for _, x in { -width / 2 - 0.2, width / 2 + 0.2 } do
			Build.part(
				model,
				Vector3.new(0.4, 9, 3),
				cframe * CFrame.new(x, 12, z),
				Palette.Lamp,
				M.Glass,
				{ Transparency = 0.3 }
			)
		end
	end
	Build.part(
		model,
		Vector3.new(6, 10, 0.6),
		cframe * CFrame.new(0, 5, -depth / 2 - 0.3),
		Palette.Timber,
		M.WoodPlanks
	)
end

-- A timber lookout on stilts with a ladder and a roofed platform.
local function lookout(parent: Instance, cframe: CFrame, height: number)
	local model = Build.model("Lookout", parent)
	for _, x in { -5, 5 } do
		for _, z in { -5, 5 } do
			Build.part(
				model,
				Vector3.new(1.4, height, 1.4),
				cframe * CFrame.new(x, height / 2, z),
				Palette.Timber,
				M.Wood
			)
		end
	end
	for y = 12, height - 6, 14 do
		for _, r in { 0, math.pi / 2 } do
			Build.part(
				model,
				Vector3.new(0.6, 0.6, 15),
				cframe * CFrame.new(0, y, 0) * CFrame.Angles(0, r + math.pi / 4, 0),
				Palette.Wood,
				M.Wood
			)
		end
	end
	Build.part(model, Vector3.new(14, 1, 14), cframe * CFrame.new(0, height, 0), Palette.Wood, M.WoodPlanks)
	Build.part(
		model,
		Vector3.new(14, 3, 1),
		cframe * CFrame.new(0, height + 2, 7),
		Palette.Wood,
		M.WoodPlanks
	)
	Props.gableRoof(model, cframe * CFrame.new(0, height + 8, 0), 15, 15, THATCH, 34)
end

local function cottage(town: Model, plot: Fort.Plot, rng: Random)
	Props.house(town, plot.cframe, plot.width, plot.depth, {
		stories = 1,
		roof = THATCH,
		plaster = if rng:NextNumber() < 0.5 then Palette.Plaster else Color3.fromRGB(224, 206, 170),
		chimney = true,
	})
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		if plot.zone == "Garrison" then
			barn(town, plot.cframe, plot.width, plot.depth)
		else
			cottage(town, plot, rng)
		end
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			chapel(town, plot.cframe, plot.width, plot.depth)
		else
			barn(town, plot.cframe, plot.width, plot.depth)
		end
	elseif plot.zone == "Square" then
		windmill(town, plot.cframe, 66)
	elseif plot.zone == "Tannery" or plot.zone == "Millrace" then
		silo(town, plot.cframe.Position, 70, plot.width)
	else
		lookout(town, plot.cframe, 52)
	end
end

-- Patchwork fields, hedges, farmhouses and low hills around the palisade.
local function countryside(model: Model, rng: Random)
	Props.ground(model, Vector3.zero, Vector2.new(1600, 1600), Palette.Grass, M.Grass)
	local fields = Build.model("Fields", model)
	for gx = -5, 5 do
		for gz = -5, 5 do
			local center = Vector3.new(gx * 110, 0, gz * 110)
			local edge = math.max(math.abs(center.X), math.abs(center.Z))
			if edge > 250 and edge < 640 then
				local kind = rng:NextInteger(1, 3)
				local rotation = CFrame.Angles(0, if rng:NextNumber() < 0.5 then 0 else math.pi / 2, 0)
				if kind == 1 then
					for s = -4, 4 do
						Build.part(
							fields,
							Vector3.new(100, 0.4, 7),
							CFrame.new(center) * rotation * CFrame.new(0, 0.2, s * 11),
							if s % 2 == 0 then WHEAT else Color3.fromRGB(190, 160, 80),
							M.Grass
						)
					end
				elseif kind == 2 then
					for s = -6, 6 do
						Build.part(
							fields,
							Vector3.new(100, 0.6, 3),
							CFrame.new(center) * rotation * CFrame.new(0, 0.3, s * 7.5),
							FURROW,
							M.Ground
						)
					end
				else
					for _ = 1, 5 do
						haystack(
							fields,
							center + Vector3.new(rng:NextNumber(-40, 40), 0, rng:NextNumber(-40, 40)),
							rng:NextNumber(8, 12)
						)
					end
				end
				fence(fields, center + Vector3.new(-54, 0, -54), center + Vector3.new(54, 0, -54))
			end
		end
	end
	for _ = 1, 10 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(300, 560)
		local spot = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		Props.house(model, CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0), 24, 18, {
			stories = 1,
			roof = THATCH,
			chimney = true,
		})
	end
	for _ = 1, 70 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(260, 700)
		Props.tree(
			model,
			Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance),
			rng:NextNumber(1, 1.7),
			rng:NextNumber() < 0.3
		)
	end
	for i = 0, 13 do
		local angle = i / 14 * math.pi * 2
		local spot = Vector3.new(math.cos(angle) * 760, 0, math.sin(angle) * 760)
		local height = rng:NextNumber(60, 120)
		Build.squash(
			Build.ball(
				model,
				1,
				CFrame.lookAt(spot, Vector3.zero) * CFrame.new(0, -height * 0.2, 0),
				Color3.fromRGB(96, 128, 76),
				M.Grass
			),
			Vector3.new(320, height * 1.6, 200)
		)
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "Millbrook",
		modeId = modeId,
		seed = 2207,
		zoneNames = {
			Square = "Windmill Green",
			Tannery = "Granary Row",
			Millrace = "Brook Mill",
			Chapel = "Old Chapel",
			Garrison = "Barn Yard",
			Keep = "Reeve's Hall",
		},
		look = {
			wall = Color3.fromRGB(116, 82, 54),
			wallMaterial = M.WoodPlanks,
			trim = Palette.Timber,
			ground = Color3.fromRGB(110, 140, 74),
			groundMaterial = M.Grass,
			street = Color3.fromRGB(128, 104, 74),
			streetMaterial = M.Ground,
			roof = THATCH,
			banner = Palette.Concord,
		},
		building = building,
	})
	local rng = Random.new(2208)
	countryside(fort.model, rng)
	local town = fort.town
	-- The village: hay, carts, vegetable plots, a well and fences.
	fort.scatter(nil, 26, 6, function(position, r)
		haystack(town, position, r:NextNumber(6, 9))
	end)
	fort.scatter(nil, 14, 6, function(position, r)
		Props.clutter(town, CFrame.new(position), r:NextInteger(1, 9999))
	end)
	fort.scatter(nil, 8, 12, function(position, r)
		for s = -3, 3 do
			Build.part(
				town,
				Vector3.new(18, 0.6, 2),
				CFrame.new(position)
					* CFrame.Angles(0, r:NextNumber() * math.pi, 0)
					* CFrame.new(0, 0.4, s * 3.4),
				FURROW,
				M.Ground
			)
		end
	end)
	fort.scatter("Square", 1, 5, function(position)
		Build.column(town, 3, 8, position + Vector3.new(0, 1.5, 0), Palette.WallStone, M.Cobblestone)
		for _, x in { -3.4, 3.4 } do
			Build.part(
				town,
				Vector3.new(0.6, 8, 0.6),
				CFrame.new(position + Vector3.new(x, 4, 0)),
				Palette.Timber,
				M.Wood
			)
		end
		Props.gableRoof(town, CFrame.new(position + Vector3.new(0, 8, 0)), 8, 4, THATCH, 34)
	end)
	fort.scatter(nil, 8, 10, function(position, r)
		Props.tree(town, position, r:NextNumber(0.9, 1.3), r:NextNumber() < 0.4)
	end)
	return Fort.info("Millbrook", fort, "HarvestNoon")
end
