--!strict
-- Town building kit for the walled-city maps (Stonegate Garrison, Emberwall and the later
-- maps): half-timbered houses, towers, curtain walls with walkways, gates, trees, lamps and
-- street clutter. Everything is solid where it looks solid, so the Skyhook Rig can hook any
-- wall, roof or tower and soldiers can run along the roofs.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Props = {}

local M = Enum.Material

-- Tag for lamps that light up when Last Bastion's Power comes on (all lamps start lit in PvP).
Props.LAMP_TAG = "TownLamp"

export type HouseOptions = {
	roof: Color3?,
	stories: number?, -- timber stories above the stone ground floor (default 1 or 2)
	plaster: Color3?,
	chimney: boolean?,
	flatRoof: boolean?, -- a walkable flat roof with a parapet instead of a gable
}

-- A gable roof from two tilted plates over a `width` x `length` footprint at height `y`,
-- ridge along the local Z axis.
function Props.gableRoof(
	parent: Instance,
	cframe: CFrame,
	width: number,
	length: number,
	color: Color3,
	pitch: number?
)
	local angle = math.rad(pitch or 30)
	local half = width / 2
	local plateWidth = half / math.cos(angle) + 1.4
	local rise = (half / 2) * math.tan(angle)
	for _, sign in { -1, 1 } do
		Build.part(
			parent,
			Vector3.new(plateWidth, 1, length + 2.4),
			cframe * CFrame.new(sign * half / 2, rise, 0) * CFrame.Angles(0, 0, -sign * angle),
			color,
			M.Slate
		)
	end
	Build.part(
		parent,
		Vector3.new(1.4, 1.4, length + 2.6),
		cframe * CFrame.new(0, 2 * rise + 0.3, 0),
		Palette.Timber,
		M.Wood
	)
	-- Gable ends: wedge-shaped plaster triangles so the roof reads closed from the street.
	for _, sign in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.Size = Vector3.new(1, 2 * rise, half)
		wedge.Color = Palette.Plaster
		wedge.Material = M.SmoothPlastic
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		for _, side in { -1, 1 } do
			local w = wedge:Clone()
			w.CFrame = cframe
				* CFrame.new(side * half / 2, rise, sign * (length / 2 - 0.5))
				* CFrame.Angles(0, if side < 0 then math.pi / 2 else -math.pi / 2, 0)
			w.Parent = parent
		end
		wedge:Destroy()
	end
end

-- A half-timbered house: a stone ground floor, plastered timber-frame stories with dark beams,
-- warm windows, a gable (or flat) roof and a chimney. `cframe` sits on the ground at the
-- footprint's center; the front faces -Z.
function Props.house(
	parent: Instance,
	cframe: CFrame,
	width: number,
	depth: number,
	options: HouseOptions?
): Model
	local opts: HouseOptions = options or {}
	local model = Build.model("House", parent)
	local stories = opts.stories or 1
	local groundHeight = 12
	local storyHeight = 10
	local height = groundHeight + stories * storyHeight
	local plaster = opts.plaster or Palette.Plaster
	-- Stone ground floor and the timber stories as solid blocks.
	Build.part(
		model,
		Vector3.new(width, groundHeight, depth),
		cframe * CFrame.new(0, groundHeight / 2, 0),
		Palette.WallStone,
		M.Cobblestone
	)
	Build.part(
		model,
		Vector3.new(width + 1.2, stories * storyHeight, depth + 1.2),
		cframe * CFrame.new(0, groundHeight + stories * storyHeight / 2, 0),
		plaster,
		M.SmoothPlastic
	)
	-- Beams: corner posts, a band at every floor and braces on the long walls.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Build.part(
				model,
				Vector3.new(1.2, stories * storyHeight, 1.2),
				cframe
					* CFrame.new(
						sx * (width / 2 + 0.4),
						groundHeight + stories * storyHeight / 2,
						sz * (depth / 2 + 0.4)
					),
				Palette.Timber,
				M.Wood
			)
		end
	end
	for floor = 0, stories do
		local y = groundHeight + floor * storyHeight
		Build.part(
			model,
			Vector3.new(width + 1.8, 0.9, depth + 1.8),
			cframe * CFrame.new(0, y, 0),
			Palette.Timber,
			M.Wood
		)
	end
	-- Windows on the front and back, warm-lit, with a beam between each.
	local columns = math.max(1, math.floor(width / 9))
	for floor = 1, stories do
		local y = groundHeight + (floor - 0.5) * storyHeight
		for c = 1, columns do
			local x = -width / 2 + (c - 0.5) * width / columns
			for _, sz in { -1, 1 } do
				local window = Build.part(
					model,
					Vector3.new(3, 4, 0.4),
					cframe * CFrame.new(x, y, sz * (depth / 2 + 0.7)),
					Palette.Lamp,
					M.Neon,
					{ Transparency = 0.25 }
				)
				window.Name = "Window"
				Build.part(
					model,
					Vector3.new(4.2, 0.5, 0.6),
					cframe * CFrame.new(x, y - 2.4, sz * (depth / 2 + 0.8)),
					Palette.Timber,
					M.Wood
				)
			end
			if c < columns then
				local bx = -width / 2 + c * width / columns
				for _, sz in { -1, 1 } do
					Build.part(
						model,
						Vector3.new(0.8, storyHeight, 0.5),
						cframe * CFrame.new(bx, y, sz * (depth / 2 + 0.75)),
						Palette.Timber,
						M.Wood
					)
				end
			end
		end
	end
	-- A door and two lower windows with shutters on the front.
	Build.part(
		model,
		Vector3.new(4.5, 8, 0.5),
		cframe * CFrame.new(0, 4, -depth / 2 - 0.2),
		Palette.Timber,
		M.WoodPlanks
	)
	for _, x in { -width / 3, width / 3 } do
		if math.abs(x) > 4 then
			Build.part(
				model,
				Vector3.new(3, 3.4, 0.4),
				cframe * CFrame.new(x, 6.5, -depth / 2 - 0.2),
				Palette.Soot,
				M.Glass
			)
			Build.part(
				model,
				Vector3.new(1.4, 3.6, 0.3),
				cframe * CFrame.new(x - 2.3, 6.5, -depth / 2 - 0.3),
				Palette.Ribbon,
				M.WoodPlanks
			)
			Build.part(
				model,
				Vector3.new(1.4, 3.6, 0.3),
				cframe * CFrame.new(x + 2.3, 6.5, -depth / 2 - 0.3),
				Palette.Ribbon,
				M.WoodPlanks
			)
		end
	end
	if opts.flatRoof then
		local top = cframe * CFrame.new(0, height + 0.5, 0)
		Build.part(model, Vector3.new(width + 1.6, 1, depth + 1.6), top, Palette.Soot, M.Slate)
		for _, sz in { -1, 1 } do
			Build.part(
				model,
				Vector3.new(width + 1.6, 2.5, 1),
				top * CFrame.new(0, 1.6, sz * (depth / 2 + 0.3)),
				Palette.WallStone,
				M.Cobblestone
			)
		end
		for _, sx in { -1, 1 } do
			Build.part(
				model,
				Vector3.new(1, 2.5, depth + 1.6),
				top * CFrame.new(sx * (width / 2 + 0.3), 1.6, 0),
				Palette.WallStone,
				M.Cobblestone
			)
		end
	else
		Props.gableRoof(
			model,
			cframe * CFrame.new(0, height, 0) * CFrame.Angles(0, math.pi / 2, 0),
			depth + 1.6,
			width + 1.6,
			opts.roof or Palette.RoofSlate
		)
	end
	if opts.chimney ~= false then
		local chimney = Build.part(
			model,
			Vector3.new(3, 10, 3),
			cframe * CFrame.new(width / 2 - 3, height + 5, depth / 4),
			Palette.Brick,
			M.Brick
		)
		local top = Instance.new("Attachment")
		top.Position = Vector3.new(0, 5, 0)
		top.Parent = chimney
		Build.smoke(top, Color3.fromRGB(90, 84, 84), 2, 5)
	end
	return model
end

-- A row of houses along the line from `a` to `b` (their front line), fronts facing `facing`
-- (a unit vector on the ground). Widths vary, with alleys between some of them. `stories` is
-- the range of timber stories. Returns the houses.
function Props.row(
	parent: Instance,
	rng: Random,
	a: Vector3,
	b: Vector3,
	facing: Vector3,
	depth: number,
	stories: NumberRange?,
	alley: number?
): { Model }
	local along = b - a
	local length = along.Magnitude
	local unit = along.Unit
	local yaw = math.atan2(-facing.X, -facing.Z) -- front (-Z) toward `facing`
	local houses = {}
	local at = 0
	local roofs = { Palette.RoofSlate, Palette.RoofTile, Palette.RoofSlate, Color3.fromRGB(96, 74, 70) }
	local plasters = {
		Palette.Plaster,
		Color3.fromRGB(214, 196, 170),
		Color3.fromRGB(232, 222, 204),
		Color3.fromRGB(206, 186, 160),
	}
	while length - at >= 14 do
		local width = math.min(rng:NextNumber(16, 26), length - at)
		local center = a + unit * (at + width / 2) - facing * (depth / 2)
		local range = stories or NumberRange.new(1, 2)
		local house = Props.house(parent, CFrame.new(center) * CFrame.Angles(0, yaw, 0), width, depth, {
			stories = rng:NextInteger(math.floor(range.Min), math.floor(range.Max)),
			roof = roofs[rng:NextInteger(1, #roofs)],
			plaster = plasters[rng:NextInteger(1, #plasters)],
			chimney = rng:NextNumber() < 0.6,
			flatRoof = rng:NextNumber() < 0.15,
		})
		table.insert(houses, house)
		at += width + (if rng:NextNumber() < 0.45 then (alley or 7) else 1.2)
	end
	return houses
end

-- A square stone tower with a pyramid roof built from stepped blocks, a lit belfry and a
-- weathervane. `position` is on the ground at its center.
function Props.tower(parent: Instance, position: Vector3, size: number, height: number, roof: Color3?): Model
	local model = Build.model("Tower", parent)
	Build.part(
		model,
		Vector3.new(size, height, size),
		CFrame.new(position + Vector3.new(0, height / 2, 0)),
		Palette.WallStone,
		M.Cobblestone
	)
	-- Corner quoins and string courses.
	for y = 12, height - 6, 16 do
		Build.part(
			model,
			Vector3.new(size + 1.2, 1.2, size + 1.2),
			CFrame.new(position + Vector3.new(0, y, 0)),
			Palette.Stone,
			M.Slate
		)
	end
	-- Belfry: open arches shown as dark recesses with a warm lamp.
	local belfry = position + Vector3.new(0, height - 8, 0)
	for i = 0, 3 do
		local yaw = i * math.pi / 2
		Build.part(
			model,
			Vector3.new(size * 0.45, 8, 0.6),
			CFrame.new(belfry) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -size / 2 - 0.1),
			Palette.Soot,
			M.Slate
		)
	end
	local lamp = Build.part(
		model,
		Vector3.new(2, 2, 2),
		CFrame.new(belfry + Vector3.new(0, 0, 0)),
		Palette.Lamp,
		M.Neon,
		{ CanCollide = false }
	)
	Build.light(lamp, Palette.Lamp, 26, 1.2)
	-- Roof: shrinking slabs.
	local steps = 6
	for i = 0, steps - 1 do
		local f = 1 - i / steps
		Build.part(
			model,
			Vector3.new(size * 1.15 * f + 1, 3, size * 1.15 * f + 1),
			CFrame.new(position + Vector3.new(0, height + 1.5 + i * 3, 0)),
			roof or Palette.RoofSlate,
			M.Slate
		)
	end
	local tip = position + Vector3.new(0, height + steps * 3 + 4, 0)
	Build.column(model, 8, 0.4, tip, Palette.Brass, M.Metal)
	Build.part(
		model,
		Vector3.new(0.2, 1.4, 3),
		CFrame.new(tip + Vector3.new(0, 2.5, 0.8)),
		Palette.Brass,
		M.Metal
	)
	return model
end

-- A curtain wall from `a` to `b` (on the ground): solid stone, a walkway on top with
-- crenellations on the `outward` side (a unit vector), and buttresses. Returns the model and
-- the top height.
function Props.curtainWall(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	height: number,
	thickness: number,
	outward: Vector3?
): Model
	local model = Build.model("CurtainWall", parent)
	local along = b - a
	local length = along.Magnitude
	local mid = (a + b) / 2
	local frame = CFrame.lookAt(mid, mid + along) -- local Z runs along the wall
	Build.part(
		model,
		Vector3.new(thickness, height, length),
		frame * CFrame.new(0, height / 2, 0),
		Palette.WallStone,
		M.Cobblestone
	)
	-- Darker courses every 10 studs.
	for y = 8, height - 4, 10 do
		Build.part(
			model,
			Vector3.new(thickness + 0.6, 0.8, length),
			frame * CFrame.new(0, y, 0),
			Palette.Stone,
			M.Slate
		)
	end
	local outSign = 1
	if outward then
		outSign = if frame.RightVector:Dot(outward) >= 0 then 1 else -1
	end
	-- Crenellations (merlons) along the outer edge, a low parapet on the inner edge.
	local merlons = math.floor(length / 6)
	for i = 0, merlons - 1 do
		local z = -length / 2 + 3 + i * 6
		Build.part(
			model,
			Vector3.new(1.6, 4, 3.2),
			frame * CFrame.new(outSign * (thickness / 2 - 0.8), height + 2, z),
			Palette.WallStone,
			M.Cobblestone
		)
	end
	Build.part(
		model,
		Vector3.new(1, 2, length),
		frame * CFrame.new(-outSign * (thickness / 2 - 0.5), height + 1, 0),
		Palette.WallStone,
		M.Cobblestone
	)
	-- Buttresses on the inner face.
	for z = -length / 2 + 14, length / 2 - 14, 28 do
		Build.part(
			model,
			Vector3.new(4, height * 0.7, 5),
			frame * CFrame.new(-outSign * (thickness / 2 + 2), height * 0.35, z),
			Palette.Stone,
			M.Slate
		)
	end
	return model
end

-- A tree: a trunk and a few soft foliage clusters. `scale` 1 is about 30 studs tall.
function Props.tree(parent: Instance, position: Vector3, scale: number, autumn: boolean?): Model
	local model = Build.model("Tree", parent)
	local trunkHeight = 16 * scale
	Build.column(
		model,
		trunkHeight,
		2.4 * scale,
		position + Vector3.new(0, trunkHeight / 2, 0),
		Palette.Bark,
		M.Wood
	)
	local leaf = if autumn then Color3.fromRGB(196, 116, 60) else Palette.Leaf
	local light = if autumn then Color3.fromRGB(226, 160, 80) else Palette.LeafLight
	local offsets =
		{ Vector3.new(0, 18, 0), Vector3.new(5, 15, 3), Vector3.new(-5, 15, -2), Vector3.new(1, 23, -1) }
	local sizes = { 14, 10, 10, 9 }
	for i, offset in offsets do
		Build.ball(
			model,
			sizes[i] * scale,
			CFrame.new(position + offset * scale),
			if i % 2 == 0 then light else leaf,
			M.Grass,
			{ CastShadow = true }
		)
	end
	return model
end

-- A street lamp. Tagged so Last Bastion can switch the town's lamps on with the Power.
function Props.lamp(parent: Instance, position: Vector3): Model
	local model = Build.model("Lamp", parent)
	Build.column(model, 12, 0.5, position + Vector3.new(0, 6, 0), Palette.Soot, M.Metal)
	Build.part(
		model,
		Vector3.new(2.6, 0.4, 0.4),
		CFrame.new(position + Vector3.new(0.9, 11.8, 0)),
		Palette.Soot,
		M.Metal
	)
	local glass = Build.part(
		model,
		Vector3.new(1.4, 1.8, 1.4),
		CFrame.new(position + Vector3.new(1.8, 10.8, 0)),
		Palette.Lamp,
		M.Neon,
		{ CanCollide = false }
	)
	glass.Name = "LampGlass"
	Build.light(glass, Palette.Lamp, 22, 1.1)
	CollectionService:AddTag(model, Props.LAMP_TAG)
	return model
end

-- Turns a lamp (or every tagged lamp inside `root`) on or off.
function Props.setLamps(root: Instance, on: boolean)
	for _, lamp in CollectionService:GetTagged(Props.LAMP_TAG) do
		if lamp:IsDescendantOf(root) then
			for _, child in lamp:GetDescendants() do
				if child:IsA("PointLight") then
					child.Enabled = on
				elseif child:IsA("BasePart") and child.Name == "LampGlass" then
					child.Material = if on then M.Neon else M.Glass
					child.Color = if on then Palette.Lamp else Palette.Soot
				end
			end
		end
	end
end

-- Crates and barrels in a little pile: cover, and something to mantle onto.
function Props.clutter(parent: Instance, cframe: CFrame, seed: number)
	local rng = Random.new(seed)
	local model = Build.model("Clutter", parent)
	for i = 1, rng:NextInteger(2, 4) do
		local offset = Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-3, 3))
		if rng:NextNumber() < 0.5 then
			local size = rng:NextNumber(3, 4.5)
			Build.part(
				model,
				Vector3.one * size,
				cframe
					* CFrame.new(offset + Vector3.new(0, size / 2, 0))
					* CFrame.Angles(0, rng:NextNumber(0, 1), 0),
				Palette.Wood,
				M.WoodPlanks
			)
		else
			local barrel = Build.column(
				model,
				4,
				3,
				(cframe * CFrame.new(offset + Vector3.new(0, 2, 0))).Position,
				Palette.Timber,
				M.Wood
			)
			barrel.Name = `Barrel{i}`
			Build.column(
				model,
				0.4,
				3.2,
				(cframe * CFrame.new(offset + Vector3.new(0, 3, 0))).Position,
				Palette.Iron,
				M.Metal
			)
		end
	end
	return model
end

-- A market stall with a striped canvas awning.
function Props.stall(parent: Instance, cframe: CFrame, color: Color3): Model
	local model = Build.model("Stall", parent)
	Build.part(model, Vector3.new(10, 3.5, 4), cframe * CFrame.new(0, 1.75, 0), Palette.Wood, M.WoodPlanks)
	for _, x in { -4.8, 4.8 } do
		for _, z in { -1.8, 1.8 } do
			Build.part(model, Vector3.new(0.5, 8, 0.5), cframe * CFrame.new(x, 4, z), Palette.Timber, M.Wood)
		end
	end
	for i = 0, 4 do
		Build.part(
			model,
			Vector3.new(2, 0.3, 6),
			cframe * CFrame.new(-4 + i * 2, 8.4, 0) * CFrame.Angles(math.rad(12), 0, 0),
			if i % 2 == 0 then color else Palette.Parchment,
			M.Fabric
		)
	end
	return model
end

-- A cloth banner hanging from a wall face (front faces -Z of `cframe`).
function Props.banner(parent: Instance, cframe: CFrame, color: Color3, length: number?)
	local h = length or 14
	Build.part(
		parent,
		Vector3.new(6, h, 0.3),
		cframe * CFrame.new(0, -h / 2, 0),
		color,
		M.Fabric,
		{ CanCollide = false }
	)
	Build.part(parent, Vector3.new(7, 0.6, 0.6), cframe, Palette.Brass, M.Metal, { CanCollide = false })
	Build.part(
		parent,
		Vector3.new(2.4, 2.4, 0.35),
		cframe * CFrame.new(0, -h * 0.4, -0.05) * CFrame.Angles(0, 0, math.rad(45)),
		Palette.Parchment,
		M.Fabric,
		{ CanCollide = false }
	)
end

-- A stone fountain with a basin of glowing Aether water: a landmark for town squares.
function Props.fountain(parent: Instance, position: Vector3): Model
	local model = Build.model("Fountain", parent)
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		Build.part(
			model,
			Vector3.new(3, 3, 5.4),
			CFrame.lookAt(
				position + Vector3.new(math.cos(angle) * 13, 1.5, math.sin(angle) * 13),
				position + Vector3.new(0, 1.5, 0)
			),
			Palette.WallStone,
			M.Cobblestone
		)
	end
	local water = Build.cylinder(
		model,
		0.4,
		24,
		CFrame.new(position + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Aether,
		M.Glass,
		{ Transparency = 0.3, CanCollide = false }
	)
	Build.light(water, Palette.Aether, 18, 0.8)
	Build.column(model, 10, 3, position + Vector3.new(0, 5, 0), Palette.Stone, M.Slate)
	Build.ball(model, 4, CFrame.new(position + Vector3.new(0, 11, 0)), Palette.Brass, M.Metal)
	return model
end

-- A field cannon on a wooden carriage, pointing along the -Z of `cframe`.
function Props.cannon(parent: Instance, cframe: CFrame): Model
	local model = Build.model("Cannon", parent)
	Build.part(model, Vector3.new(3, 1.4, 6), cframe * CFrame.new(0, 1.6, 0.5), Palette.Wood, M.WoodPlanks)
	for _, x in { -1.9, 1.9 } do
		Build.cylinder(model, 0.5, 3.2, cframe * CFrame.new(x, 1.6, 1.5), Palette.Timber, M.Wood)
	end
	Build.cylinder(
		model,
		7,
		1.4,
		cframe
			* CFrame.new(0, 2.8, -1.5)
			* CFrame.Angles(0, math.pi / 2, 0)
			* CFrame.Angles(0, 0, math.rad(8)),
		Palette.Gunmetal,
		M.Metal
	)
	return model
end

-- Flat ground: a big slab. Use the material that fits (Grass, Cobblestone, Sand).
function Props.ground(
	parent: Instance,
	center: Vector3,
	size: Vector2,
	color: Color3,
	material: Enum.Material,
	name: string?
): Part
	return Build.part(
		parent,
		Vector3.new(size.X, 4, size.Y),
		CFrame.new(center - Vector3.new(0, 2, 0)),
		color,
		material,
		{ Name = name or "Ground" }
	)
end

-- A cobbled street strip (slightly raised so it reads over the ground).
function Props.street(parent: Instance, a: Vector3, b: Vector3, width: number)
	local along = b - a
	local mid = (a + b) / 2
	Build.part(
		parent,
		Vector3.new(width, 0.3, along.Magnitude + width),
		CFrame.lookAt(mid, mid + along) * CFrame.new(0, 0.15, 0),
		Palette.Cobble,
		M.Cobblestone,
		{ Name = "Street" }
	)
end

return Props
