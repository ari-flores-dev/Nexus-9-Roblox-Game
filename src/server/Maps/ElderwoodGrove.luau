--!strict
-- Elderwood Grove: a forest fort among trees so old they tower over the wall. A log palisade
-- encloses rangers' cabins, a sawpit, a mossy shrine and a ring of giant trunks with branch
-- platforms high above the ground, so the Skyhook Rig never runs out of anchors. Outside, the
-- giant forest goes on into the mist. Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local BARK = Color3.fromRGB(92, 66, 50)
local DARK_BARK = Color3.fromRGB(64, 48, 40)
local MOSS = Color3.fromRGB(78, 112, 58)
local CANOPY = Color3.fromRGB(58, 104, 56)
local CANOPY_LIGHT = Color3.fromRGB(96, 140, 70)
local LOG = Color3.fromRGB(122, 86, 58)

-- A giant tree: a thick trunk with root flares, branch platforms and a high canopy.
local function giantTree(parent: Instance, position: Vector3, diameter: number, height: number, rng: Random)
	local model = Build.model("GiantTree", parent)
	Build.column(model, height, diameter, position + Vector3.new(0, height / 2, 0), BARK, M.Wood)
	for i = 0, 4 do
		local angle = i / 5 * math.pi * 2 + rng:NextNumber(0, 0.6)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		Build.part(
			model,
			Vector3.new(diameter * 0.35, diameter * 0.9, diameter * 0.9),
			CFrame.lookAt(position + dir * diameter * 0.5, position + dir * diameter)
				* CFrame.new(0, diameter * 0.2, 0)
				* CFrame.Angles(math.rad(-35), 0, 0),
			DARK_BARK,
			M.Wood
		)
	end
	-- Branches with flat platforms to land on.
	local count = math.floor(height / 45)
	for i = 1, count do
		local y = 40 + (i - 1) * (height - 70) / math.max(1, count - 1)
		local angle = rng:NextNumber() * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local length = diameter * 1.6 + rng:NextNumber(10, 24)
		local root = position + Vector3.new(0, y, 0)
		Build.cylinder(
			model,
			length,
			diameter * 0.28,
			CFrame.lookAt(root + dir * length / 2, root + dir * length) * CFrame.Angles(0, math.pi / 2, 0),
			BARK,
			M.Wood
		)
		Build.part(
			model,
			Vector3.new(14, 1.2, 14),
			CFrame.new(root + dir * (length - 4) + Vector3.new(0, diameter * 0.14 + 0.6, 0)),
			Palette.Wood,
			M.WoodPlanks
		)
		Build.squash(
			Build.ball(
				model,
				1,
				CFrame.new(root + dir * length + Vector3.new(0, 6, 0)),
				if i % 2 == 0 then CANOPY else CANOPY_LIGHT,
				M.Grass,
				{ CastShadow = true }
			),
			Vector3.new(26, 14, 26)
		)
	end
	for i = 0, 5 do
		local angle = i / 6 * math.pi * 2
		local offset = Vector3.new(
			math.cos(angle) * diameter * 1.1,
			height + rng:NextNumber(-6, 10),
			math.sin(angle) * diameter * 1.1
		)
		Build.squash(
			Build.ball(
				model,
				1,
				CFrame.new(position + offset),
				if i % 2 == 0 then CANOPY else CANOPY_LIGHT,
				M.Grass,
				{ CastShadow = true }
			),
			Vector3.new(diameter * 2.2, diameter * 1.1, diameter * 2.2)
		)
	end
	return model
end

-- A log cabin: walls of stacked logs, a mossy roof and a stone chimney.
local function cabin(parent: Instance, cframe: CFrame, width: number, depth: number, tall: boolean)
	local model = Build.model("Cabin", parent)
	local height = if tall then 22 else 14
	for y = 1, height, 2.2 do
		for _, z in { -depth / 2, depth / 2 } do
			Build.cylinder(model, width + 2, 2.4, cframe * CFrame.new(0, y, z), LOG, M.Wood)
		end
		for _, x in { -width / 2, width / 2 } do
			Build.cylinder(
				model,
				depth + 2,
				2.4,
				cframe * CFrame.new(x, y + 1.1, 0) * CFrame.Angles(0, math.pi / 2, 0),
				LOG,
				M.Wood
			)
		end
	end
	Build.part(
		model,
		Vector3.new(width - 1, height, depth - 1),
		cframe * CFrame.new(0, height / 2, 0),
		DARK_BARK,
		M.Wood
	)
	Props.gableRoof(
		model,
		cframe * CFrame.new(0, height + 1, 0) * CFrame.Angles(0, math.pi / 2, 0),
		depth + 3,
		width + 3,
		MOSS,
		34
	)
	Build.part(
		model,
		Vector3.new(4.5, 8, 0.6),
		cframe * CFrame.new(0, 4, -depth / 2 - 1.3),
		Palette.Timber,
		M.WoodPlanks
	)
	for _, x in { -width / 3, width / 3 } do
		Build.part(
			model,
			Vector3.new(3, 3, 0.4),
			cframe * CFrame.new(x, 7, -depth / 2 - 1.3),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.3 }
		)
	end
	local chimney = Build.part(
		model,
		Vector3.new(4, height + 10, 4),
		cframe * CFrame.new(width / 2 + 1, (height + 10) / 2, depth / 4),
		Palette.Stone,
		M.Cobblestone
	)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, (height + 10) / 2, 0)
	top.Parent = chimney
	Build.smoke(top, Color3.fromRGB(110, 110, 104), 2, 5)
end

-- The shrine hollow: a huge broken stump with a lantern-lit shrine inside its arch.
local function shrine(parent: Instance, cframe: CFrame, width: number, depth: number, rng: Random)
	local model = Build.model("Shrine", parent)
	local radius = math.min(width, depth) / 2
	for i = 0, 13 do
		local angle = i / 14 * math.pi * 2
		if i ~= 0 and i ~= 13 then -- leave the front open
			local h = rng:NextNumber(26, 44)
			local dir = Vector3.new(math.sin(angle), 0, -math.cos(angle))
			Build.part(
				model,
				Vector3.new(7, h, 5),
				CFrame.lookAt(cframe.Position + dir * radius, cframe.Position) * CFrame.new(0, h / 2, 0),
				BARK,
				M.Wood
			)
		end
	end
	Build.part(model, Vector3.new(10, 10, 6), cframe * CFrame.new(0, 5, 4), Palette.Stone, M.Cobblestone)
	Props.gableRoof(model, cframe * CFrame.new(0, 10, 4), 12, 8, MOSS, 40)
	local glow =
		Build.ball(model, 2, cframe * CFrame.new(0, 8, -0.5), Palette.Aether, M.Neon, { CanCollide = false })
	Build.light(glow, Palette.Aether, 24, 1)
	for _, x in { -12, 12 } do
		Build.part(
			model,
			Vector3.new(2, 10, 2),
			cframe * CFrame.new(x, 5, -radius + 4),
			Palette.Stone,
			M.Cobblestone
		)
		local lantern = Build.part(
			model,
			Vector3.new(1.6, 2, 1.6),
			cframe * CFrame.new(x, 11, -radius + 4),
			Palette.Lamp,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(lantern, Palette.Lamp, 14, 0.8)
	end
end

-- The ranger longhouse: a long cabin with a watch platform on stilts at each end.
local function longhouse(parent: Instance, cframe: CFrame, width: number, depth: number)
	cabin(parent, cframe, width - 16, depth, true)
	for _, x in { -width / 2 + 5, width / 2 - 5 } do
		for _, dx in { -3, 3 } do
			for _, dz in { -3, 3 } do
				Build.part(
					parent,
					Vector3.new(1.2, 40, 1.2),
					cframe * CFrame.new(x + dx, 20, dz),
					Palette.Timber,
					M.Wood
				)
			end
		end
		Build.part(parent, Vector3.new(10, 1, 10), cframe * CFrame.new(x, 40, 0), Palette.Wood, M.WoodPlanks)
		Props.gableRoof(parent, cframe * CFrame.new(x, 46, 0), 11, 11, MOSS, 36)
	end
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		cabin(town, plot.cframe, plot.width - 2, plot.depth - 2, rng:NextNumber() < 0.4)
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			shrine(town, plot.cframe, plot.width, plot.depth, rng)
		else
			longhouse(town, plot.cframe, plot.width, plot.depth)
		end
	else
		giantTree(town, plot.cframe.Position, plot.width, rng:NextNumber(170, 230), rng)
	end
end

-- The forest outside: giant trunks in every direction, ferns, logs and mist.
local function forest(model: Model, rng: Random)
	Props.ground(model, Vector3.zero, Vector2.new(1600, 1600), Color3.fromRGB(64, 88, 50), M.Grass)
	local woods = Build.model("Woods", model)
	for _ = 1, 46 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(270, 720)
		local spot = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		giantTree(woods, spot, rng:NextNumber(24, 44), rng:NextNumber(200, 320), rng)
	end
	for _ = 1, 90 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(240, 700)
		Props.tree(
			woods,
			Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance),
			rng:NextNumber(1, 2),
			rng:NextNumber() < 0.15
		)
	end
	for _ = 1, 30 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(240, 600)
		local spot = Vector3.new(math.cos(angle) * distance, 2.5, math.sin(angle) * distance)
		Build.cylinder(
			woods,
			rng:NextNumber(30, 60),
			5,
			CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber() * math.pi * 2, 0),
			DARK_BARK,
			M.Wood
		)
	end
end

-- Ferns: a few flattened green blobs.
local function fern(parent: Instance, position: Vector3, rng: Random)
	for _ = 1, 3 do
		Build.squash(
			Build.ball(
				parent,
				1,
				CFrame.new(position + Vector3.new(rng:NextNumber(-2, 2), 0.8, rng:NextNumber(-2, 2))),
				if rng:NextNumber() < 0.5 then MOSS else CANOPY_LIGHT,
				M.Grass,
				{ CanCollide = false }
			),
			Vector3.new(5, 2.4, 5)
		)
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "ElderwoodGrove",
		modeId = modeId,
		seed = 4421,
		zoneNames = {
			Square = "Lodge Clearing",
			Tannery = "Sawpit",
			Millrace = "Fernbrook",
			Chapel = "Shrine Hollow",
			Garrison = "Ranger Camp",
			Keep = "Heartwood Keep",
		},
		look = {
			wall = LOG,
			wallMaterial = M.Wood,
			trim = DARK_BARK,
			ground = Color3.fromRGB(78, 104, 58),
			groundMaterial = M.Grass,
			street = Color3.fromRGB(104, 84, 60),
			streetMaterial = M.Ground,
			roof = MOSS,
			banner = Color3.fromRGB(70, 120, 80),
		},
		building = building,
	})
	local rng = Random.new(4422)
	forest(fort.model, rng)
	local town = fort.town
	-- More giant trunks inside the walls, then ferns, sawn logs and stumps.
	fort.scatter(nil, 6, 12, function(position, r)
		giantTree(town, position, r:NextNumber(14, 18), r:NextNumber(150, 200), r)
	end)
	fort.scatter(nil, 30, 3, function(position, r)
		fern(town, position, r)
	end)
	fort.scatter("Tannery", 6, 6, function(position, r)
		Build.cylinder(
			town,
			r:NextNumber(14, 22),
			3.4,
			CFrame.new(position + Vector3.new(0, 1.7, 0)) * CFrame.Angles(0, r:NextNumber() * math.pi, 0),
			LOG,
			M.Wood
		)
	end)
	fort.scatter(nil, 12, 4, function(position, r)
		Build.column(
			town,
			r:NextNumber(2, 4),
			r:NextNumber(4, 7),
			position + Vector3.new(0, 1, 0),
			BARK,
			M.Wood
		)
	end)
	fort.scatter(nil, 8, 6, function(position, r)
		Props.clutter(town, CFrame.new(position), r:NextInteger(1, 9999))
	end)
	return Fort.info("ElderwoodGrove", fort, "ForestShade")
end
