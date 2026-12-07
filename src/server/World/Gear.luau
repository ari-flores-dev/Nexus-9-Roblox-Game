--!strict
-- Puts the prototype loadout (Kestrel Pistol, Harrier Bolt Carbine, Blast Pikes, Rig Sabres) and
-- the Skyhook Rig (steam tanks, two hip hook launchers, sabre scabbards) on a character, built from parts and welded on. Works for R15 and R6 avatars.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Gear = {}

local M = Enum.Material

local function addPart(model: Model, to: BasePart, part: BasePart)
	Build.cosmetic(part)
	Build.weld(part, to)
	part.Parent = model
end

local function attachmentAt(part: BasePart, name: string, worldPosition: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = part
	attachment.WorldPosition = worldPosition
	return attachment
end

type Piece = (
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
) -> Part

-- Returns a helper that adds parts to `model`, placed in `grip` space and welded to `hand`.
-- Every held weapon points along its grip's -Z.
local function maker(model: Model, hand: BasePart, grip: CFrame): Piece
	return function(size, offset, color, material, shape)
		local part = Build.part(nil, size, grip * offset, color, material)
		if shape then
			part.Shape = shape
		end
		addPart(model, hand, part)
		return part
	end
end

-- A barrel or tube of `length` along -Z, centered at (x, y, z) in grip space.
local function tube(piece: Piece, length: number, diameter: number, at: Vector3, color: Color3): Part
	return piece(
		Vector3.new(length, diameter, diameter),
		CFrame.new(at) * CFrame.Angles(0, math.pi / 2, 0),
		color,
		M.Metal,
		Enum.PartType.Cylinder
	)
end

-- Kestrel Pistol: broom-handle grip, box magazine ahead of the trigger, long slim barrel.
local function kestrelPistol(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local frame = piece(Vector3.new(0.26, 0.42, 1.1), CFrame.new(0, 0.32, -0.35), Palette.Gunmetal, M.Metal)
	piece(Vector3.new(0.24, 0.24, 0.36), CFrame.new(0, 0.62, -0.05), Palette.Iron, M.Metal) -- bolt
	piece(
		Vector3.new(0.22, 0.6, 0.3),
		CFrame.new(0, 0.05, 0.12) * CFrame.Angles(-0.25, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(Vector3.new(0.18, 0.5, 0.34), CFrame.new(0, 0.0, -0.55), Palette.Iron, M.Metal) -- magazine
	piece(Vector3.new(0.06, 0.2, 0.22), CFrame.new(0, 0.06, -0.2), Palette.Brass, M.Metal) -- trigger guard
	tube(piece, 1.1, 0.12, Vector3.new(0, 0.4, -1.4), Palette.Gunmetal)
	piece(Vector3.new(0.04, 0.08, 0.08), CFrame.new(0, 0.5, -1.9), Palette.Brass, M.Metal) -- front sight
	attachmentAt(frame, "Muzzle", (grip * CFrame.new(0, 0.4, -2)).Position)
end

-- Harrier Bolt Carbine: walnut stock, brass bands, bolt handle and a short brass scope.
local function harrierCarbine(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver = piece(Vector3.new(0.32, 0.4, 1.2), CFrame.new(0, 0.2, -0.4), Palette.Gunmetal, M.Metal)
	piece(Vector3.new(0.32, 0.3, 2.2), CFrame.new(0, 0.08, -1.9), Palette.Wood, M.Wood) -- forestock
	piece(
		Vector3.new(0.3, 0.55, 1.4),
		CFrame.new(0, -0.08, 0.9) * CFrame.Angles(-0.12, 0, 0),
		Palette.Wood,
		M.Wood
	)
	for _, z in { -1.3, -2.6 } do
		piece(Vector3.new(0.36, 0.34, 0.12), CFrame.new(0, 0.1, z), Palette.Brass, M.Metal)
	end
	piece(Vector3.new(0.4, 0.08, 0.08), CFrame.new(0.25, 0.32, -0.1), Palette.Iron, M.Metal) -- bolt handle
	piece(
		Vector3.new(0.14, 0.14, 0.14),
		CFrame.new(0.45, 0.32, -0.1),
		Palette.Iron,
		M.Metal,
		Enum.PartType.Ball
	)
	tube(piece, 1.3, 0.22, Vector3.new(0, 0.58, -0.6), Palette.Brass) -- scope
	tube(piece, 0.2, 0.3, Vector3.new(0, 0.58, -1.25), Palette.Brass)
	tube(piece, 1.9, 0.16, Vector3.new(0, 0.26, -3.1), Palette.Gunmetal)
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.26, -4.1)).Position)
end

-- Blast Pikes: a brass launch tube with the pike's barbed, glowing-banded head showing.
local function blastPikes(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local body = tube(piece, 2.6, 0.55, Vector3.new(0, 0.35, -0.9), Palette.Brass)
	tube(piece, 0.2, 0.65, Vector3.new(0, 0.35, -2.2), Palette.DarkBrass)
	tube(piece, 0.2, 0.65, Vector3.new(0, 0.35, 0.35), Palette.DarkBrass)
	piece(Vector3.new(0.22, 0.5, 0.3), CFrame.new(0, 0, -0.2), Palette.Wood, M.Wood) -- grip
	tube(piece, 0.5, 0.36, Vector3.new(0, 0.35, -2.45), Palette.Dominion) -- charge band
	piece(
		Vector3.new(0.32, 0.32, 0.7),
		CFrame.new(0, 0.35, -2.95) * CFrame.Angles(0, 0, math.rad(45)),
		Palette.Iron,
		M.Metal
	)
	attachmentAt(body, "Muzzle", (grip * CFrame.new(0, 0.35, -3.3)).Position)
end

-- One sabre: brass basket hilt and a long, slightly swept steel blade.
local function sabre(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	piece(Vector3.new(0.2, 0.2, 0.55), CFrame.new(0, 0, 0.05), Palette.Wood, M.Wood) -- handle
	piece(Vector3.new(0.5, 0.5, 0.12), CFrame.new(0, 0.05, -0.28), Palette.Brass, M.Metal) -- basket
	piece(Vector3.new(0.12, 0.42, 0.42), CFrame.new(0.16, 0.05, -0.1), Palette.Brass, M.Metal)
	piece(Vector3.new(0.06, 0.26, 2.6), CFrame.new(0, 0.06, -1.62), Color3.fromRGB(205, 212, 222), M.Metal)
	piece(
		Vector3.new(0.07, 0.12, 0.9),
		CFrame.new(0, 0.2, -2.6) * CFrame.Angles(0.18, 0, 0),
		Color3.fromRGB(205, 212, 222),
		M.Metal
	)
end

local HELD_IDS = { KestrelPistol = true, HarrierCarbine = true, BlastPikes = true, RigSabres = true }

local HELD: { [string]: (Model, BasePart, CFrame) -> () } = {
	KestrelPistol = kestrelPistol,
	HarrierCarbine = harrierCarbine,
	BlastPikes = blastPikes,
}

local function rig(model: Model, back: BasePart, hip: BasePart, isR15: boolean)
	local backCF = back.CFrame * CFrame.new(0, if isR15 then 0.1 else 0.2, if isR15 then 0.8 else 0.85)
	for _, x in { -0.42, 0.42 } do
		local tank = Build.cylinder(
			nil,
			2,
			0.75,
			backCF * CFrame.new(x, 0, 0) * CFrame.Angles(0, 0, math.pi / 2),
			if x < 0 then Palette.Brass else Palette.Copper,
			M.Metal
		)
		addPart(model, back, tank)
	end
	local gauge = Build.cylinder(
		nil,
		0.2,
		0.5,
		backCF * CFrame.new(0, 0.55, 0.35) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Parchment,
		M.SmoothPlastic
	)
	addPart(model, back, gauge)
	local vent =
		Build.part(nil, Vector3.new(0.5, 0.3, 0.3), backCF * CFrame.new(0, -1.05, 0.1), Palette.Soot, M.Metal)
	addPart(model, back, vent)
	attachmentAt(vent, "SteamVent", vent.Position)

	local hipY = if isR15 then -0.1 else -0.8
	for _, side in { "Left", "Right" } do
		local sign = if side == "Left" then -1 else 1
		local launcherCF = hip.CFrame * CFrame.new(sign * (if isR15 then 1.15 else 1.25), hipY, 0)
		local launcher = Build.part(nil, Vector3.new(0.4, 0.5, 1), launcherCF, Palette.Gunmetal, M.Metal)
		addPart(model, hip, launcher)
		local cap = Build.cylinder(
			nil,
			0.25,
			0.42,
			launcherCF * CFrame.new(0, 0, -0.55) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Brass,
			M.Metal
		)
		addPart(model, hip, cap)
		attachmentAt(launcher, `Hook{side}`, (launcherCF * CFrame.new(0, 0, -0.7)).Position)
		-- Sabre scabbard hanging from the hip, angled back.
		local scabbard = Build.part(
			nil,
			Vector3.new(0.18, 0.34, 2.8),
			launcherCF * CFrame.new(sign * 0.25, -0.6, 1) * CFrame.Angles(math.rad(35), 0, 0),
			Palette.Iron,
			M.Leather
		)
		addPart(model, hip, scabbard)
	end
end

-- Shows the held weapon `weaponId` and hides the others.
function Gear.show(loadout: Instance, weaponId: string)
	for _, weapon in loadout:GetChildren() do
		if weapon:IsA("Model") and HELD_IDS[weapon.Name] then
			local visible = weapon.Name == weaponId
			for _, part in weapon:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = if visible then 0 else 1
				end
			end
		end
	end
end

-- Adds the loadout to `character`. Returns false if the body parts are missing.
function Gear.equip(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local hand = character:FindFirstChild(if isR15 then "RightHand" else "Right Arm")
	local back = character:FindFirstChild(if isR15 then "UpperTorso" else "Torso")
	local hip = character:FindFirstChild(if isR15 then "LowerTorso" else "Torso")
	if
		not (hand and hand:IsA("BasePart") and back and back:IsA("BasePart") and hip and hip:IsA("BasePart"))
	then
		return false
	end
	local old = character:FindFirstChild("Loadout")
	if old then
		old:Destroy()
	end
	local leftHand = character:FindFirstChild(if isR15 then "LeftHand" else "Left Arm")
	local model = Build.model("Loadout")
	local offset = if isR15 then CFrame.new(0, -0.25, -0.2) else CFrame.new(0, -1, -0.2)
	local grip = hand.CFrame * offset
	for weaponId, build in HELD do
		local weapon = Build.model(weaponId, model)
		build(weapon, hand, grip)
	end
	local sabres = Build.model("RigSabres", model)
	sabre(sabres, hand, grip)
	if leftHand and leftHand:IsA("BasePart") then
		sabre(sabres, leftHand, leftHand.CFrame * offset)
	end
	rig(model, back, hip, isR15)
	Gear.show(model, Combat.DefaultWeapon)
	model.Parent = character
	if not character:FindFirstChild("InkOutline") then
		Build.outline(character, 0.6)
	end
	return true
end

return Gear
