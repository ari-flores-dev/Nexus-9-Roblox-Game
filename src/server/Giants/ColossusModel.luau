--!strict
-- Builds a Colossus from parts: a hunched, 31-stud giant of grey hide and riveted iron plates,
-- with furnace eyes, back chimneys and a glowing Boiler Core.
--
-- The Hips part is anchored and moved by the AI. Every other segment hangs off it through a
-- Motor6D, so the AI animates the giant by changing each joint's C0.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)

local ColossusModel = {}

export type Rig = {
	model: Model,
	root: Part,
	segments: { [string]: BasePart },
	joints: { [string]: Motor6D },
	baseC0: { [string]: CFrame },
	limbParts: { [string]: { BasePart } }, -- region name -> parts, for crippling visuals
	core: Part,
	coreWeld: Weld,
	eyes: { Part },
	vents: { ParticleEmitter },
}

-- Distance from the ground to the center of the Hips part, at scale 1.
ColossusModel.HIP_HEIGHT = 15.7
-- Standing height of the model at scale 1, in studs. Every Colossus kind is this model scaled.
ColossusModel.HEIGHT = 31

export type Look = {
	scale: number, -- 1 = the 31-stud base model
	hide: Color3?, -- skin color
	outline: boolean?, -- dark ink outline (Roblox draws at most 31 at once)
}

-- Where the Boiler Core can sit, in Torso space (the Torso is 10 x 10 x 6; +Z is its back).
ColossusModel.CORE_SPOTS = table.freeze({
	Neck = CFrame.new(0, 4.4, 3),
	Chest = CFrame.new(0, 1.5, -3.1),
	LeftShoulder = CFrame.new(-4.2, 4.3, 2.6),
	RightShoulder = CFrame.new(4.2, 4.3, 2.6),
	LowerBack = CFrame.new(0, -3.2, 3),
} :: { [string]: CFrame })

local M = Enum.Material
local LIMBS = { "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

function ColossusModel.build(cframe: CFrame, parent: Instance, coreSpot: string, look: Look?): Rig
	local model = Build.model("Colossus")
	local root = Build.part(model, Vector3.new(8, 3, 5), cframe, Palette.Hide, M.Slate, { Name = "Hips" })
	root:SetAttribute("Region", "Body")

	local segments: { [string]: BasePart } = { Hips = root }
	local joints: { [string]: Motor6D } = {}
	local baseC0: { [string]: CFrame } = {}
	local limbParts: { [string]: { BasePart } } = {}
	for _, limb in LIMBS do
		limbParts[limb] = {}
	end

	local function tag(part: BasePart, region: string)
		part:SetAttribute("Region", region)
		local list = limbParts[region]
		if list then
			table.insert(list, part)
		end
	end

	-- A body segment hanging off `parentName` at joint `c0`; `c1` is the joint in the segment's space.
	local function segment(
		name: string,
		region: string,
		parentName: string,
		size: Vector3,
		c0: CFrame,
		c1: CFrame,
		color: Color3?
	): BasePart
		local part0 = segments[parentName]
		local part =
			Build.part(model, size, part0.CFrame * c0 * c1:Inverse(), color or Palette.Hide, M.Slate, {
				Name = name,
				Anchored = false,
			})
		tag(part, region)
		local motor = Instance.new("Motor6D")
		motor.Name = `{name}Joint`
		motor.Part0 = part0
		motor.Part1 = part
		motor.C0 = c0
		motor.C1 = c1
		motor.Parent = part0
		segments[name] = part
		joints[name] = motor
		baseC0[name] = c0
		return part
	end

	-- Armor and trim welded to a segment. Decor shares its segment's hit region.
	local function decor(
		segmentName: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local seg = segments[segmentName]
		local part = Build.part(model, size, seg.CFrame * offset, color, material)
		if shape then
			part.Shape = shape
		end
		tag(part, seg:GetAttribute("Region") :: string)
		Build.weld(part, seg)
		return part
	end

	segment("Torso", "Body", "Hips", Vector3.new(10, 10, 6), CFrame.new(0, 1.5, 0), CFrame.new(0, -5, 0))
	segment(
		"Head",
		"Body",
		"Torso",
		Vector3.new(5, 5.2, 5),
		CFrame.new(0, 4.6, -1.6),
		CFrame.new(0, -2.6, 0.4)
	)
	for _, side in { "Left", "Right" } do
		local s = if side == "Left" then -1 else 1
		segment(
			`{side}UpperArm`,
			`{side}Arm`,
			"Torso",
			Vector3.new(3.2, 8, 3.2),
			CFrame.new(s * 6.6, 3.6, 0),
			CFrame.new(0, 4, 0)
		)
		segment(
			`{side}Forearm`,
			`{side}Arm`,
			`{side}UpperArm`,
			Vector3.new(2.9, 8, 2.9),
			CFrame.new(0, -4, 0),
			CFrame.new(0, 4, 0)
		)
		segment(
			`{side}Thigh`,
			`{side}Leg`,
			"Hips",
			Vector3.new(3.8, 7.2, 3.8),
			CFrame.new(s * 2.8, -0.5, 0),
			CFrame.new(0, 3.6, 0)
		)
		segment(
			`{side}Shin`,
			`{side}Leg`,
			`{side}Thigh`,
			Vector3.new(3.2, 7.2, 3.2),
			CFrame.new(0, -3.6, 0),
			CFrame.new(0, 3.6, 0)
		)

		-- Armor: pauldrons, fists, knee caps, greaves and boots.
		decor(
			`{side}UpperArm`,
			Vector3.new(4.6, 1.6, 4.6),
			CFrame.new(0, 3.4, 0),
			Palette.Iron,
			M.CorrodedMetal
		)
		decor(`{side}UpperArm`, Vector3.new(3.5, 0.7, 3.5), CFrame.new(0, -1, 0), Palette.Brass, M.Metal)
		decor(`{side}Forearm`, Vector3.new(3.8, 3.6, 3.6), CFrame.new(0, -5, 0), Palette.Hide, M.Slate)
		decor(`{side}Forearm`, Vector3.new(4, 0.8, 3.8), CFrame.new(0, -3.6, 0), Palette.Brass, M.Metal)
		decor(
			`{side}Forearm`,
			Vector3.new(3.2, 3.6, 3.2),
			CFrame.new(0, 0.5, 0),
			Palette.Iron,
			M.CorrodedMetal
		)
		decor(
			`{side}Thigh`,
			Vector3.new(3.6, 3.6, 3.6),
			CFrame.new(0, -3.6, -0.6),
			Palette.Brass,
			M.Metal,
			Enum.PartType.Ball
		)
		decor(`{side}Shin`, Vector3.new(3.5, 5, 1), CFrame.new(0, -0.4, -1.6), Palette.Iron, M.CorrodedMetal)
		decor(`{side}Shin`, Vector3.new(4.2, 1.6, 6), CFrame.new(0, -3.8, -0.8), Palette.Soot, M.Metal)
	end

	-- Torso: brass belly band, furnace grille, side pipes and two back chimneys.
	decor("Torso", Vector3.new(10.4, 1.2, 6.4), CFrame.new(0, -3, 0), Palette.Brass, M.Metal)
	decor("Torso", Vector3.new(7, 4.5, 0.6), CFrame.new(0, 0.6, -3.1), Palette.Iron, M.CorrodedMetal)
	for i = -1, 1 do
		decor("Torso", Vector3.new(5.5, 0.4, 0.3), CFrame.new(0, 0.6 + i * 1.2, -3.45), Palette.Glow, M.Neon)
	end
	for _, s in { -1, 1 } do
		decor(
			"Torso",
			Vector3.new(8, 0.8, 0.8),
			CFrame.new(s * 5.1, 0, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Palette.Copper,
			M.Metal,
			Enum.PartType.Cylinder
		)
	end
	local vents: { ParticleEmitter } = {}
	for _, s in { -1, 1 } do
		local chimney = decor(
			"Torso",
			Vector3.new(6, 1.8, 1.8),
			CFrame.new(s * 2.8, 5.2, 2.2) * CFrame.Angles(0, 0, math.pi / 2),
			Palette.Soot,
			M.Metal,
			Enum.PartType.Cylinder
		)
		local top = Instance.new("Attachment")
		top.CFrame = CFrame.new(3, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
		top.Parent = chimney
		local smoke = Build.smoke(top, Color3.fromRGB(80, 76, 72), 4, 6)
		smoke.Speed = NumberRange.new(6, 10)
		table.insert(vents, smoke)
	end
	decor("Torso", Vector3.new(9, 6, 0.8), CFrame.new(0, 0.5, 3.1), Palette.Iron, M.CorrodedMetal) -- back plate
	decor("Hips", Vector3.new(8.6, 3.6, 5.6), CFrame.new(0, -0.6, 0), Palette.Iron, M.CorrodedMetal)

	-- Head: iron helm, brass crest, grille jaw and two furnace eyes.
	decor("Head", Vector3.new(5.4, 2.4, 5.4), CFrame.new(0, 1.6, 0), Palette.Iron, M.CorrodedMetal)
	decor("Head", Vector3.new(0.9, 1.2, 5.6), CFrame.new(0, 3.2, 0), Palette.Brass, M.Metal)
	decor("Head", Vector3.new(3.6, 1.6, 0.5), CFrame.new(0, -1.6, -2.6), Palette.Soot, M.Metal)
	local eyes: { Part } = {}
	for _, s in { -1, 1 } do
		local eye = decor(
			"Head",
			Vector3.one * 1,
			CFrame.new(s * 1.2, 0.2, -2.55),
			Palette.Glow,
			M.Neon,
			Enum.PartType.Ball
		)
		table.insert(eyes, eye)
	end
	Build.light(eyes[1], Palette.Glow, 12, 1.5)

	-- The Boiler Core. It never collides, so hooks pass by it, but bullets, pikes and sabres hit it.
	local torso = segments.Torso
	local core = Build.ball(model, 3.4, torso.CFrame, Palette.Glow, M.Neon, {
		Name = "BoilerCore",
		Anchored = false,
		Massless = true,
		CanCollide = false,
	})
	core:SetAttribute("Region", "Core")
	local coreWeld = Instance.new("Weld")
	coreWeld.Part0 = torso
	coreWeld.Part1 = core
	coreWeld.C0 = ColossusModel.CORE_SPOTS[coreSpot] or ColossusModel.CORE_SPOTS.Neck
	coreWeld.Parent = core
	Build.light(core, Palette.Glow, 18, 3)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Palette.Glow)
	sparks.LightEmission = 1
	sparks.Rate = 12
	sparks.Lifetime = NumberRange.new(0.4, 0.8)
	sparks.Speed = NumberRange.new(4, 8)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Size = NumberSequence.new(0.5, 0)
	sparks.Parent = core

	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.TopSurface = Enum.SurfaceType.Smooth
			descendant.BottomSurface = Enum.SurfaceType.Smooth
		end
	end

	model.PrimaryPart = root
	if look and look.hide then
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Color == Palette.Hide then
				part.Color = look.hide
			end
		end
	end
	if not look or look.outline ~= false then
		Build.outline(model, 0.85)
	end
	model.Parent = parent
	-- Scale the whole rig around the hips: parts, joints, the core weld, lights and effects.
	-- Done in the same server frame as parenting, so nobody sees the base size.
	local scale = if look then look.scale else 1
	if math.abs(scale - 1) > 1e-3 then
		model:ScaleTo(scale)
		for name, motor in joints do
			baseC0[name] = motor.C0
		end
	end

	return {
		model = model,
		root = root,
		segments = segments,
		joints = joints,
		baseC0 = baseC0,
		limbParts = limbParts,
		core = core,
		coreWeld = coreWeld,
		eyes = eyes,
		vents = vents,
	}
end

return ColossusModel
