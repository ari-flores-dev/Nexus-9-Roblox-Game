--!strict
-- Emberwall: a walled frontier town on the edge of the wilds, built for Last Bastion.
--
-- The town is a 3 x 2 grid of districts inside a 46-stud curtain wall (north is -Z):
--     Chapel Close    | Old Keep      | Garrison Yard
--     Tannery Row     | Lantern Square| Millrace
-- You start in Lantern Square. Gates in the district walls cost points to open; each district
-- has breaches in the town wall that giants tear their way through, plus wall-buys and tonic
-- dispensers. The Power lever and the Aether Forge are in the Old Keep. Invisible wards above
-- the district walls stop the Skyhook Rig from skipping locked gates; they lift once both
-- sides are open. Everything else (roofs, towers, the wall walk, the chapel spire, the keep)
-- is yours to swing around once the Power brings the Rig online.
--
-- This module only builds the place and returns where everything is (`bastion` in the
-- result); Modes/Bastion runs the interactions.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Gear = require(script.Parent.Parent.World.Gear)
local Props = require(script.Parent.Parent.World.Props)

local M = Enum.Material
local HALF = 200 -- the town wall's center line
local INNER = 192 -- its inner face
local WALL_HEIGHT = 46
local WALL_THICK = 16
local DIVIDER_HEIGHT = 30
local DIVIDER_THICK = 6
local GATE_WIDTH = 16
local GATE_HEIGHT = 20
local BREACH_WIDTH = 14
local BREACH_HEIGHT = 16
local WARD_TOP = 420

type SpawnArea = { center: CFrame, halfSize: Vector2 }

export type Zone = {
	id: string,
	name: string,
	min: Vector2, -- x, z
	max: Vector2,
	spawn: SpawnArea,
}

export type Gate = {
	id: string,
	zones: { string }, -- the two districts it joins
	price: number,
	label: string, -- shown on the sign: where it leads
	leaves: { BasePart },
	hinges: { CFrame }, -- open pose for each leaf
	prompt: BasePart,
	position: Vector3,
}

export type Breach = {
	zone: string,
	spawn: Vector3, -- out in the wilds
	outside: Vector3, -- just outside the opening
	inside: Vector3, -- just inside
	planks: { BasePart },
	plankHome: { CFrame },
	prompt: BasePart,
}

export type Ward = { zones: { string }, parts: { BasePart } }

export type Station = { zone: string, part: BasePart, position: Vector3 }

local Emberwall = {}

local function area(x: number, z: number, yaw: number, halfX: number, halfZ: number): SpawnArea
	return { center = CFrame.new(x, 3, z) * CFrame.Angles(0, yaw, 0), halfSize = Vector2.new(halfX, halfZ) }
end

local function invisible(part: BasePart, collide: boolean)
	part.Transparency = 1
	part.CanCollide = collide
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- A sign: a board with text on its front (-Z) face.
local function sign(
	parent: Instance,
	cframe: CFrame,
	size: Vector2,
	title: string,
	subtitle: string?,
	color: Color3?
): Part
	local board = Build.part(
		parent,
		Vector3.new(size.X, size.Y, 0.4),
		cframe,
		Palette.Timber,
		M.Wood,
		{ CanCollide = false }
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(size.X * 50, size.Y * 50)
	gui.LightInfluence = 0.4
	gui.Parent = board
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, if subtitle then 0.6 else 1)
	text.Font = Enum.Font.Antique
	text.TextScaled = true
	text.TextColor3 = color or Palette.Parchment
	text.Text = title
	text.Parent = gui
	if subtitle then
		local sub = text:Clone()
		sub.Position = UDim2.fromScale(0, 0.58)
		sub.Size = UDim2.fromScale(1, 0.38)
		sub.Font = Enum.Font.GothamBold
		sub.TextColor3 = Palette.Glow
		sub.Text = subtitle
		sub.Parent = gui
	end
	return board
end

-- The town wall along one side, with breaches (openings with plank barricades) at the given
-- offsets along it. `outward` points out of town.
local function townWall(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	outward: Vector3,
	gaps: { number },
	breaches: { Breach },
	zones: { string }
)
	local along = (b - a).Unit
	local length = (b - a).Magnitude
	table.sort(gaps)
	local cursor = 0
	local pieces: { { number } } = {}
	for _, gap in gaps do
		table.insert(pieces, { cursor, gap - BREACH_WIDTH / 2 })
		cursor = gap + BREACH_WIDTH / 2
	end
	table.insert(pieces, { cursor, length })
	for _, piece in pieces do
		if piece[2] - piece[1] > 0.5 then
			Props.curtainWall(
				parent,
				a + along * piece[1],
				a + along * piece[2],
				WALL_HEIGHT,
				WALL_THICK,
				outward
			)
		end
	end
	local frame = CFrame.lookAt(Vector3.zero, along)
	for i, gap in gaps do
		local center = a + along * gap
		-- Lintel over the opening, a timber frame, and a dark recess behind the planks.
		Build.part(
			parent,
			Vector3.new(WALL_THICK, WALL_HEIGHT - BREACH_HEIGHT, BREACH_WIDTH + 0.2),
			CFrame.new(center + Vector3.new(0, BREACH_HEIGHT + (WALL_HEIGHT - BREACH_HEIGHT) / 2, 0))
				* frame.Rotation,
			Palette.WallStone,
			M.Cobblestone
		)
		local inwardDir = -outward
		local face = center + inwardDir * (WALL_THICK / 2 + 0.6)
		local planks: { BasePart } = {}
		local homes: { CFrame } = {}
		for p = 1, Bastion.barricadePlanks do
			local y = 1.6 + (p - 1) * (BREACH_HEIGHT - 3) / (Bastion.barricadePlanks - 1)
			local home = CFrame.lookAt(face + Vector3.new(0, y, 0), face + Vector3.new(0, y, 0) + outward)
				* CFrame.Angles(0, 0, math.rad(if p % 2 == 0 then 4 else -5))
			local plank = Build.part(
				parent,
				Vector3.new(BREACH_WIDTH + 2, 1.8, 0.8),
				home,
				Palette.Wood,
				M.WoodPlanks,
				{ Name = "Plank" }
			)
			plank.CanCollide = false
			table.insert(planks, plank)
			table.insert(homes, home)
		end
		for _, side in { -1, 1 } do
			Build.part(
				parent,
				Vector3.new(1.2, BREACH_HEIGHT, 1.2),
				CFrame.new(
					face + along * side * (BREACH_WIDTH / 2 + 0.6) + Vector3.new(0, BREACH_HEIGHT / 2, 0)
				),
				Palette.Timber,
				M.Wood
			)
		end
		-- Players can't walk out of town through a broken barricade; giants and bullets pass.
		local blocker = Build.part(
			parent,
			Vector3.new(WALL_THICK + 2, BREACH_HEIGHT, BREACH_WIDTH),
			CFrame.new(center + Vector3.new(0, BREACH_HEIGHT / 2, 0)) * frame.Rotation,
			Palette.Soot,
			M.Slate,
			{ Name = "BreachBlocker" }
		)
		invisible(blocker, true)
		local prompt: BasePart = Build.part(
			parent,
			Vector3.new(2, 2, 2),
			CFrame.new(face + inwardDir * 2.5 + Vector3.new(0, 4, 0)),
			Palette.Soot,
			M.Slate,
			{ Name = "BreachPrompt" }
		)
		invisible(prompt, false)
		table.insert(breaches, {
			zone = zones[i],
			spawn = center + outward * 60 + along * ((i % 2) * 16 - 8),
			outside = center + outward * (WALL_THICK / 2 + 8),
			inside = center + inwardDir * (WALL_THICK / 2 + 10),
			planks = planks,
			plankHome = homes,
			prompt = prompt,
		})
	end
end

-- A district wall from `a` to `b` with a gate at each offset in `gates`.
local function divider(parent: Instance, a: Vector3, b: Vector3, gateOffsets: { number })
	local along = (b - a).Unit
	local length = (b - a).Magnitude
	table.sort(gateOffsets)
	local cursor = 0
	local pieces: { { number } } = {}
	for _, gap in gateOffsets do
		table.insert(pieces, { cursor, gap - GATE_WIDTH / 2 })
		cursor = gap + GATE_WIDTH / 2
	end
	table.insert(pieces, { cursor, length })
	local rotation = CFrame.lookAt(Vector3.zero, along).Rotation
	for _, piece in pieces do
		local len = piece[2] - piece[1]
		if len > 0.5 then
			local mid = a + along * ((piece[1] + piece[2]) / 2)
			Build.part(
				parent,
				Vector3.new(DIVIDER_THICK, DIVIDER_HEIGHT, len),
				CFrame.new(mid + Vector3.new(0, DIVIDER_HEIGHT / 2, 0)) * rotation,
				Palette.WallStone,
				M.Cobblestone
			)
			Build.part(
				parent,
				Vector3.new(DIVIDER_THICK + 1.2, 1.4, len),
				CFrame.new(mid + Vector3.new(0, DIVIDER_HEIGHT + 0.7, 0)) * rotation,
				Palette.Stone,
				M.Slate
			)
		end
	end
	for _, gap in gateOffsets do
		local center = a + along * gap
		Build.part(
			parent,
			Vector3.new(DIVIDER_THICK + 1, DIVIDER_HEIGHT - GATE_HEIGHT, GATE_WIDTH + 2),
			CFrame.new(center + Vector3.new(0, GATE_HEIGHT + (DIVIDER_HEIGHT - GATE_HEIGHT) / 2, 0))
				* rotation,
			Palette.Stone,
			M.Slate
		)
	end
end

-- Gate leaves in an opening: two timber doors banded with iron. Returns the leaves and the
-- pose each swings to when opened (toward `swing`, a unit vector).
local function gateLeaves(
	parent: Instance,
	center: Vector3,
	along: Vector3,
	swing: Vector3
): ({ BasePart }, { CFrame })
	local leaves: { BasePart } = {}
	local open: { CFrame } = {}
	local half = GATE_WIDTH / 2
	for _, side in { -1, 1 } do
		local hinge = center + along * side * half
		local closed = CFrame.lookAt(hinge, hinge + swing) * CFrame.new(0, GATE_HEIGHT / 2, 0)
		local leafCenter = CFrame.lookAt(
			center + along * side * half / 2,
			center + along * side * half / 2 + swing
		) * CFrame.new(0, GATE_HEIGHT / 2, 0)
		local leaf = Build.part(
			parent,
			Vector3.new(half, GATE_HEIGHT, 1.4),
			leafCenter,
			Palette.Wood,
			M.WoodPlanks,
			{ Name = "GateLeaf" }
		)
		for _, y in { -6, 0, 6 } do
			local band = Build.part(
				parent,
				Vector3.new(half, 0.8, 1.6),
				leafCenter * CFrame.new(0, y, 0),
				Palette.Iron,
				M.CorrodedMetal,
				{ Name = "GateBand" }
			)
			Build.weld(band, leaf)
		end
		-- Open: swung 90 degrees about the hinge, toward `swing`.
		local yawSign = if side < 0 then -1 else 1
		local offset = closed:ToObjectSpace(leafCenter)
		local opened = closed * CFrame.Angles(0, yawSign * math.rad(95), 0) * offset
		table.insert(leaves, leaf)
		table.insert(open, opened)
	end
	return leaves, open
end

-- A wall-buy: a timber board on a wall with the gun mounted on it and its name and price.
local function wallBuy(
	parent: Instance,
	cframe: CFrame,
	weaponId: string,
	price: number,
	zone: string,
	list: { any }
)
	local board = Build.part(
		parent,
		Vector3.new(7, 4.2, 0.4),
		cframe,
		Palette.Timber,
		M.Wood,
		{ Name = "WallBuy", CanCollide = false }
	)
	-- Chalk outline: thin pale strips around the edge.
	for _, y in { -1.9, 1.9 } do
		Build.part(
			parent,
			Vector3.new(6.6, 0.12, 0.1),
			cframe * CFrame.new(0, y, -0.25),
			Palette.Parchment,
			M.SmoothPlastic,
			{ CanCollide = false, CanQuery = false }
		)
	end
	local anchor = Build.part(
		parent,
		Vector3.new(0.4, 0.4, 0.4),
		cframe * CFrame.new(0, 0.4, -0.5),
		Palette.Soot,
		M.Slate,
		{ Name = "Mount" }
	)
	invisible(anchor, false)
	Gear.display(
		weaponId,
		anchor,
		cframe * CFrame.new(-1.8, 0.2, -0.6) * CFrame.Angles(0, -math.pi / 2, 0),
		parent
	)
	local weapon = (Combat.Weapons :: any)[weaponId]
	sign(
		parent,
		cframe * CFrame.new(0, 3.2, -0.05),
		Vector2.new(7, 1.6),
		string.upper(weapon.displayName),
		`{price}`
	)
	table.insert(
		list,
		{ zone = zone, weaponId = weaponId, price = price, part = board, position = board.Position }
	)
end

-- A tonic dispenser: a brass cabinet with a big bottle behind glass in the tonic's color.
local function dispenser(parent: Instance, cframe: CFrame, tonicId: string, zone: string, list: { any })
	local tonic = (Bastion.Tonics :: any)[tonicId]
	local model = Build.model(`Tonic_{tonicId}`, parent)
	local body = Build.part(
		model,
		Vector3.new(6, 10, 4),
		cframe * CFrame.new(0, 5, 0),
		Palette.DarkBrass,
		M.Metal,
		{ Name = "Cabinet" }
	)
	Build.part(model, Vector3.new(6.6, 1, 4.6), cframe * CFrame.new(0, 10.4, 0), Palette.Brass, M.Metal)
	Build.part(model, Vector3.new(6.4, 1.2, 4.4), cframe * CFrame.new(0, 0.6, 0), Palette.Timber, M.Wood)
	local glass = Build.part(
		model,
		Vector3.new(4.2, 5.4, 0.3),
		cframe * CFrame.new(0, 5.6, -2.05),
		tonic.color,
		M.Glass,
		{ Name = "TonicGlass", Transparency = 0.2 }
	)
	local bottle = Build.column(
		model,
		3.2,
		1.8,
		(cframe * CFrame.new(0, 5.2, -1.4)).Position,
		tonic.color,
		M.Glass,
		{ Name = "TonicBottle" }
	)
	Build.ball(model, 1.4, cframe * CFrame.new(0, 7.2, -1.4), tonic.color, M.Glass)
	Build.light(glass, tonic.color, 12, 0)
	sign(
		model,
		cframe * CFrame.new(0, 9, -2.25),
		Vector2.new(5.8, 1.6),
		string.upper(tonic.displayName),
		`{tonic.price}`,
		tonic.color
	)
	local _ = bottle
	table.insert(list, { zone = zone, tonic = tonicId, part = body, glass = glass, position = body.Position })
end

local function zones(): { [string]: Zone }
	return {
		Square = {
			id = "Square",
			name = "Lantern Square",
			min = Vector2.new(-62, 46),
			max = Vector2.new(62, INNER),
			spawn = area(0, 150, 0, 26, 12),
		},
		Tannery = {
			id = "Tannery",
			name = "Tannery Row",
			min = Vector2.new(-INNER, 46),
			max = Vector2.new(-68, INNER),
			spawn = area(-130, 118, 0, 20, 14),
		},
		Millrace = {
			id = "Millrace",
			name = "Millrace",
			min = Vector2.new(68, 46),
			max = Vector2.new(INNER, INNER),
			spawn = area(130, 118, 0, 20, 14),
		},
		Chapel = {
			id = "Chapel",
			name = "Chapel Close",
			min = Vector2.new(-INNER, -INNER),
			max = Vector2.new(-68, 40),
			spawn = area(-105, -60, 0, 14, 20),
		},
		Garrison = {
			id = "Garrison",
			name = "Garrison Yard",
			min = Vector2.new(68, -INNER),
			max = Vector2.new(INNER, 40),
			spawn = area(105, -40, 0, 14, 20),
		},
		Keep = {
			id = "Keep",
			name = "Old Keep",
			min = Vector2.new(-62, -INNER),
			max = Vector2.new(62, 40),
			spawn = area(0, -40, 0, 26, 14),
		},
	}
end

local function wilds(parent: Instance, rng: Random)
	Props.ground(parent, Vector3.zero, Vector2.new(1400, 1400), Palette.Grass, M.Grass)
	Build.part(
		parent,
		Vector3.new(2 * INNER, 0.3, 2 * INNER),
		CFrame.new(0, 0.15, 0),
		Palette.Mud,
		M.Ground,
		{ Name = "TownGround" }
	)
	-- Forest outside the walls, thinning toward the distant ridges.
	for _ = 1, 140 do
		local angle = rng:NextNumber() * math.pi * 2
		local distance = rng:NextNumber(245, 560)
		local spot = Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		Props.tree(parent, spot, rng:NextNumber(0.9, 1.8), rng:NextNumber() < 0.35)
	end
	-- Dark ridges on the horizon.
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		local spot = Vector3.new(math.cos(angle) * 680, 0, math.sin(angle) * 680)
		local height = rng:NextNumber(90, 180)
		Build.part(
			parent,
			Vector3.new(260, height, 120),
			CFrame.lookAt(spot, Vector3.zero)
				* CFrame.new(0, height / 2 - 20, 0)
				* CFrame.Angles(math.rad(rng:NextNumber(-8, 8)), 0, 0),
			Color3.fromRGB(58, 56, 72),
			M.Rock
		)
	end
end

local function cityStreets(parent: Instance)
	Props.street(parent, Vector3.new(0, 0, -186), Vector3.new(0, 0, 186), 24)
	Props.street(parent, Vector3.new(-186, 0, 120), Vector3.new(186, 0, 120), 18)
	Props.street(parent, Vector3.new(-186, 0, -80), Vector3.new(186, 0, -80), 18)
	Props.street(parent, Vector3.new(-130, 0, -186), Vector3.new(-130, 0, 186), 16)
	Props.street(parent, Vector3.new(130, 0, -186), Vector3.new(130, 0, 186), 16)
end

local function house(
	parent: Instance,
	x: number,
	z: number,
	facing: number,
	w: number,
	d: number,
	stories: number,
	roof: Color3?
)
	-- facing: the yaw of the front; 0 = front faces north (-Z), pi = south.
	return Props.house(
		parent,
		CFrame.new(x, 0, z) * CFrame.Angles(0, facing, 0),
		w,
		d,
		{ stories = stories, roof = roof }
	)
end

function Emberwall.build(parent: Instance, _modeId: string): any
	local model = Build.model("Emberwall", parent)
	local rng = Random.new(9187)
	local town = Build.model("Town", model)
	wilds(model, rng)
	cityStreets(town)

	local NORTH, SOUTH, EAST, WEST = 0, math.pi, -math.pi / 2, math.pi / 2
	local breaches: { Breach } = {}
	-- Town walls with breaches. Offsets run from the first corner along the wall.
	townWall(
		town,
		Vector3.new(-HALF, 0, HALF),
		Vector3.new(HALF, 0, HALF),
		Vector3.new(0, 0, 1),
		{ 35, 165, 235, 365 },
		breaches,
		{ "Tannery", "Square", "Square", "Millrace" }
	)
	townWall(
		town,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(0, 0, -1),
		{ 80, 175, 225, 320 },
		breaches,
		{ "Chapel", "Keep", "Keep", "Garrison" }
	)
	townWall(
		town,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(-HALF, 0, HALF),
		Vector3.new(-1, 0, 0),
		{ 60, 140, 300, 360 },
		breaches,
		{ "Chapel", "Chapel", "Tannery", "Tannery" }
	)
	townWall(
		town,
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(HALF, 0, HALF),
		Vector3.new(1, 0, 0),
		{ 60, 140, 300, 360 },
		breaches,
		{ "Garrison", "Garrison", "Millrace", "Millrace" }
	)
	for _, x in { -HALF, HALF } do
		for _, z in { -HALF, HALF } do
			Props.tower(town, Vector3.new(x, 0, z), 28, 72, Palette.RoofTile)
		end
	end
	-- The main gate in the south wall, sealed (the wall's two gaps beside it are breaches).
	Build.part(town, Vector3.new(40, 60, 22), CFrame.new(0, 30, HALF), Palette.WallStone, M.Cobblestone)
	Build.part(town, Vector3.new(24, 30, 1), CFrame.new(0, 15, HALF - 11.6), Palette.Timber, M.WoodPlanks)
	Props.banner(town, CFrame.new(0, 56, HALF - 11.4) * CFrame.Angles(0, math.pi, 0), Palette.Ribbon, 22)

	-- District walls and their gates.
	divider(town, Vector3.new(-65, 0, -INNER), Vector3.new(-65, 0, INNER), { 112, 312 })
	divider(town, Vector3.new(65, 0, -INNER), Vector3.new(65, 0, INNER), { 112, 312 })
	divider(town, Vector3.new(-INNER, 0, 43), Vector3.new(INNER, 0, 43), { 62, 192, 322 })

	local gates: { Gate } = {}
	local function gate(
		id: string,
		a: string,
		b: string,
		price: number,
		label: string,
		center: Vector3,
		along: Vector3,
		swing: Vector3
	)
		local leaves, open = gateLeaves(town, center, along, swing)
		local prompt: BasePart = Build.part(
			town,
			Vector3.new(2, 2, 2),
			CFrame.new(center + Vector3.new(0, 4, 0)),
			Palette.Soot,
			M.Slate,
			{ Name = "GatePrompt" }
		)
		invisible(prompt, false)
		-- Signs on both faces of the lintel.
		for _, dir in { swing, -swing } do
			local at = center + Vector3.new(0, GATE_HEIGHT + 4.5, 0) + dir * (DIVIDER_THICK / 2 + 0.8)
			sign(town, CFrame.lookAt(at, at + dir), Vector2.new(12, 3.4), string.upper(label), `{price}`)
		end
		table.insert(gates, {
			id = id,
			zones = { a, b },
			price = price,
			label = label,
			leaves = leaves,
			hinges = open,
			prompt = prompt,
			position = center,
		})
	end
	local Z, X = Vector3.new(0, 0, 1), Vector3.new(1, 0, 0)
	gate("A", "Square", "Tannery", 750, "Tannery Row", Vector3.new(-65, 0, 120), Z, -X)
	gate("B", "Square", "Millrace", 750, "Millrace", Vector3.new(65, 0, 120), Z, X)
	gate("C", "Tannery", "Chapel", 1000, "Chapel Close", Vector3.new(-130, 0, 43), X, -Z)
	gate("D", "Millrace", "Garrison", 1000, "Garrison Yard", Vector3.new(130, 0, 43), X, -Z)
	gate("E", "Chapel", "Keep", 1250, "Old Keep", Vector3.new(-65, 0, -80), Z, X)
	gate("F", "Garrison", "Keep", 1250, "Old Keep", Vector3.new(65, 0, -80), Z, -X)
	gate("G", "Square", "Keep", 2000, "Keep Steps", Vector3.new(0, 0, 43), X, -Z)

	-- Wards: invisible walls above the district walls (and out past the town wall) so locked
	-- districts can't be reached over the top with the Rig.
	local wards: { Ward } = {}
	local function ward(zonePair: { string }, a: Vector3, b: Vector3)
		local along = b - a
		local mid = (a + b) / 2
		local part = Build.part(
			town,
			Vector3.new(DIVIDER_THICK, WARD_TOP - DIVIDER_HEIGHT, along.Magnitude),
			CFrame.lookAt(mid, mid + along)
				* CFrame.new(0, DIVIDER_HEIGHT + (WARD_TOP - DIVIDER_HEIGHT) / 2, 0),
			Palette.Aether,
			M.ForceField,
			{ Name = "Ward" }
		)
		invisible(part, true)
		table.insert(wards, { zones = zonePair, parts = { part } })
	end
	ward({ "Square", "Tannery" }, Vector3.new(-65, 0, 43), Vector3.new(-65, 0, HALF + 10))
	ward({ "Square", "Millrace" }, Vector3.new(65, 0, 43), Vector3.new(65, 0, HALF + 10))
	ward({ "Chapel", "Keep" }, Vector3.new(-65, 0, -HALF - 10), Vector3.new(-65, 0, 43))
	ward({ "Garrison", "Keep" }, Vector3.new(65, 0, -HALF - 10), Vector3.new(65, 0, 43))
	ward({ "Tannery", "Chapel" }, Vector3.new(-HALF - 10, 0, 43), Vector3.new(-65, 0, 43))
	ward({ "Square", "Keep" }, Vector3.new(-65, 0, 43), Vector3.new(65, 0, 43))
	ward({ "Millrace", "Garrison" }, Vector3.new(65, 0, 43), Vector3.new(HALF + 10, 0, 43))
	-- The outer ward: nobody leaves town over the walls.
	for _, spec in
		{
			{ Vector3.new(-HALF - 9, 0, 0), Vector3.new(2, 0, 2 * HALF + 40) },
			{ Vector3.new(HALF + 9, 0, 0), Vector3.new(2, 0, 2 * HALF + 40) },
			{ Vector3.new(0, 0, -HALF - 9), Vector3.new(2 * HALF + 40, 0, 2) },
			{ Vector3.new(0, 0, HALF + 9), Vector3.new(2 * HALF + 40, 0, 2) },
		}
	do
		local outer = Build.part(
			town,
			Vector3.new(spec[2].X, WARD_TOP, spec[2].Z),
			CFrame.new(spec[1] + Vector3.new(0, WARD_TOP / 2, 0)),
			Palette.Aether,
			M.ForceField,
			{ Name = "OuterWard" }
		)
		invisible(outer, true)
	end

	local wallBuys = {}
	local tonics = {}

	-- Lantern Square (start) ----------------------------------------------------------------
	house(town, -44, 64, SOUTH, 30, 24, 2, Palette.RoofTile)
	house(town, 44, 64, SOUTH, 30, 24, 2, Palette.RoofSlate)
	house(town, -48, 170, EAST, 22, 20, 1)
	house(town, 48, 170, WEST, 22, 20, 2)
	Props.fountain(town, Vector3.new(0, 0, 118))
	Props.tower(town, Vector3.new(-40, 0, 108), 12, 64, Palette.RoofTile) -- the lantern tower
	for i, x in { -30, 30 } do
		Props.stall(
			town,
			CFrame.new(x, 0, 150) * CFrame.Angles(0, if i == 1 then WEST else EAST, 0),
			if i == 1 then Palette.Concord else Palette.Ribbon
		)
	end
	wallBuy(
		town,
		CFrame.new(-44, 6, 76.6) * CFrame.Angles(0, math.pi, 0),
		"LeverCarbine",
		500,
		"Square",
		wallBuys
	)
	wallBuy(
		town,
		CFrame.new(44, 6, 76.6) * CFrame.Angles(0, math.pi, 0),
		"BulldogRevolver",
		750,
		"Square",
		wallBuys
	)
	dispenser(town, CFrame.new(16, 0, 186) * CFrame.Angles(0, NORTH, 0), "SecondWind", "Square", tonics)

	-- Tannery Row ----------------------------------------------------------------------------
	house(town, -92, 68, SOUTH, 26, 22, 2)
	house(town, -172, 68, SOUTH, 26, 20, 1, Palette.RoofTile)
	house(town, -96, 176, NORTH, 26, 18, 2)
	local stack = Build.model("TanneryStack", town)
	Build.column(stack, 78, 9, Vector3.new(-160, 39, 96), Palette.Brick, M.Brick)
	Build.column(stack, 3, 11, Vector3.new(-160, 78, 96), Palette.Soot, M.Metal)
	for i = 0, 3 do
		local vat = Build.column(
			town,
			4,
			10,
			Vector3.new(-150 + (i % 2) * 22, 2, 140 + (i // 2) * 18),
			Palette.Timber,
			M.Wood
		)
		vat.Name = "TanningVat"
		Build.cylinder(
			town,
			0.3,
			9,
			CFrame.new(-150 + (i % 2) * 22, 3.9, 140 + (i // 2) * 18) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(120, 84, 40),
			M.Slate
		)
	end
	for z = 90, 110, 10 do
		Build.part(town, Vector3.new(16, 0.6, 0.6), CFrame.new(-110, 9, z), Palette.Timber, M.Wood)
		Build.part(
			town,
			Vector3.new(14, 6, 0.2),
			CFrame.new(-110, 5.8, z),
			Palette.Canvas,
			M.Fabric,
			{ CanCollide = false }
		)
	end
	wallBuy(
		town,
		CFrame.new(-92, 6, 79.6) * CFrame.Angles(0, math.pi, 0),
		"TrenchSweeper",
		1200,
		"Tannery",
		wallBuys
	)
	wallBuy(town, CFrame.new(-96, 6, 166.4), "DrumTrenchGun", 1000, "Tannery", wallBuys)
	dispenser(town, CFrame.new(-186, 0, 128) * CFrame.Angles(0, EAST, 0), "Quickhand", "Tannery", tonics)

	-- Millrace ------------------------------------------------------------------------------
	house(town, 92, 68, SOUTH, 26, 22, 2, Palette.RoofTile)
	house(town, 172, 68, SOUTH, 26, 20, 1)
	house(town, 96, 176, NORTH, 26, 18, 1, Palette.RoofTile)
	-- The millrace: a shallow stream with stone banks and two footbridges.
	workspace.Terrain:FillBlock(CFrame.new(129, 0, 140), Vector3.new(120, 4, 12), Enum.Material.Water)
	for _, z in { 133.4, 146.6 } do
		Build.part(
			town,
			Vector3.new(120, 2.4, 1.2),
			CFrame.new(129, 1.2, z),
			Palette.WallStone,
			M.Cobblestone,
			{ Name = "Bank" }
		)
	end
	for _, x in { 110, 150 } do
		Build.part(
			town,
			Vector3.new(10, 1, 18),
			CFrame.new(x, 2.9, 140),
			Palette.Wood,
			M.WoodPlanks,
			{ Name = "Footbridge" }
		)
	end
	local wheel = Build.model("Waterwheel", town)
	Build.cylinder(
		wheel,
		4,
		26,
		CFrame.new(172, 13, 140) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Wood,
		M.WoodPlanks
	)
	Build.cylinder(
		wheel,
		5,
		6,
		CFrame.new(172, 13, 140) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Iron,
		M.Metal
	)
	for _, dz in { -4, 4 } do
		Build.part(wheel, Vector3.new(2, 16, 2), CFrame.new(172, 8, 140 + dz), Palette.Timber, M.Wood)
	end
	wallBuy(
		town,
		CFrame.new(92, 6, 79.6) * CFrame.Angles(0, math.pi, 0),
		"IronsideRifle",
		1400,
		"Millrace",
		wallBuys
	)
	wallBuy(town, CFrame.new(96, 6, 166.4), "HarrierCarbine", 750, "Millrace", wallBuys)
	dispenser(town, CFrame.new(186, 0, 120) * CFrame.Angles(0, WEST, 0), "Ironhide", "Millrace", tonics)

	-- Chapel Close ----------------------------------------------------------------------------
	local chapel = Build.model("Chapel", town)
	Build.part(chapel, Vector3.new(30, 30, 60), CFrame.new(-150, 15, -60), Palette.WallStone, M.Cobblestone)
	Props.gableRoof(chapel, CFrame.new(-150, 30, -60), 32, 62, Palette.RoofSlate, 40)
	for z = -82, -38, 11 do
		Build.part(
			chapel,
			Vector3.new(0.4, 12, 4),
			CFrame.new(-134.8, 16, z),
			Palette.Ribbon,
			M.Glass,
			{ Transparency = 0.2 }
		)
		Build.part(
			chapel,
			Vector3.new(0.4, 12, 4),
			CFrame.new(-165.2, 16, z),
			Palette.Concord,
			M.Glass,
			{ Transparency = 0.2 }
		)
	end
	Props.tower(chapel, Vector3.new(-150, 0, -100), 16, 96, Palette.RoofSlate)
	for i = 0, 11 do
		local stone = Build.part(
			town,
			Vector3.new(2.4, 3.4, 0.8),
			CFrame.new(-112 + (i % 4) * 8, 1.7, -150 + (i // 4) * 10)
				* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-6, 6))),
			Palette.Stone,
			M.Slate
		)
		stone.Name = "Headstone"
	end
	for _, spot in { Vector3.new(-90, 0, -170), Vector3.new(-176, 0, -10), Vector3.new(-100, 0, 0) } do
		Props.tree(town, spot, 1.1, true)
	end
	house(town, -175, 20, NORTH, 24, 18, 1)
	house(town, -100, 22, NORTH, 30, 16, 2, Palette.RoofTile)
	local cratePart = Build.part(
		town,
		Vector3.new(7, 4, 4),
		CFrame.new(-108, 2, -60),
		Palette.Wood,
		M.WoodPlanks,
		{ Name = "FortuneCrate" }
	)
	for _, y in { 0.4, 3.6 } do
		Build.part(town, Vector3.new(7.2, 0.3, 4.2), CFrame.new(-108, y, -60), Palette.Brass, M.Metal)
	end
	local lid = Build.part(
		town,
		Vector3.new(7.2, 0.8, 4.2),
		CFrame.new(-108, 4.4, -60),
		Palette.Wood,
		M.WoodPlanks,
		{ Name = "CrateLid" }
	)
	local crateGlow = Build.part(
		town,
		Vector3.new(6, 0.2, 3),
		CFrame.new(-108, 4.05, -60),
		Palette.Glow,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(crateGlow, Palette.Glow, 14, 1)
	sign(
		town,
		CFrame.new(-108, 8, -57.7) * CFrame.Angles(0, math.pi, 0),
		Vector2.new(9, 2),
		"FORTUNE CRATE",
		`{Bastion.fortuneCratePrice}`
	)
	wallBuy(
		town,
		CFrame.new(-134.4, 6, -46) * CFrame.Angles(0, -math.pi / 2, 0),
		"BlastPikes",
		2000,
		"Chapel",
		wallBuys
	)
	dispenser(town, CFrame.new(-80, 0, -186) * CFrame.Angles(0, SOUTH, 0), "Hammerfall", "Chapel", tonics)

	-- Garrison Yard ---------------------------------------------------------------------------
	local barracks = Build.model("Barracks", town)
	Build.part(barracks, Vector3.new(60, 26, 26), CFrame.new(158, 13, -100), Palette.Brick, M.Brick)
	Build.part(barracks, Vector3.new(62, 1.2, 28), CFrame.new(158, 26.6, -100), Palette.Soot, M.Slate)
	for x = 134, 182, 12 do
		Build.part(
			barracks,
			Vector3.new(4, 5, 0.4),
			CFrame.new(x, 17, -113.2),
			Palette.Lamp,
			M.Neon,
			{ Transparency = 0.3 }
		)
	end
	Props.tower(town, Vector3.new(92, 0, -168), 14, 80, Palette.RoofTile)
	for _, x in { 100, 140, 175 } do
		Props.cannon(town, CFrame.new(x, 0, -150) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), 0))
	end
	house(town, 172, 22, NORTH, 26, 16, 1)
	house(town, 98, 22, NORTH, 26, 16, 2)
	wallBuy(
		town,
		CFrame.new(158, 7, -113.6) * CFrame.Angles(0, 0, 0),
		"ThresherGun",
		2500,
		"Garrison",
		wallBuys
	)
	dispenser(town, CFrame.new(186, 0, -20) * CFrame.Angles(0, WEST, 0), "Fleetfoot", "Garrison", tonics)

	-- Old Keep --------------------------------------------------------------------------------
	local keep = Build.model("Keep", town)
	Build.part(keep, Vector3.new(40, 96, 40), CFrame.new(0, 48, -130), Palette.WallStone, M.Cobblestone)
	for y = 20, 90, 18 do
		Build.part(keep, Vector3.new(42, 1.4, 42), CFrame.new(0, y, -130), Palette.Stone, M.Slate)
	end
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		Build.part(
			keep,
			Vector3.new(6, 6, 6),
			CFrame.new(math.cos(angle) * 18, 99, -130 + math.sin(angle) * 18),
			Palette.WallStone,
			M.Cobblestone
		)
	end
	Props.banner(keep, CFrame.new(0, 88, -109.6) * CFrame.Angles(0, math.pi, 0), Palette.Ribbon, 30)
	-- The boiler house against the keep's south face, with the Power lever.
	local boiler = Build.cylinder(keep, 22, 12, CFrame.new(0, 7, -102), Palette.Iron, M.CorrodedMetal)
	boiler.Name = "GreatBoiler"
	local firebox = Build.part(
		keep,
		Vector3.new(6, 4, 0.6),
		CFrame.new(0, 5, -95.8),
		Palette.Soot,
		M.Slate,
		{ Name = "Firebox" }
	)
	local leverBase = Build.part(
		keep,
		Vector3.new(3, 4, 3),
		CFrame.new(16, 2, -98),
		Palette.Gunmetal,
		M.Metal,
		{ Name = "LeverBase" }
	)
	local lever = Build.part(
		keep,
		Vector3.new(0.6, 6, 0.6),
		CFrame.new(16, 6.5, -98) * CFrame.Angles(math.rad(-35), 0, 0),
		Palette.Brass,
		M.Metal,
		{ Name = "PowerLever" }
	)
	Build.ball(keep, 1.2, CFrame.new(16, 9.3, -99.7), Palette.Dominion, M.SmoothPlastic)
	sign(
		keep,
		CFrame.new(16, 9, -95.2) * CFrame.Angles(0, math.pi, 0),
		Vector2.new(7, 1.8),
		"BOILER POWER",
		"LIGHT IT"
	)
	-- The Aether Forge: an anvil by a crucible of glowing Aether.
	local forge = Build.model("AetherForge", town)
	local anvil = Build.part(
		forge,
		Vector3.new(6, 3, 3),
		CFrame.new(-40, 3.5, -20),
		Palette.Gunmetal,
		M.Metal,
		{ Name = "Anvil" }
	)
	Build.part(forge, Vector3.new(3, 2, 2), CFrame.new(-40, 1, -20), Palette.Soot, M.Metal)
	local crucible = Build.cylinder(
		forge,
		4,
		7,
		CFrame.new(-48, 2.5, -20) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Iron,
		M.Metal
	)
	local melt = Build.cylinder(
		forge,
		0.4,
		6,
		CFrame.new(-48, 4.6, -20) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Aether,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(melt, Palette.Aether, 20, 0.4)
	local _ = crucible
	sign(
		forge,
		CFrame.new(-40, 8, -22),
		Vector2.new(9, 2),
		"AETHER FORGE",
		`{Bastion.forgePrice}`,
		Palette.Aether
	)
	dispenser(town, CFrame.new(40, 0, -20) * CFrame.Angles(0, WEST, 0), "Bellows", "Keep", tonics)
	for _, spot in
		{ Vector3.new(-30, 0, 20), Vector3.new(30, 0, 20), Vector3.new(-30, 0, -60), Vector3.new(30, 0, -60) }
	do
		local brazier = Build.column(town, 5, 3, spot + Vector3.new(0, 2.5, 0), Palette.Iron, M.Metal)
		local fire = Build.part(
			town,
			Vector3.new(2.4, 1, 2.4),
			CFrame.new(spot + Vector3.new(0, 5.4, 0)),
			Palette.Glow,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(fire, Palette.Glow, 18, 1.2)
		local _ = brazier
	end

	-- Lamps along the streets (dark until the Power is on), clutter and a few trees.
	for _, spot in
		{
			Vector3.new(-14, 0, 90),
			Vector3.new(14, 0, 180),
			Vector3.new(-14, 0, 180),
			Vector3.new(14, 0, 90),
			Vector3.new(-120, 0, 130),
			Vector3.new(120, 0, 130),
			Vector3.new(-170, 0, 110),
			Vector3.new(170, 0, 110),
			Vector3.new(-120, 0, -70),
			Vector3.new(120, 0, -70),
			Vector3.new(-170, 0, -40),
			Vector3.new(170, 0, -60),
			Vector3.new(-14, 0, -60),
			Vector3.new(14, 0, 0),
			Vector3.new(-14, 0, -170),
			Vector3.new(14, 0, -170),
		}
	do
		Props.lamp(town, spot)
	end
	for i, spot in
		{
			Vector3.new(-20, 0, 70),
			Vector3.new(26, 0, 186),
			Vector3.new(-160, 0, 176),
			Vector3.new(-80, 0, 150),
			Vector3.new(80, 0, 150),
			Vector3.new(160, 0, 176),
			Vector3.new(-180, 0, -170),
			Vector3.new(-100, 0, -110),
			Vector3.new(110, 0, -10),
			Vector3.new(176, 0, -176),
			Vector3.new(-50, 0, -170),
			Vector3.new(50, 0, -175),
		}
	do
		Props.clutter(town, CFrame.new(spot), i * 7)
	end
	Props.setLamps(town, false)

	return {
		id = "Emberwall",
		model = model,
		lighting = "EmberDusk",
		overview = { center = Vector3.new(0, 0, 20), radius = 300, height = 190 },
		bastion = {
			zones = zones(),
			startZone = "Square",
			gates = gates,
			wards = wards,
			breaches = breaches,
			wallBuys = wallBuys,
			tonics = tonics,
			power = {
				zone = "Keep",
				part = leverBase,
				lever = lever,
				firebox = firebox,
				boiler = boiler,
				position = leverBase.Position,
			},
			forge = {
				zone = "Keep",
				part = anvil,
				position = anvil.Position,
				display = CFrame.new(-40, 7.5, -20),
			},
			crate = {
				zone = "Chapel",
				part = cratePart,
				lid = lid,
				glow = crateGlow,
				position = cratePart.Position,
				display = CFrame.new(-108, 7, -60),
			},
			navMin = Vector2.new(-INNER + 2, -INNER + 2),
			navMax = Vector2.new(INNER - 2, INNER - 2),
			wardenEntry = CFrame.new(0, 0.4, -340),
			wallHeight = WALL_HEIGHT,
			bounds = { min = Vector3.new(-700, 0, -700), max = Vector3.new(700, 0, 700) },
			town = town,
		},
		cleanup = function()
			workspace.Terrain:Clear()
		end,
	}
end

return Emberwall.build
