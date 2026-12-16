--!strict
-- Ashen March: a sandstone caravan fort in a desert that something enormous walked across.
-- Flat-roofed adobe houses, domes, wind-catcher towers and a cistern inside; outside, dunes,
-- red mesas and the half-buried bones of giants larger than any alive, ribs arching out of the
-- sand like bridges. Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local SAND = Color3.fromRGB(222, 190, 136)
local SANDSTONE = Color3.fromRGB(200, 160, 110)
local ADOBE = Color3.fromRGB(214, 176, 128)
local TERRACOTTA = Color3.fromRGB(184, 98, 62)
local BONE = Color3.fromRGB(226, 216, 190)
local MESA = Color3.fromRGB(176, 96, 64)
local AWNING = Color3.fromRGB(160, 60, 50)

-- An adobe house: a flat-roofed block with a parapet, protruding roof beams and a dome or
-- a rooftop shade on some.
local function adobe(parent: Instance, cframe: CFrame, width: number, depth: number, rng: Random)
	local model = Build.model("Adobe", parent)
	local h = if rng:NextNumber() < 0.5 then 16 else 26
	Build.part(model, Vector3.new(width, h, depth), cframe * CFrame.new(0, h / 2, 0), ADOBE, M.Sandstone)
	for _, sz in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(width, 2.4, 1),
			cframe * CFrame.new(0, h + 1.2, sz * (depth / 2 - 0.5)),
			ADOBE,
			M.Sandstone
		)
	end
	for _, sx in { -1, 1 } do
		Build.part(
			model,
			Vector3.new(1, 2.4, depth),
			cframe * CFrame.new(sx * (width / 2 - 0.5), h + 1.2, 0),
			ADOBE,
			M.Sandstone
		)
	end
	for x = -width / 2 + 3, width / 2 - 3, 4 do
		Build.cylinder(
			model,
			3,
			0.8,
			cframe * CFrame.new(x, h - 3, -depth / 2 - 1) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Timber,
			M.Wood
		)
	end
	Build.part(
		model,
		Vector3.new(4.5, 8, 0.5),
		cframe * CFrame.new(0, 4, -depth / 2 - 0.2),
		Palette.Timber,
		M.WoodPlanks
	)
	Build.part(
		model,
		Vector3.new(10, 0.4, 5),
		cframe * CFrame.new(0, 9, -depth / 2 - 2.5) * CFrame.Angles(math.rad(12), 0, 0),
		AWNING,
		M.Fabric
	)
	for _, x in { -width / 3, width / 3 } do
		Build.part(
			model,
			Vector3.new(2.6, 3.6, 0.4),
			cframe * CFrame.new(x, h - 7, -depth / 2 - 0.2),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.35 }
		)
	end
	if rng:NextNumber() < 0.4 then
		Build.ball(model, math.min(width, depth) * 0.6, cframe * CFrame.new(0, h, 0), TERRACOTTA, M.Slate)
	elseif rng:NextNumber() < 0.6 then
		for _, x in { -width / 4, width / 4 } do
			for _, z in { -depth / 4, depth / 4 } do
				Build.part(
					model,
					Vector3.new(0.5, 7, 0.5),
					cframe * CFrame.new(x, h + 3.5, z),
					Palette.Timber,
					M.Wood
				)
			end
		end
		Build.part(
			model,
			Vector3.new(width / 2 + 2, 0.4, depth / 2 + 2),
			cframe * CFrame.new(0, h + 7, 0),
			Palette.Canvas,
			M.Fabric
		)
	end
end

-- A wind-catcher: a tall square tower with vents near the top and a flat cap.
local function windcatcher(parent: Instance, position: Vector3, size: number, height: number)
	local model = Build.model("Windcatcher", parent)
	Build.part(
		model,
		Vector3.new(size, height, size),
		CFrame.new(position + Vector3.new(0, height / 2, 0)),
		SANDSTONE,
		M.Sandstone
	)
	for i = 0, 3 do
		local yaw = i * math.pi / 2
		for k = -1, 1 do
			Build.part(
				model,
				Vector3.new(size * 0.18, 10, 0.6),
				CFrame.new(position + Vector3.new(0, height - 7, 0))
					* CFrame.Angles(0, yaw, 0)
					* CFrame.new(k * size * 0.28, 0, -size / 2 - 0.1),
				Palette.Soot,
				M.Slate
			)
		end
	end
	Build.part(
		model,
		Vector3.new(size + 2, 2, size + 2),
		CFrame.new(position + Vector3.new(0, height + 1, 0)),
		TERRACOTTA,
		M.Slate
	)
	for y = 14, height - 14, 14 do
		Build.part(
			model,
			Vector3.new(size + 1, 1, size + 1),
			CFrame.new(position + Vector3.new(0, y, 0)),
			TERRACOTTA,
			M.Sandstone
		)
	end
end

-- A domed hall on a square base, with an arcade along the front.
local function domedHall(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("DomedHall", parent)
	Build.part(model, Vector3.new(width, 26, depth), cframe * CFrame.new(0, 13, 0), SANDSTONE, M.Sandstone)
	Build.ball(
		model,
		math.min(width, depth) * 0.9,
		cframe * CFrame.new(0, 26, 0),
		Color3.fromRGB(70, 130, 140),
		M.Slate
	)
	for _, z in { -depth / 2 + 8, depth / 2 - 8 } do
		Build.ball(model, 12, cframe * CFrame.new(0, 26, z), TERRACOTTA, M.Slate)
	end
	for x = -width / 2 + 4, width / 2 - 4, 6 do
		Build.part(
			model,
			Vector3.new(1.6, 14, 1.6),
			cframe * CFrame.new(x, 7, -depth / 2 - 4),
			SANDSTONE,
			M.Sandstone
		)
	end
	Build.part(
		model,
		Vector3.new(width, 2, 6),
		cframe * CFrame.new(0, 15, -depth / 2 - 3),
		SANDSTONE,
		M.Sandstone
	)
end

-- The outpost barracks: a long two-tier block with a rooftop terrace and crenellations.
local function outpost(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Outpost", parent)
	Build.part(model, Vector3.new(width, 20, depth), cframe * CFrame.new(0, 10, 0), SANDSTONE, M.Sandstone)
	Build.part(
		model,
		Vector3.new(width * 0.5, 12, depth * 0.7),
		cframe * CFrame.new(width * 0.2, 26, 0),
		ADOBE,
		M.Sandstone
	)
	for x = -width / 2 + 2, width / 2 - 2, 5 do
		Build.part(
			model,
			Vector3.new(2.4, 3, 2.4),
			cframe * CFrame.new(x, 21.5, -depth / 2 + 1.2),
			SANDSTONE,
			M.Sandstone
		)
	end
	for x = -width / 2 + 8, width / 2 - 8, 12 do
		Build.part(
			model,
			Vector3.new(3, 6, 0.4),
			cframe * CFrame.new(x, 10, -depth / 2 - 0.2),
			Palette.Soot,
			M.Slate
		)
	end
	Props.banner(model, cframe * CFrame.new(-width / 4, 19, -depth / 2 - 0.4), AWNING, 12)
end

-- A giant's skeleton half-buried in the sand: a spine, arching ribs and a skull.
local function skeleton(parent: Instance, cframe: CFrame, scale: number, rng: Random)
	local model = Build.model("GiantBones", parent)
	local length = 160 * scale
	for i = 0, 15 do
		local z = -length / 2 + i * length / 15
		Build.ball(model, 8 * scale, cframe * CFrame.new(0, 2 * scale, z), BONE, M.Limestone)
	end
	for i = 0, 7 do
		local z = -length * 0.35 + i * length * 0.06
		for _, s in { -1, 1 } do
			-- Each rib: three segments curving up and over.
			local base = cframe * CFrame.new(0, 2 * scale, z)
			for k = 0, 2 do
				local angle = math.rad(10 + k * 32)
				Build.part(
					model,
					Vector3.new(3 * scale, 26 * scale, 3 * scale),
					base
						* CFrame.Angles(0, 0, s * angle)
						* CFrame.new(0, 13 * scale + k * 22 * scale, 0)
						* CFrame.Angles(0, 0, s * math.rad(k * 8)),
					BONE,
					M.Limestone
				)
			end
		end
	end
	local skull = cframe
		* CFrame.new(0, 10 * scale, -length / 2 - 18 * scale)
		* CFrame.Angles(
			math.rad(rng:NextNumber(-20, 10)),
			rng:NextNumber(-0.4, 0.4),
			math.rad(rng:NextNumber(-25, 25))
		)
	Build.ball(model, 34 * scale, skull, BONE, M.Limestone)
	for _, x in { -7, 7 } do
		Build.ball(
			model,
			9 * scale,
			skull * CFrame.new(x * scale, 2 * scale, -14 * scale),
			Palette.Soot,
			M.Slate
		)
	end
	Build.part(
		model,
		Vector3.new(24 * scale, 8 * scale, 20 * scale),
		skull * CFrame.new(0, -14 * scale, -6 * scale),
		BONE,
		M.Limestone
	)
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		adobe(town, plot.cframe, plot.width, plot.depth, rng)
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			domedHall(town, plot.cframe, plot.width, plot.depth)
		else
			outpost(town, plot.cframe, plot.width, plot.depth)
		end
	else
		windcatcher(town, plot.cframe.Position, plot.width, rng:NextNumber(70, 96))
	end
end

-- The desert: dunes, mesas, bones and a dead caravan road.
local function desert(model: Model, rng: Random)
	Props.ground(model, Vector3.zero, Vector2.new(1600, 1600), SAND, M.Sand)
	local dunes = Build.model("Dunes", model)
	for _ = 1, 60 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(270, 720)
		local spot = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		Build.squash(
			Build.ball(
				dunes,
				1,
				CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0),
				SAND,
				M.Sand
			),
			Vector3.new(rng:NextNumber(60, 140), rng:NextNumber(14, 34), rng:NextNumber(30, 70))
		)
	end
	for i = 0, 9 do
		local angle = i / 10 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local spot = Vector3.new(math.cos(angle) * 700, 0, math.sin(angle) * 700)
		local h = rng:NextNumber(110, 200)
		local w = rng:NextNumber(120, 220)
		Build.part(
			model,
			Vector3.new(w, h, w * 0.7),
			CFrame.new(spot + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, angle, 0),
			MESA,
			M.Sandstone
		)
		Build.part(
			model,
			Vector3.new(w * 1.2, h * 0.3, w * 0.9),
			CFrame.new(spot + Vector3.new(0, h * 0.15, 0)) * CFrame.Angles(0, angle, 0),
			Color3.fromRGB(196, 120, 80),
			M.Sandstone
		)
	end
	skeleton(model, CFrame.new(-440, 0, 330) * CFrame.Angles(0, math.rad(70), 0), 1.6, rng)
	skeleton(model, CFrame.new(420, 0, -260) * CFrame.Angles(0, math.rad(-30), 0), 2.2, rng)
	skeleton(model, CFrame.new(60, 0, 460) * CFrame.Angles(0, math.rad(15), 0), 1.3, rng)
	-- Dead palms by a dry oasis to the west.
	for _ = 1, 12 do
		local spot = Vector3.new(rng:NextNumber(-560, -300), 0, rng:NextNumber(-260, -60))
		local h = rng:NextNumber(26, 40)
		Build.cylinder(
			model,
			h,
			1.6,
			CFrame.new(spot + Vector3.new(0, h / 2, 0))
				* CFrame.Angles(0, 0, math.pi / 2 + math.rad(rng:NextNumber(-12, 12))),
			Palette.Bark,
			M.Wood
		)
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "AshenMarch",
		modeId = modeId,
		seed = 7753,
		zoneNames = {
			Square = "Caravan Court",
			Tannery = "Dye Pits",
			Millrace = "Cistern",
			Chapel = "Dome Hall",
			Garrison = "Outpost",
			Keep = "Citadel",
		},
		look = {
			wall = SANDSTONE,
			wallMaterial = M.Sandstone,
			trim = TERRACOTTA,
			ground = SAND,
			groundMaterial = M.Sand,
			street = Color3.fromRGB(206, 172, 122),
			streetMaterial = M.Sandstone,
			roof = TERRACOTTA,
			banner = AWNING,
		},
		building = building,
	})
	local rng = Random.new(7754)
	desert(fort.model, rng)
	local town = fort.town
	-- Dye vats in the Dye Pits, a cistern pool, palms, pots and awnings.
	local dyes = { Color3.fromRGB(150, 40, 60), Color3.fromRGB(40, 80, 150), Color3.fromRGB(210, 150, 30) }
	fort.scatter("Tannery", 6, 5, function(position, r)
		Build.column(town, 3, 8, position + Vector3.new(0, 1.5, 0), SANDSTONE, M.Sandstone)
		Build.column(town, 0.4, 7, position + Vector3.new(0, 3, 0), dyes[r:NextInteger(1, #dyes)], M.Glass)
	end)
	fort.scatter("Millrace", 1, 16, function(position)
		Build.part(
			town,
			Vector3.new(28, 2, 28),
			CFrame.new(position + Vector3.new(0, 1, 0)),
			SANDSTONE,
			M.Sandstone
		)
		Build.part(
			town,
			Vector3.new(24, 0.6, 24),
			CFrame.new(position + Vector3.new(0, 1.9, 0)),
			Color3.fromRGB(60, 120, 140),
			M.Glass,
			{ Transparency = 0.2 }
		)
	end)
	fort.scatter(nil, 12, 5, function(position, r)
		local h = r:NextNumber(18, 28)
		Build.column(town, h, 1.4, position + Vector3.new(0, h / 2, 0), Palette.Bark, M.Wood)
		for i = 0, 4 do
			Build.part(
				town,
				Vector3.new(1.2, 0.4, 10),
				CFrame.new(position + Vector3.new(0, h, 0))
					* CFrame.Angles(0, i * math.pi * 0.4, 0)
					* CFrame.new(0, -1.5, -4.5)
					* CFrame.Angles(math.rad(-20), 0, 0),
				Palette.Leaf,
				M.Grass,
				{ CanCollide = false }
			)
		end
	end)
	fort.scatter(nil, 14, 4, function(position, r)
		for _ = 1, r:NextInteger(2, 4) do
			Build.ball(
				town,
				r:NextNumber(2, 3.4),
				CFrame.new(position + Vector3.new(r:NextNumber(-2, 2), 1.2, r:NextNumber(-2, 2))),
				TERRACOTTA,
				M.Slate
			)
		end
	end)
	fort.scatter(nil, 8, 6, function(position, r)
		Props.stall(town, CFrame.new(position) * CFrame.Angles(0, r:NextNumber() * math.pi * 2, 0), AWNING)
	end)
	return Fort.info("AshenMarch", fort, "DesertHaze")
end
