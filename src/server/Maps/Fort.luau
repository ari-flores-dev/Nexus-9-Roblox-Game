--!strict
-- Fort: the fortified-town kit behind the Last Bastion maps (Emberwall uses its helpers; the
-- later maps use all of it). Every fort shares one ground plan, so the mode's gates, breaches,
-- wards and stations work the same everywhere, while each map dresses it in its own look:
--
--     Chapel slot   | Keep slot     | Garrison slot          (north is -Z)
--     Tannery slot  | Square slot   | Millrace slot
--
-- The slots keep these ids inside the code (the mode only needs them to be consistent); the
-- names players see come from the map's `zoneNames`. A map supplies the outside world, what
-- stands on each building plot, and extra scenery placed with `fort.scatter`/`fort.free`, which
-- keep it off streets, gates, stations, spawns and the Boiler Wagon's lane.
--
-- In Last Bastion the fort is sealed: gates are shut, wards stop the Skyhook Rig crossing locked
-- districts, stations are built and the lamps wait for the Power. In the PvP modes the gates
-- stand open, there are no wards or stations, and `fort.pvp` gives spawns, hills, a payload
-- route and wild giants for a fight across the town.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Gear = require(script.Parent.Parent.World.Gear)
local Props = require(script.Parent.Parent.World.Props)

local M = Enum.Material

local Fort = {}

Fort.HALF = 200 -- the town wall's center line
Fort.INNER = 192 -- its inner face
Fort.WALL_HEIGHT = 46
Fort.WALL_THICK = 16
Fort.DIVIDER_HEIGHT = 30
Fort.DIVIDER_THICK = 6
Fort.GATE_WIDTH = 16
Fort.GATE_HEIGHT = 20
Fort.BREACH_WIDTH = 14
Fort.BREACH_HEIGHT = 16
Fort.WARD_TOP = 420
Fort.MAIN_GATE_WIDTH = 20

local HALF, INNER = Fort.HALF, Fort.INNER
local WALL_HEIGHT, WALL_THICK = Fort.WALL_HEIGHT, Fort.WALL_THICK
local DIVIDER_HEIGHT, DIVIDER_THICK = Fort.DIVIDER_HEIGHT, Fort.DIVIDER_THICK
local GATE_WIDTH, GATE_HEIGHT = Fort.GATE_WIDTH, Fort.GATE_HEIGHT
local BREACH_WIDTH, BREACH_HEIGHT = Fort.BREACH_WIDTH, Fort.BREACH_HEIGHT
local WARD_TOP = Fort.WARD_TOP

Fort.NORTH, Fort.SOUTH, Fort.EAST, Fort.WEST = 0, math.pi, -math.pi / 2, math.pi / 2
local NORTH, SOUTH, EAST, WEST = Fort.NORTH, Fort.SOUTH, Fort.EAST, Fort.WEST

export type SpawnArea = { center: CFrame, halfSize: Vector2 }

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

-- A building plot: `cframe` sits on the ground at the footprint's center with the front facing
-- -Z. Kinds: "house" (a home or shop), "hall" (a district's big building), "tower" (something
-- tall to swing from; width = depth = its base).
export type Plot = { zone: string, kind: string, cframe: CFrame, width: number, depth: number }

export type Look = {
	wall: Color3?, -- curtain walls, district walls, corner towers and the keep
	wallMaterial: Enum.Material?,
	trim: Color3?, -- the darker courses and caps on them
	ground: Color3,
	groundMaterial: Enum.Material,
	street: Color3?,
	streetMaterial: Enum.Material?,
	roof: Color3?, -- corner tower and keep roofs
	banner: Color3?,
}

export type Spec = {
	name: string,
	modeId: string,
	seed: number,
	zoneNames: { [string]: string }, -- slot id -> the district's name
	look: Look,
	-- Builds what stands on a plot (the kit has already reserved its footprint).
	building: (town: Model, plot: Plot, rng: Random) -> (),
	-- Wall-buys per slot as { weaponId, price } pairs (defaults to Emberwall's set).
	wallBuys: { [string]: { { any } } }?,
	-- PvP only: keep soldiers inside the town wall (default true). Last Bastion always does.
	outerWard: boolean?,
}

export type Fort = {
	model: Model,
	town: Model,
	bastionMode: boolean,
	zoneRects: { [string]: { min: Vector2, max: Vector2 } },
	bastion: any?, -- the Last Bastion layout (nil in PvP)
	pvp: any, -- spawns, hills, payload and wild for the PvP modes
	free: (position: Vector3, radius: number) -> boolean,
	claim: (position: Vector3, radius: number) -> (),
	scatter: (zone: string?, count: number, radius: number, place: (Vector3, Random) -> ()) -> number,
}

-- Small helpers (Emberwall uses these too) ------------------------------------------------------

function Fort.area(x: number, z: number, yaw: number, halfX: number, halfZ: number, y: number?): SpawnArea
	return {
		center = CFrame.new(x, (y or 0) + 3, z) * CFrame.Angles(0, yaw, 0),
		halfSize = Vector2.new(halfX, halfZ),
	}
end

function Fort.invisible(part: BasePart, collide: boolean)
	part.Transparency = 1
	part.CanCollide = collide
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- A sign: a board with text on its front (-Z) face.
function Fort.sign(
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
-- offsets along it. `outward` points out of town. `holes` are offsets of other openings (a
-- main gate) of `holeWidth`, left for the caller to fill.
function Fort.townWall(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	outward: Vector3,
	gaps: { number },
	breaches: { Breach },
	zones: { string },
	holes: { number }?,
	holeWidth: number?
)
	local along = (b - a).Unit
	local length = (b - a).Magnitude
	local cuts: { { number } } = {}
	for _, gap in gaps do
		table.insert(cuts, { gap - BREACH_WIDTH / 2, gap + BREACH_WIDTH / 2 })
	end
	for _, hole in holes or ({} :: { number }) do
		local w = holeWidth or BREACH_WIDTH
		table.insert(cuts, { hole - w / 2, hole + w / 2 })
	end
	table.sort(cuts, function(x, y)
		return x[1] < y[1]
	end)
	local cursor = 0
	for _, cut in cuts do
		if cut[1] - cursor > 0.5 then
			Props.curtainWall(
				parent,
				a + along * cursor,
				a + along * cut[1],
				WALL_HEIGHT,
				WALL_THICK,
				outward
			)
		end
		cursor = cut[2]
	end
	if length - cursor > 0.5 then
		Props.curtainWall(parent, a + along * cursor, b, WALL_HEIGHT, WALL_THICK, outward)
	end
	local frame = CFrame.lookAt(Vector3.zero, along)
	for i, gap in gaps do
		local center = a + along * gap
		-- Lintel over the opening, a timber frame, and the plank barricade.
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
		Fort.invisible(blocker, true)
		local prompt: BasePart = Build.part(
			parent,
			Vector3.new(2, 2, 2),
			CFrame.new(face + inwardDir * 2.5 + Vector3.new(0, 4, 0)),
			Palette.Soot,
			M.Slate,
			{ Name = "BreachPrompt" }
		)
		Fort.invisible(prompt, false)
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
function Fort.divider(parent: Instance, a: Vector3, b: Vector3, gateOffsets: { number })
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
function Fort.gateLeaves(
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

-- A wall-buy: a timber board with the gun mounted on it and its name and price. The board's
-- front is the -Z face of `cframe`.
function Fort.wallBuy(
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
	Fort.invisible(anchor, false)
	Gear.display(
		weaponId,
		anchor,
		cframe * CFrame.new(-1.8, 0.2, -0.6) * CFrame.Angles(0, -math.pi / 2, 0),
		parent
	)
	local weapon = (Combat.Weapons :: any)[weaponId]
	Fort.sign(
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

-- A free-standing wall-buy: the board on two posts with a little roof, front toward `facing`.
function Fort.postedWallBuy(
	parent: Instance,
	position: Vector3,
	facing: Vector3,
	weaponId: string,
	price: number,
	zone: string,
	list: { any }
)
	local base = CFrame.lookAt(position, position + facing)
	for _, x in { -3.9, 3.9 } do
		Build.part(parent, Vector3.new(0.8, 11, 0.8), base * CFrame.new(x, 5.5, 0.4), Palette.Timber, M.Wood)
	end
	Build.part(
		parent,
		Vector3.new(9.6, 0.6, 3),
		base * CFrame.new(0, 11.2, 0) * CFrame.Angles(math.rad(-14), 0, 0),
		Palette.RoofSlate,
		M.Slate
	)
	Build.part(parent, Vector3.new(8, 5, 0.4), base * CFrame.new(0, 6, 0.5), Palette.Wood, M.WoodPlanks)
	Fort.wallBuy(parent, base * CFrame.new(0, 6, 0), weaponId, price, zone, list)
end

-- A tonic dispenser: a brass cabinet with a big bottle behind glass in the tonic's color. Its
-- front is the -Z face of `cframe`.
function Fort.dispenser(parent: Instance, cframe: CFrame, tonicId: string, zone: string, list: { any })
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
	Build.column(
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
	Fort.sign(
		model,
		cframe * CFrame.new(0, 9, -2.25),
		Vector2.new(5.8, 1.6),
		string.upper(tonic.displayName),
		`{tonic.price}`,
		tonic.color
	)
	table.insert(list, { zone = zone, tonic = tonicId, part = body, glass = glass, position = body.Position })
end

-- Recolors every part under `root` that has color `from` (and its material, if given).
function Fort.tint(root: Instance, from: Color3, to: Color3, material: Enum.Material?)
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") and part.Color == from then
			part.Color = to
			if material then
				part.Material = material
			end
		end
	end
end

-- A sloping slab across x (`width` wide) whose top runs from y = 0 at `fromZ` to y = `drop`
-- (negative) at `toZ`: the side of a ridge or a beach running into the sea.
function Fort.slope(
	parent: Instance,
	drop: number,
	fromZ: number,
	toZ: number,
	width: number,
	color: Color3,
	material: Enum.Material
): Part
	local run = toZ - fromZ
	local angle = math.atan2(-drop, run)
	local length = math.sqrt(run * run + drop * drop)
	local top = CFrame.new(0, drop / 2, (fromZ + toZ) / 2) * CFrame.Angles(angle, 0, 0)
	return Build.part(
		parent,
		Vector3.new(width, 8, length + 2),
		top * CFrame.new(0, -4, 0),
		color,
		material,
		{ Name = "Slope" }
	)
end

-- The shared ground plan --------------------------------------------------------------------------

local RECTS: { [string]: { min: Vector2, max: Vector2 } } = {
	Square = { min = Vector2.new(-62, 46), max = Vector2.new(62, INNER) },
	Tannery = { min = Vector2.new(-INNER, 46), max = Vector2.new(-68, INNER) },
	Millrace = { min = Vector2.new(68, 46), max = Vector2.new(INNER, INNER) },
	Chapel = { min = Vector2.new(-INNER, -INNER), max = Vector2.new(-68, 40) },
	Garrison = { min = Vector2.new(68, -INNER), max = Vector2.new(INNER, 40) },
	Keep = { min = Vector2.new(-62, -INNER), max = Vector2.new(62, 40) },
}

local ZONE_SPAWNS: { [string]: { number } } = {
	Square = { 0, 150, 26, 12 },
	Tannery = { -130, 118, 20, 14 },
	Millrace = { 130, 118, 20, 14 },
	Chapel = { -105, -60, 14, 20 },
	Garrison = { 105, -40, 14, 20 },
	Keep = { 0, -40, 26, 14 },
}

-- { zone, kind, x, z, facing, width, depth }
local PLOTS: { { any } } = {
	{ "Square", "house", -44, 64, SOUTH, 30, 24 },
	{ "Square", "house", 44, 64, SOUTH, 30, 24 },
	{ "Square", "house", -48, 170, EAST, 22, 20 },
	{ "Square", "house", 48, 170, WEST, 22, 20 },
	{ "Square", "tower", -40, 100, SOUTH, 12, 12 },
	{ "Tannery", "house", -92, 68, SOUTH, 26, 22 },
	{ "Tannery", "house", -172, 68, SOUTH, 26, 20 },
	{ "Tannery", "house", -96, 176, NORTH, 26, 18 },
	{ "Tannery", "tower", -164, 150, SOUTH, 12, 12 },
	{ "Millrace", "house", 92, 68, SOUTH, 26, 22 },
	{ "Millrace", "house", 172, 68, SOUTH, 26, 20 },
	{ "Millrace", "house", 96, 176, NORTH, 26, 18 },
	{ "Millrace", "tower", 164, 150, SOUTH, 12, 12 },
	{ "Chapel", "hall", -158, -60, EAST, 60, 30 },
	{ "Chapel", "house", -175, 20, NORTH, 24, 18 },
	{ "Chapel", "house", -100, 22, NORTH, 30, 16 },
	{ "Chapel", "tower", -158, -110, EAST, 16, 16 },
	{ "Garrison", "hall", 164, -100, NORTH, 48, 26 },
	{ "Garrison", "house", 172, 22, NORTH, 26, 16 },
	{ "Garrison", "house", 98, 22, NORTH, 26, 16 },
	{ "Garrison", "tower", 92, -168, NORTH, 14, 14 },
}

local DEFAULT_WALL_BUYS: { [string]: { { any } } } = {
	Square = { { "LeverCarbine", 500 }, { "BulldogRevolver", 750 } },
	Tannery = { { "TrenchSweeper", 1200 }, { "DrumTrenchGun", 1000 } },
	Millrace = { { "IronsideRifle", 1400 }, { "HarrierCarbine", 750 } },
	Chapel = { { "BlastPikes", 2000 } },
	Garrison = { { "ThresherGun", 2500 } },
}

-- Where each slot's wall-buys stand: { x, z, facing x, facing z }.
local WALL_BUY_SPOTS: { [string]: { { number } } } = {
	Square = { { -36, 84, 0, 1 }, { 36, 84, 0, 1 } },
	Tannery = { { -92, 86, 0, 1 }, { -96, 160, 0, -1 } },
	Millrace = { { 92, 86, 0, 1 }, { 96, 160, 0, -1 } },
	Chapel = { { -100, -130, 0, 1 } },
	Garrison = { { 104, -124, 0, 1 } },
}

-- Tonic dispensers against the town wall: { tonic, zone, x, z, yaw }.
local TONICS: { { any } } = {
	{ "SecondWind", "Square", 16, 186, NORTH },
	{ "Quickhand", "Tannery", -186, 128, EAST },
	{ "Ironhide", "Millrace", 186, 120, WEST },
	{ "Hammerfall", "Chapel", -80, -186, SOUTH },
	{ "Fleetfoot", "Garrison", 186, -20, WEST },
	{ "Bellows", "Keep", 40, -20, WEST },
}

local LAMPS = {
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

-- PvP: the hills, and the Boiler Wagon's road from the Square through the Keep Steps gate.
local HILLS = {
	Vector3.new(0, 0, 4),
	Vector3.new(-130, 0, 150),
	Vector3.new(130, 0, 150),
	Vector3.new(-105, 0, -16),
	Vector3.new(105, 0, -40),
}
local PAYLOAD_PATH = {
	Vector3.new(0, 0, 182),
	Vector3.new(0, 0, 150),
	Vector3.new(0, 0, 100),
	Vector3.new(0, 0, 70),
	Vector3.new(0, 0, 43),
	Vector3.new(0, 0, 0),
	Vector3.new(0, 0, -40),
	Vector3.new(0, 0, -84),
}

-- Rectangles nothing else may be built on: streets, wall bands, the keep core, the wagon lane.
local KEEP_OUT: { { number } } = {
	{ -12, -INNER, 12, INNER }, -- main street (and the wagon lane)
	{ -INNER, 111, INNER, 129 },
	{ -INNER, -89, INNER, -71 },
	{ -138, -INNER, -122, INNER },
	{ 122, -INNER, 138, INNER },
	{ -73, -INNER, -57, INNER }, -- district walls and their gates
	{ 57, -INNER, 73, INNER },
	{ -INNER, 35, INNER, 51 },
	{ -HALF, -HALF, HALF, -INNER + 8 }, -- inside the town wall's buttresses
	{ -HALF, INNER - 8, HALF, HALF },
	{ -HALF, -HALF, -INNER + 8, HALF },
	{ INNER - 8, -HALF, HALF, HALF },
	{ -56, -INNER, 56, -88 }, -- the keep, its boiler house and lever
	{ -56, -30, -30, -10 }, -- the Aether Forge
}

function Fort.build(parent: Instance, spec: Spec): Fort
	local model = Build.model(spec.name, parent)
	local rng = Random.new(spec.seed)
	local town = Build.model("Town", model)
	local bastionMode = spec.modeId == "Bastion"
	local look = spec.look

	-- Keep-out bookkeeping for the map's own scenery.
	local claims: { { number } } = {}
	for _, r in KEEP_OUT do
		table.insert(claims, { r[1], r[2], r[3], r[4] })
	end
	local function claim(position: Vector3, radius: number)
		table.insert(
			claims,
			{ position.X - radius, position.Z - radius, position.X + radius, position.Z + radius }
		)
	end
	local function free(position: Vector3, radius: number): boolean
		for _, r in claims do
			if
				position.X + radius > r[1]
				and position.X - radius < r[3]
				and position.Z + radius > r[2]
				and position.Z - radius < r[4]
			then
				return false
			end
		end
		return true
	end

	-- Ground and streets.
	Build.part(
		town,
		Vector3.new(2 * HALF + 24, 4, 2 * HALF + 24),
		CFrame.new(0, -1.85, 0),
		look.ground,
		look.groundMaterial,
		{ Name = "TownGround" }
	)
	local streets = Build.model("Streets", town)
	Props.street(streets, Vector3.new(0, 0, -186), Vector3.new(0, 0, 186), 24)
	Props.street(streets, Vector3.new(-186, 0, 120), Vector3.new(186, 0, 120), 18)
	Props.street(streets, Vector3.new(-186, 0, -80), Vector3.new(186, 0, -80), 18)
	Props.street(streets, Vector3.new(-130, 0, -186), Vector3.new(-130, 0, 186), 16)
	Props.street(streets, Vector3.new(130, 0, -186), Vector3.new(130, 0, 186), 16)
	if look.street then
		Fort.tint(streets, Palette.Cobble, look.street, look.streetMaterial)
	end

	-- The town wall: breaches, corner towers and the south gatehouse.
	local walls = Build.model("Walls", town)
	local breaches: { Breach } = {}
	Fort.townWall(
		walls,
		Vector3.new(-HALF, 0, HALF),
		Vector3.new(HALF, 0, HALF),
		Vector3.new(0, 0, 1),
		{ 35, 165, 235, 365 },
		breaches,
		{ "Tannery", "Square", "Square", "Millrace" },
		{ HALF },
		Fort.MAIN_GATE_WIDTH
	)
	Fort.townWall(
		walls,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(0, 0, -1),
		{ 80, 175, 225, 320 },
		breaches,
		{ "Chapel", "Keep", "Keep", "Garrison" }
	)
	Fort.townWall(
		walls,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(-HALF, 0, HALF),
		Vector3.new(-1, 0, 0),
		{ 60, 140, 300, 360 },
		breaches,
		{ "Chapel", "Chapel", "Tannery", "Tannery" }
	)
	Fort.townWall(
		walls,
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(HALF, 0, HALF),
		Vector3.new(1, 0, 0),
		{ 60, 140, 300, 360 },
		breaches,
		{ "Garrison", "Garrison", "Millrace", "Millrace" }
	)
	for _, x in { -HALF, HALF } do
		for _, z in { -HALF, HALF } do
			Props.tower(walls, Vector3.new(x, 0, z), 28, 72, look.roof or Palette.RoofTile)
		end
	end
	-- Gatehouse: two towers over the main gate. The portcullis is down in Last Bastion (giants
	-- use the breaches) and up in PvP, when the road into town is open.
	local gw = Fort.MAIN_GATE_WIDTH
	for _, side in { -1, 1 } do
		Build.part(
			walls,
			Vector3.new(12, 62, 24),
			CFrame.new(side * (gw / 2 + 6), 31, HALF),
			Palette.WallStone,
			M.Cobblestone
		)
		for _, y in { 20, 40, 60 } do
			Build.part(
				walls,
				Vector3.new(13, 1.4, 25),
				CFrame.new(side * (gw / 2 + 6), y, HALF),
				Palette.Stone,
				M.Slate
			)
		end
	end
	Build.part(
		walls,
		Vector3.new(gw, 62 - 24, 24),
		CFrame.new(0, 24 + (62 - 24) / 2, HALF),
		Palette.WallStone,
		M.Cobblestone
	)
	local portcullis = Build.model("Portcullis", walls)
	local raised = if bastionMode then 0 else 21
	for i = 0, 6 do
		Build.part(
			portcullis,
			Vector3.new(0.8, 24, 0.8),
			CFrame.new(-gw / 2 + 1.5 + i * (gw - 3) / 6, 12 + raised, HALF),
			Palette.Iron,
			M.CorrodedMetal
		)
	end
	for _, y in { 4, 12, 20 } do
		Build.part(
			portcullis,
			Vector3.new(gw, 0.8, 0.8),
			CFrame.new(0, y + raised, HALF),
			Palette.Iron,
			M.CorrodedMetal
		)
	end
	if bastionMode then
		local seal = Build.part(walls, Vector3.new(gw, 24, 4), CFrame.new(0, 12, HALF), Palette.Soot, M.Slate)
		Fort.invisible(seal, true)
	end
	Props.banner(
		walls,
		CFrame.new(0, 58, HALF - 12.4) * CFrame.Angles(0, math.pi, 0),
		look.banner or Palette.Ribbon,
		22
	)
	Props.banner(walls, CFrame.new(0, 58, HALF + 12.4), look.banner or Palette.Ribbon, 22)

	-- District walls and their gates.
	local districtWalls = Build.model("DistrictWalls", town)
	Fort.divider(districtWalls, Vector3.new(-65, 0, -INNER), Vector3.new(-65, 0, INNER), { 112, 312 })
	Fort.divider(districtWalls, Vector3.new(65, 0, -INNER), Vector3.new(65, 0, INNER), { 112, 312 })
	Fort.divider(districtWalls, Vector3.new(-INNER, 0, 43), Vector3.new(INNER, 0, 43), { 62, 192, 322 })

	local names = spec.zoneNames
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
		local leaves, open = Fort.gateLeaves(districtWalls, center, along, swing)
		if not bastionMode then
			for i, leaf in leaves do
				leaf.CFrame = open[i]
			end
			return
		end
		local prompt: BasePart = Build.part(
			districtWalls,
			Vector3.new(2, 2, 2),
			CFrame.new(center + Vector3.new(0, 4, 0)),
			Palette.Soot,
			M.Slate,
			{ Name = "GatePrompt" }
		)
		Fort.invisible(prompt, false)
		for _, dir in { swing, -swing } do
			local at = center + Vector3.new(0, GATE_HEIGHT + 4.5, 0) + dir * (DIVIDER_THICK / 2 + 0.8)
			Fort.sign(
				districtWalls,
				CFrame.lookAt(at, at + dir),
				Vector2.new(12, 3.4),
				string.upper(label),
				`{price}`
			)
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
	gate("A", "Square", "Tannery", 750, names.Tannery, Vector3.new(-65, 0, 120), Z, -X)
	gate("B", "Square", "Millrace", 750, names.Millrace, Vector3.new(65, 0, 120), Z, X)
	gate("C", "Tannery", "Chapel", 1000, names.Chapel, Vector3.new(-130, 0, 43), X, -Z)
	gate("D", "Millrace", "Garrison", 1000, names.Garrison, Vector3.new(130, 0, 43), X, -Z)
	gate("E", "Chapel", "Keep", 1250, names.Keep, Vector3.new(-65, 0, -80), Z, X)
	gate("F", "Garrison", "Keep", 1250, names.Keep, Vector3.new(65, 0, -80), Z, -X)
	gate("G", "Square", "Keep", 2000, names.Keep, Vector3.new(0, 0, 43), X, -Z)

	-- Wards (Last Bastion): invisible walls above the district walls so locked districts can't
	-- be reached over the top with the Rig, and around the town so nobody leaves over the wall.
	local wards: { Ward } = {}
	if bastionMode then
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
			Fort.invisible(part, true)
			table.insert(wards, { zones = zonePair, parts = { part } })
		end
		ward({ "Square", "Tannery" }, Vector3.new(-65, 0, 43), Vector3.new(-65, 0, HALF + 10))
		ward({ "Square", "Millrace" }, Vector3.new(65, 0, 43), Vector3.new(65, 0, HALF + 10))
		ward({ "Chapel", "Keep" }, Vector3.new(-65, 0, -HALF - 10), Vector3.new(-65, 0, 43))
		ward({ "Garrison", "Keep" }, Vector3.new(65, 0, -HALF - 10), Vector3.new(65, 0, 43))
		ward({ "Tannery", "Chapel" }, Vector3.new(-HALF - 10, 0, 43), Vector3.new(-65, 0, 43))
		ward({ "Square", "Keep" }, Vector3.new(-65, 0, 43), Vector3.new(65, 0, 43))
		ward({ "Millrace", "Garrison" }, Vector3.new(65, 0, 43), Vector3.new(HALF + 10, 0, 43))
	end
	if bastionMode or spec.outerWard ~= false then
		for _, s in
			{
				{ Vector3.new(-HALF - 9, 0, 0), Vector3.new(2, 0, 2 * HALF + 40) },
				{ Vector3.new(HALF + 9, 0, 0), Vector3.new(2, 0, 2 * HALF + 40) },
				{ Vector3.new(0, 0, -HALF - 9), Vector3.new(2 * HALF + 40, 0, 2) },
				{ Vector3.new(0, 0, HALF + 9), Vector3.new(2 * HALF + 40, 0, 2) },
			}
		do
			local outer = Build.part(
				town,
				Vector3.new(s[2].X, WARD_TOP, s[2].Z),
				CFrame.new(s[1] + Vector3.new(0, WARD_TOP / 2, 0)),
				Palette.Aether,
				M.ForceField,
				{ Name = "OuterWard" }
			)
			Fort.invisible(outer, true)
		end
	end

	-- The keep: a great stone tower, its boiler house and (in Last Bastion) the Power lever.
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
	-- Tinted now, so the colors below (and the map's buildings) stay as they are.
	if look.wall then
		Fort.tint(town, Palette.WallStone, look.wall, look.wallMaterial)
	end
	if look.trim then
		Fort.tint(town, Palette.Stone, look.trim)
	end
	Props.banner(
		keep,
		CFrame.new(0, 88, -109.6) * CFrame.Angles(0, math.pi, 0),
		look.banner or Palette.Ribbon,
		30
	)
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
	local stack = Build.column(keep, 30, 3, Vector3.new(-8, 20, -102), Palette.Soot, M.Metal)
	local smokeTop = Instance.new("Attachment")
	smokeTop.Position = Vector3.new(15, 0, 0) -- the column's axis is its local X
	smokeTop.Parent = stack
	Build.smoke(smokeTop, Color3.fromRGB(70, 66, 66), 3, 8)

	-- Plots: the map decides what stands on each.
	for _, p in PLOTS do
		local plot: Plot = {
			zone = p[1],
			kind = p[2],
			cframe = CFrame.new(p[3], 0, p[4]) * CFrame.Angles(0, p[5], 0),
			width = p[6],
			depth = p[7],
		}
		local radius = math.max(p[6], p[7]) / 2
		claim(Vector3.new(p[3], 0, p[4]), radius + 2)
		spec.building(town, plot, rng)
	end

	-- Spawns and hills stay clear.
	for _, s in ZONE_SPAWNS do
		table.insert(claims, { s[1] - s[3], s[2] - s[4], s[1] + s[3], s[2] + s[4] })
	end
	for _, hill in HILLS do
		claim(hill, 14)
	end

	-- Stations (Last Bastion only).
	local wallBuys = {}
	local tonics = {}
	local stations = Build.model("Stations", town)
	local power: any, forge: any, crate: any = nil, nil, nil
	if bastionMode then
		for zone, list in spec.wallBuys or DEFAULT_WALL_BUYS do
			for i, entry in list do
				local spot = (WALL_BUY_SPOTS[zone] or {})[i]
				if spot then
					local position = Vector3.new(spot[1], 0, spot[2])
					Fort.postedWallBuy(
						stations,
						position,
						Vector3.new(spot[3], 0, spot[4]),
						entry[1],
						entry[2],
						zone,
						wallBuys
					)
					claim(position, 8)
				end
			end
		end
		for _, t in TONICS do
			local cframe = CFrame.new(t[3], 0, t[4]) * CFrame.Angles(0, t[5], 0)
			Fort.dispenser(stations, cframe, t[1], t[2], tonics)
			claim(cframe.Position, 8)
		end

		local leverBase = Build.part(
			stations,
			Vector3.new(3, 4, 3),
			CFrame.new(16, 2, -98),
			Palette.Gunmetal,
			M.Metal,
			{ Name = "LeverBase" }
		)
		local lever = Build.part(
			stations,
			Vector3.new(0.6, 6, 0.6),
			CFrame.new(16, 6.5, -98) * CFrame.Angles(math.rad(-35), 0, 0),
			Palette.Brass,
			M.Metal,
			{ Name = "PowerLever" }
		)
		Build.ball(stations, 1.2, CFrame.new(16, 9.3, -99.7), Palette.Dominion, M.SmoothPlastic)
		Fort.sign(
			stations,
			CFrame.new(16, 9, -95.2) * CFrame.Angles(0, math.pi, 0),
			Vector2.new(7, 1.8),
			"BOILER POWER",
			"LIGHT IT"
		)
		power = {
			zone = "Keep",
			part = leverBase,
			lever = lever,
			firebox = firebox,
			boiler = boiler,
			position = leverBase.Position,
		}

		-- The Aether Forge: an anvil by a crucible of glowing Aether.
		local forgeModel = Build.model("AetherForge", stations)
		local anvil = Build.part(
			forgeModel,
			Vector3.new(6, 3, 3),
			CFrame.new(-40, 3.5, -20),
			Palette.Gunmetal,
			M.Metal,
			{ Name = "Anvil" }
		)
		Build.part(forgeModel, Vector3.new(3, 2, 2), CFrame.new(-40, 1, -20), Palette.Soot, M.Metal)
		Build.cylinder(
			forgeModel,
			4,
			7,
			CFrame.new(-48, 2.5, -20) * CFrame.Angles(0, 0, math.pi / 2),
			Palette.Iron,
			M.Metal
		)
		local melt = Build.cylinder(
			forgeModel,
			0.4,
			6,
			CFrame.new(-48, 4.6, -20) * CFrame.Angles(0, 0, math.pi / 2),
			Palette.Aether,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(melt, Palette.Aether, 20, 0.4)
		Fort.sign(
			forgeModel,
			CFrame.new(-40, 8, -22),
			Vector2.new(9, 2),
			"AETHER FORGE",
			`{Bastion.forgePrice}`,
			Palette.Aether
		)
		forge =
			{ zone = "Keep", part = anvil, position = anvil.Position, display = CFrame.new(-40, 7.5, -20) }

		-- The Fortune Crate.
		local at = Vector3.new(-108, 0, -60)
		local cratePart = Build.part(
			stations,
			Vector3.new(7, 4, 4),
			CFrame.new(at + Vector3.new(0, 2, 0)),
			Palette.Wood,
			M.WoodPlanks,
			{ Name = "FortuneCrate" }
		)
		for _, y in { 0.4, 3.6 } do
			Build.part(
				stations,
				Vector3.new(7.2, 0.3, 4.2),
				CFrame.new(at + Vector3.new(0, y, 0)),
				Palette.Brass,
				M.Metal
			)
		end
		local lid = Build.part(
			stations,
			Vector3.new(7.2, 0.8, 4.2),
			CFrame.new(at + Vector3.new(0, 4.4, 0)),
			Palette.Wood,
			M.WoodPlanks,
			{ Name = "CrateLid" }
		)
		local glow = Build.part(
			stations,
			Vector3.new(6, 0.2, 3),
			CFrame.new(at + Vector3.new(0, 4.05, 0)),
			Palette.Glow,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(glow, Palette.Glow, 14, 1)
		Fort.sign(
			stations,
			CFrame.new(at + Vector3.new(0, 8, 2.3)) * CFrame.Angles(0, math.pi, 0),
			Vector2.new(9, 2),
			"FORTUNE CRATE",
			`{Bastion.fortuneCratePrice}`
		)
		crate = {
			zone = "Chapel",
			part = cratePart,
			lid = lid,
			glow = glow,
			position = cratePart.Position,
			display = CFrame.new(at + Vector3.new(0, 7, 0)),
		}
	end
	claim(Vector3.new(-108, 0, -60), 8)
	claim(Vector3.new(40, 0, -20), 8)

	-- Braziers in the keep yard and lamps along the streets (dark until the Power is on).
	for _, spot in
		{ Vector3.new(-30, 0, 20), Vector3.new(30, 0, 20), Vector3.new(-30, 0, -60), Vector3.new(30, 0, -60) }
	do
		Build.column(town, 5, 3, spot + Vector3.new(0, 2.5, 0), Palette.Iron, M.Metal)
		local fire = Build.part(
			town,
			Vector3.new(2.4, 1, 2.4),
			CFrame.new(spot + Vector3.new(0, 5.4, 0)),
			Palette.Glow,
			M.Neon,
			{ CanCollide = false }
		)
		Build.light(fire, Palette.Glow, 18, 1.2)
		claim(spot, 4)
	end
	for _, spot in LAMPS do
		Props.lamp(town, spot)
		claim(spot, 3)
	end
	if bastionMode then
		Props.setLamps(town, false)
	end

	-- Scatters scenery in a slot (or anywhere in town) on free ground; returns how many fit.
	local function scatter(
		zone: string?,
		count: number,
		radius: number,
		place: (Vector3, Random) -> ()
	): number
		local placed = 0
		for _ = 1, count * 12 do
			if placed >= count then
				break
			end
			local rect = if zone
				then RECTS[zone]
				else { min = Vector2.new(-INNER, -INNER), max = Vector2.new(INNER, INNER) }
			local position = Vector3.new(
				rng:NextNumber(rect.min.X + radius, rect.max.X - radius),
				0,
				rng:NextNumber(rect.min.Y + radius, rect.max.Y - radius)
			)
			if free(position, radius) then
				claim(position, radius)
				place(position, rng)
				placed += 1
			end
		end
		return placed
	end

	-- The layout Last Bastion reads.
	local bastion = nil
	if bastionMode then
		local zones: { [string]: Zone } = {}
		for id, rect in RECTS do
			local s = ZONE_SPAWNS[id]
			zones[id] = {
				id = id,
				name = names[id],
				min = rect.min,
				max = rect.max,
				spawn = Fort.area(s[1], s[2], 0, s[3], s[4]),
			}
		end
		bastion = {
			zones = zones,
			startZone = "Square",
			gates = gates,
			wards = wards,
			breaches = breaches,
			wallBuys = wallBuys,
			tonics = tonics,
			power = power,
			forge = forge,
			crate = crate,
			navMin = Vector2.new(-INNER + 2, -INNER + 2),
			navMax = Vector2.new(INNER - 2, INNER - 2),
			wardenEntry = CFrame.new(0, 0.4, -340),
			wallHeight = WALL_HEIGHT,
			bounds = { min = Vector3.new(-700, 0, -700), max = Vector3.new(700, 0, 700) },
			town = town,
		}
	end

	-- PvP inside the walls: the Dominion come in from the Square, the Concord hold the Keep.
	local south, north = Match.Attackers, Match.Defenders
	local area = Fort.area
	local pvp = {
		spawns = {
			[south] = area(0, 172, NORTH, 26, 10),
			[north] = area(0, -50, SOUTH, 26, 10),
		},
		hills = HILLS,
		payload = {
			path = PAYLOAD_PATH,
			checkpoints = { 3, 5, 8 },
			spawns = {
				{ [south] = area(0, 176, NORTH, 26, 8), [north] = area(0, -40, SOUTH, 26, 12) },
				{ [south] = area(0, 160, NORTH, 26, 10), [north] = area(0, -50, SOUTH, 26, 10) },
				{ [south] = area(0, 96, NORTH, 26, 10), [north] = area(-110, -160, EAST, 14, 12) },
			},
		},
		wild = {
			giantSpawn = CFrame.new(-100, 0.4, -10),
			roamMin = Vector3.new(-170, 0.4, -170),
			roamMax = Vector3.new(170, 0.4, 170),
			wholeMin = Vector3.new(-180, 0.4, -180),
			wholeMax = Vector3.new(180, 0.4, 180),
			wardenEntry = CFrame.new(0, 0.4, -340),
		},
	}

	return {
		model = model,
		town = town,
		bastionMode = bastionMode,
		zoneRects = RECTS,
		bastion = bastion,
		pvp = pvp,
		free = free,
		claim = claim,
		scatter = scatter,
	}
end

-- The Info a fort map returns, from the fort and the map's own lighting and camera.
function Fort.info(id: string, fort: Fort, lighting: string, cleanup: (() -> ())?): any
	return {
		id = id,
		model = fort.model,
		lighting = lighting,
		overview = { center = Vector3.new(0, 0, 20), radius = 300, height = 190 },
		spawns = fort.pvp.spawns,
		hills = fort.pvp.hills,
		payload = fort.pvp.payload,
		wild = fort.pvp.wild,
		bastion = fort.bastion,
		cleanup = cleanup,
	}
end

return Fort
