--!strict
-- Crown Spire: the white-stone heart of the capital. Tall townhouses with slate roofs, a
-- twin-spired cathedral, colonnaded barracks and the Crown Spire itself, a needle of stone and
-- brass on top of the keep that you can see from anywhere in the city. Lots of height: the
-- best map for long Skyhook Rig swings. Built on the shared fort plan (Maps/Fort).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Props = require(script.Parent.Parent.World.Props)
local Fort = require(script.Parent.Fort)

local M = Enum.Material

local WHITE = Color3.fromRGB(226, 220, 206)
local IVORY = Color3.fromRGB(236, 228, 210)
local SLATE = Color3.fromRGB(70, 82, 108)
local GILT = Color3.fromRGB(214, 170, 72)

-- A spire: a square shaft that steps in as it rises, ending in a gilt needle.
local function spire(parent: Instance, position: Vector3, base: number, height: number, roof: Color3?)
	local model = Build.model("Spire", parent)
	local tiers = 5
	local y = 0
	for i = 0, tiers - 1 do
		local size = base * (1 - i * 0.14)
		local h = height * 0.7 / tiers
		Build.part(
			model,
			Vector3.new(size, h, size),
			CFrame.new(position + Vector3.new(0, y + h / 2, 0)),
			WHITE,
			M.Marble
		)
		Build.part(
			model,
			Vector3.new(size + 1.4, 1.2, size + 1.4),
			CFrame.new(position + Vector3.new(0, y + h, 0)),
			GILT,
			M.Metal
		)
		y += h
	end
	local cone = height * 0.3
	for i = 0, 5 do
		local f = 1 - i / 6
		Build.part(
			model,
			Vector3.new(base * 0.42 * f + 0.6, cone / 6, base * 0.42 * f + 0.6),
			CFrame.new(position + Vector3.new(0, y + (i + 0.5) * cone / 6, 0)),
			roof or SLATE,
			M.Slate
		)
	end
	Build.column(model, 10, 0.6, position + Vector3.new(0, y + cone + 5, 0), GILT, M.Metal)
	Build.ball(model, 2.2, CFrame.new(position + Vector3.new(0, y + cone + 10, 0)), GILT, M.Metal)
	return model
end

-- A tall townhouse: white stone ground floor, two or three stories and a mansard-like roof.
local function townhouse(town: Model, plot: Fort.Plot, rng: Random)
	Props.house(town, plot.cframe, plot.width, plot.depth, {
		stories = rng:NextInteger(2, 3),
		roof = SLATE,
		plaster = if rng:NextNumber() < 0.5 then IVORY else Color3.fromRGB(214, 206, 196),
		chimney = rng:NextNumber() < 0.5,
		flatRoof = rng:NextNumber() < 0.25,
	})
end

-- A twin-spired cathedral, nave along the plot's long side.
local function cathedral(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Cathedral", parent)
	Build.part(model, Vector3.new(width, 40, depth), cframe * CFrame.new(0, 20, 0), WHITE, M.Marble)
	Props.gableRoof(model, cframe * CFrame.new(0, 40, 0), width + 2, depth + 2, SLATE, 50)
	for z = -depth / 2 + 8, depth / 2 - 6, 9 do
		for _, x in { -width / 2 - 0.2, width / 2 + 0.2 } do
			Build.part(
				model,
				Vector3.new(0.4, 18, 4),
				cframe * CFrame.new(x, 20, z),
				if z % 2 == 0 then Palette.Ribbon else Palette.Concord,
				M.Glass,
				{ Transparency = 0.25 }
			)
		end
	end
	for _, x in { -width / 2 + 4, width / 2 - 4 } do
		local base = (cframe * CFrame.new(x, 0, -depth / 2 + 4)).Position
		spire(model, base, 10, 110)
	end
	Build.column(model, 1, 12, (cframe * CFrame.new(0, 30, -depth / 2 - 0.5)).Position, Palette.Lamp, M.Glass).CFrame = cframe
		* CFrame.new(0, 30, -depth / 2 - 0.5)
		* CFrame.Angles(0, math.pi / 2, 0)
	Build.part(
		model,
		Vector3.new(8, 14, 0.6),
		cframe * CFrame.new(0, 7, -depth / 2 - 0.3),
		Palette.Timber,
		M.WoodPlanks
	)
end

-- Colonnaded barracks: a long block fronted by columns under a flat, walkable roof.
local function barracks(parent: Instance, cframe: CFrame, width: number, depth: number)
	local model = Build.model("Barracks", parent)
	Build.part(model, Vector3.new(width, 30, depth - 8), cframe * CFrame.new(0, 15, 4), IVORY, M.Marble)
	Build.part(model, Vector3.new(width + 2, 2, depth + 2), cframe * CFrame.new(0, 31, 0), WHITE, M.Marble)
	for x = -width / 2 + 3, width / 2 - 3, 6 do
		Build.column(model, 30, 2.6, (cframe * CFrame.new(x, 15, -depth / 2 + 2)).Position, WHITE, M.Marble)
	end
	for x = -width / 2 + 6, width / 2 - 6, 12 do
		Build.part(
			model,
			Vector3.new(4, 8, 0.4),
			cframe * CFrame.new(x, 18, -depth / 2 + 3.8),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.3 }
		)
	end
	Props.banner(model, cframe * CFrame.new(0, 29, -depth / 2 - 0.2), Palette.Concord, 16)
end

local function building(town: Model, plot: Fort.Plot, rng: Random)
	if plot.kind == "house" then
		townhouse(town, plot, rng)
	elseif plot.kind == "hall" then
		if plot.zone == "Chapel" then
			cathedral(town, plot.cframe, plot.width, plot.depth)
		else
			barracks(town, plot.cframe, plot.width, plot.depth)
		end
	elseif plot.zone == "Square" then
		-- The clock tower on the plaza.
		local tower = Props.tower(town, plot.cframe.Position, plot.width, 92, SLATE)
		local face = Build.cylinder(
			tower,
			0.6,
			9,
			plot.cframe * CFrame.new(0, 78, -plot.width / 2 - 0.3) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Parchment,
			M.SmoothPlastic
		)
		Build.light(face, Palette.Lamp, 16, 0.6)
	else
		spire(town, plot.cframe.Position, plot.width, if plot.zone == "Chapel" then 120 else 96)
	end
end

-- The rest of the capital outside the wall: blocks of tall buildings, a river and the palace hill.
local function city(model: Model, rng: Random)
	-- Paved ground on both banks of the river that runs past the south wall.
	local paving = Color3.fromRGB(120, 116, 110)
	Props.ground(model, Vector3.new(0, 0, -250), Vector2.new(1600, 1100), paving, M.Pavement)
	Props.ground(model, Vector3.new(0, 0, 580), Vector2.new(1600, 440), paving, M.Pavement)
	Build.part(
		model,
		Vector3.new(1600, 2, 60),
		CFrame.new(0, -9, 330),
		Palette.Stone,
		M.Slate,
		{ Name = "RiverBed" }
	)
	for _, z in { 299, 361 } do
		Build.part(model, Vector3.new(1600, 1.6, 2), CFrame.new(0, 0.8, z), WHITE, M.Marble)
	end
	workspace.Terrain:FillBlock(CFrame.new(0, -5, 330), Vector3.new(1600, 6, 60), Enum.Material.Water)
	for _, x in { -220, 0, 220 } do
		Build.part(model, Vector3.new(26, 1.4, 64), CFrame.new(x, 0.3, 330), WHITE, M.Marble)
		for _, side in { -1, 1 } do
			Build.part(model, Vector3.new(1.4, 3, 64), CFrame.new(x + side * 12.6, 2, 330), WHITE, M.Marble)
		end
	end
	local blocks = Build.model("CityBlocks", model)
	for gx = -7, 7 do
		for gz = -7, 7 do
			local center = Vector3.new(gx * 90, 0, gz * 90)
			local edge = math.max(math.abs(center.X), math.abs(center.Z))
			if edge > 250 and edge < 680 and math.abs(center.Z - 330) > 60 and rng:NextNumber() < 0.8 then
				local w, d = rng:NextNumber(40, 64), rng:NextNumber(40, 64)
				local h = rng:NextNumber(40, 110) * (1 - edge / 1400)
				local color = if rng:NextNumber() < 0.6 then IVORY else Color3.fromRGB(204, 196, 184)
				Build.part(
					blocks,
					Vector3.new(w, h, d),
					CFrame.new(center + Vector3.new(0, h / 2, 0)),
					color,
					M.Marble
				)
				Build.part(
					blocks,
					Vector3.new(w + 1.6, 2, d + 1.6),
					CFrame.new(center + Vector3.new(0, h + 1, 0)),
					SLATE,
					M.Slate
				)
				for y = 14, h - 8, 12 do
					Build.part(
						blocks,
						Vector3.new(w + 0.4, 3, d + 0.4),
						CFrame.new(center + Vector3.new(0, y, 0)),
						Color3.fromRGB(150, 160, 186),
						M.Glass,
						{ Transparency = 0.2 }
					)
				end
				if rng:NextNumber() < 0.2 then
					spire(blocks, center + Vector3.new(0, h, 0), math.min(w, d) * 0.4, rng:NextNumber(40, 80))
				end
			end
		end
	end
	-- The palace on its hill to the north.
	Build.part(
		model,
		Vector3.new(420, 60, 160),
		CFrame.new(0, 10, -760),
		Color3.fromRGB(96, 116, 80),
		M.Grass
	)
	Build.part(model, Vector3.new(220, 70, 70), CFrame.new(0, 75, -760), WHITE, M.Marble)
	for _, x in { -110, -40, 40, 110 } do
		spire(model, Vector3.new(x, 40, -730), 20, 130)
	end
end

return function(parent: Instance, modeId: string): any
	local fort = Fort.build(parent, {
		name = "CrownSpire",
		modeId = modeId,
		seed = 3313,
		zoneNames = {
			Square = "Coronation Plaza",
			Tannery = "Guildhall Row",
			Millrace = "Bankers' Quay",
			Chapel = "Cathedral Close",
			Garrison = "Royal Barracks",
			Keep = "Crown Spire",
		},
		look = {
			wall = WHITE,
			wallMaterial = M.Marble,
			trim = GILT,
			ground = Color3.fromRGB(150, 146, 138),
			groundMaterial = M.Pavement,
			street = Color3.fromRGB(196, 190, 178),
			streetMaterial = M.Pavement,
			roof = SLATE,
			banner = Palette.Concord,
		},
		building = building,
	})
	local rng = Random.new(3314)
	city(fort.model, rng)
	local town = fort.town
	-- The Crown Spire itself, rising from the keep's roof.
	spire(town, Vector3.new(0, 96, -130), 22, 150, GILT)
	-- Statues on plinths, planters and benches around the districts.
	fort.scatter(nil, 12, 5, function(position, r)
		Build.part(town, Vector3.new(6, 6, 6), CFrame.new(position + Vector3.new(0, 3, 0)), WHITE, M.Marble)
		Build.part(
			town,
			Vector3.new(2.4, 9, 2.4),
			CFrame.new(position + Vector3.new(0, 10.5, 0)) * CFrame.Angles(0, r:NextNumber() * 6, 0),
			Palette.Copper,
			M.Metal
		)
		Build.ball(town, 2.6, CFrame.new(position + Vector3.new(0, 16, 0)), Palette.Copper, M.Metal)
	end)
	fort.scatter(nil, 16, 4, function(position, r)
		Build.part(
			town,
			Vector3.new(6, 2.4, 6),
			CFrame.new(position + Vector3.new(0, 1.2, 0)),
			WHITE,
			M.Marble
		)
		Props.tree(town, position + Vector3.new(0, 2.4, 0), r:NextNumber(0.5, 0.7))
	end)
	fort.scatter(nil, 10, 6, function(position, r)
		Props.clutter(town, CFrame.new(position), r:NextInteger(1, 9999))
	end)
	return Fort.info("CrownSpire", fort, "SilverNoon", function()
		workspace.Terrain:Clear()
	end)
end
