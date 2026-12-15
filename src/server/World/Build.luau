--!strict
-- Small helpers for building placeholder models out of parts.
local Build = {}

export type Props = { [string]: any }

local function apply(instance: Instance, props: Props?)
	if props then
		for key, value in props do
			(instance :: any)[key] = value
		end
	end
end

function Build.part(
	parent: Instance?,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	apply(part, props)
	part.Parent = parent
	return part
end

-- A cylinder whose axis runs along the X axis of `cframe`.
function Build.cylinder(
	parent: Instance?,
	length: number,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): Part
	local part = Build.part(parent, Vector3.new(length, diameter, diameter), cframe, color, material, props)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- An upright cylinder centered on `position`.
function Build.column(
	parent: Instance?,
	height: number,
	diameter: number,
	position: Vector3,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): Part
	local cframe = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	return Build.cylinder(parent, height, diameter, cframe, color, material, props)
end

function Build.ball(
	parent: Instance?,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	props: Props?
): Part
	local part = Build.part(parent, Vector3.one * diameter, cframe, color, material, props)
	part.Shape = Enum.PartType.Ball
	return part
end

-- Stretches a ball into an ellipsoid of `size`: a block (for collision) drawn as a sphere mesh.
-- Ball parts can only be round, so mounds, dunes, haystacks and canopies use this.
function Build.squash(part: Part, size: Vector3): Part
	part.Shape = Enum.PartType.Block
	part.Size = size
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

function Build.model(name: string, parent: Instance?): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- Welds `part` to `to` at its current offset, so it follows `to` around.
function Build.weld(part: BasePart, to: BasePart)
	part.Anchored = false
	part.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
end

-- Makes a part invisible to bullets, hooks and touch events (for cosmetic gear).
function Build.cosmetic(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- A dark ink outline around a whole model, for the anime-stylized look. Roblox draws at most
-- 31 Highlights at once, so use it on characters and giants, not on map pieces.
function Build.outline(model: Instance, thickness: number?): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "InkOutline"
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.fromRGB(26, 20, 30)
	highlight.OutlineTransparency = 1 - math.clamp(thickness or 0.7, 0, 1)
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	return highlight
end

function Build.light(parent: Instance, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = parent
	return light
end

function Build.smoke(parent: Instance, color: Color3, rate: number, size: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(3, 5)
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.4),
		NumberSequenceKeypoint.new(1, size),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.RotSpeed = NumberRange.new(-20, 20)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Parent = parent
	return emitter
end

return Build
