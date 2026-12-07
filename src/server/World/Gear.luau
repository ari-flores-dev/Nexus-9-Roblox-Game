--!strict
-- Puts the Lever Carbine and the Skyhook Rig (steam tank plus two hip hook launchers) on a
-- character, built from parts and welded on. Works for R15 and R6 avatars.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- The carbine points along the grip's -Z. All offsets are in the grip's space.
local function carbine(model: Model, hand: BasePart, grip: CFrame)
	local function piece(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local part = Build.part(nil, size, grip * offset, color, material)
		addPart(model, hand, part)
		return part
	end
	local receiver = piece(Vector3.new(0.34, 0.45, 1.3), CFrame.new(0, 0.15, -0.3), Palette.Gunmetal, M.Metal)
	receiver.Name = "Receiver"
	piece(Vector3.new(0.3, 0.26, 1.7), CFrame.new(0, 0.06, -1.6), Palette.Wood, M.Wood) -- handguard
	piece(
		Vector3.new(0.3, 0.5, 1.3),
		CFrame.new(0, -0.08, 0.9) * CFrame.Angles(-0.15, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(Vector3.new(0.08, 0.32, 0.55), CFrame.new(0, -0.24, -0.2), Palette.Brass, M.Metal) -- lever loop
	for _, z in { -1.1, -2.1 } do
		piece(Vector3.new(0.36, 0.32, 0.12), CFrame.new(0, 0.1, z), Palette.Brass, M.Metal)
	end
	local barrel = Build.cylinder(
		nil,
		2.8,
		0.18,
		grip * CFrame.new(0, 0.26, -2.2) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Gunmetal,
		M.Metal
	)
	addPart(model, hand, barrel)
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.26, -3.65)).Position)
end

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
	local model = Build.model("Loadout")
	local grip = hand.CFrame * (if isR15 then CFrame.new(0, -0.25, -0.2) else CFrame.new(0, -1, -0.2))
	carbine(model, hand, grip)
	rig(model, back, hip, isR15)
	model.Parent = character
	if not character:FindFirstChild("InkOutline") then
		Build.outline(character, 0.6)
	end
	return true
end

return Gear
