--!strict
-- Puts a class loadout (a primary, the Kestrel Pistol, Blast Pikes and Rig Sabres), a faction
-- uniform (cap or helmet and a tabard) and the Skyhook Rig (steam tanks, two hip hook launchers, sabre scabbards) on a character, built from parts and welded on. Works for R15 and R6 avatars.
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

-- Lever Carbine: short brass-framed lever action with a tube magazine under the barrel.
local function leverCarbine(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver = piece(Vector3.new(0.3, 0.45, 1.0), CFrame.new(0, 0.22, -0.3), Palette.Brass, M.Metal)
	piece(
		Vector3.new(0.28, 0.5, 1.2),
		CFrame.new(0, -0.05, 0.75) * CFrame.Angles(-0.15, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(Vector3.new(0.28, 0.28, 1.2), CFrame.new(0, 0.12, -1.4), Palette.Wood, M.Wood) -- forestock
	piece(Vector3.new(0.08, 0.1, 0.6), CFrame.new(0, -0.12, -0.1), Palette.Iron, M.Metal) -- lever loop
	tube(piece, 2.2, 0.16, Vector3.new(0, 0.36, -1.7), Palette.Gunmetal)
	tube(piece, 1.8, 0.12, Vector3.new(0, 0.18, -1.6), Palette.Iron) -- tube magazine
	piece(Vector3.new(0.3, 0.3, 0.1), CFrame.new(0, 0.26, -2.2), Palette.Brass, M.Metal) -- band
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.36, -2.85)).Position)
end

-- Drum Trench Gun: a stubby pump gun with a fat brass drum and a perforated heat shield.
local function drumTrenchGun(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver = piece(Vector3.new(0.36, 0.5, 1.1), CFrame.new(0, 0.22, -0.35), Palette.Gunmetal, M.Metal)
	piece(
		Vector3.new(0.3, 0.55, 1.1),
		CFrame.new(0, -0.05, 0.7) * CFrame.Angles(-0.18, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(
		Vector3.new(0.3, 0.9, 0.9),
		CFrame.new(0, -0.25, -0.45) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Brass,
		M.Metal,
		Enum.PartType.Cylinder
	) -- drum
	tube(piece, 1.9, 0.26, Vector3.new(0, 0.36, -1.75), Palette.Iron)
	tube(piece, 1.4, 0.36, Vector3.new(0, 0.36, -1.6), Palette.Soot) -- heat shield
	piece(Vector3.new(0.34, 0.3, 0.7), CFrame.new(0, 0.05, -1.3), Palette.Wood, M.Wood) -- pump
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.36, -2.75)).Position)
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

-- Bulldog Revolver: heavy top-break frame, fluted cylinder, bird's-head grip.
local function bulldogRevolver(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local frame = piece(Vector3.new(0.26, 0.4, 0.8), CFrame.new(0, 0.34, -0.3), Palette.Gunmetal, M.Metal)
	piece(
		Vector3.new(0.24, 0.62, 0.3),
		CFrame.new(0, 0.02, 0.1) * CFrame.Angles(-0.35, 0, 0),
		Palette.Wood,
		M.Wood
	)
	tube(piece, 0.42, 0.42, Vector3.new(0, 0.36, -0.32), Palette.Iron) -- cylinder
	tube(piece, 1.1, 0.16, Vector3.new(0, 0.44, -1.15), Palette.Gunmetal)
	piece(Vector3.new(0.06, 0.2, 0.22), CFrame.new(0, 0.1, -0.15), Palette.Brass, M.Metal)
	piece(Vector3.new(0.05, 0.1, 0.08), CFrame.new(0, 0.56, -1.6), Palette.Brass, M.Metal)
	attachmentAt(frame, "Muzzle", (grip * CFrame.new(0, 0.44, -1.75)).Position)
end

-- Trench Sweeper: slim submachine gun with a snail drum on the left and a perforated jacket.
local function trenchSweeper(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver = tube(piece, 1.6, 0.34, Vector3.new(0, 0.3, -0.6), Palette.Gunmetal)
	tube(piece, 1.2, 0.42, Vector3.new(0, 0.3, -1.5), Palette.Soot) -- jacket
	piece(
		Vector3.new(0.28, 0.5, 1.2),
		CFrame.new(0, -0.02, 0.75) * CFrame.Angles(-0.12, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(
		Vector3.new(0.55, 0.7, 0.7),
		CFrame.new(-0.4, 0.2, -0.35) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Brass,
		M.Metal,
		Enum.PartType.Cylinder
	) -- snail drum
	piece(Vector3.new(0.06, 0.2, 0.22), CFrame.new(0, 0.06, -0.15), Palette.Brass, M.Metal)
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.3, -2.15)).Position)
end

-- Ironside Rifle: long self-loader with a full walnut stock and a brass clip guide.
local function ironsideRifle(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver = piece(Vector3.new(0.3, 0.38, 1.2), CFrame.new(0, 0.22, -0.4), Palette.Gunmetal, M.Metal)
	piece(Vector3.new(0.3, 0.3, 2.4), CFrame.new(0, 0.1, -1.9), Palette.Wood, M.Wood)
	piece(
		Vector3.new(0.3, 0.55, 1.4),
		CFrame.new(0, -0.06, 0.9) * CFrame.Angles(-0.12, 0, 0),
		Palette.Wood,
		M.Wood
	)
	piece(Vector3.new(0.34, 0.12, 0.5), CFrame.new(0, 0.46, -0.4), Palette.Brass, M.Metal) -- clip guide
	tube(piece, 1.4, 0.15, Vector3.new(0, 0.3, -3.4), Palette.Gunmetal)
	piece(Vector3.new(0.36, 0.34, 0.12), CFrame.new(0, 0.12, -2.9), Palette.Brass, M.Metal)
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.3, -4.15)).Position)
end

-- Thresher Gun: pan magazine on top, fat finned cooling shroud, spade grip stock.
local function thresherGun(model: Model, hand: BasePart, grip: CFrame)
	local piece = maker(model, hand, grip)
	local receiver =
		piece(Vector3.new(0.36, 0.45, 1.3), CFrame.new(0, 0.22, -0.35), Palette.Gunmetal, M.Metal)
	tube(piece, 2, 0.6, Vector3.new(0, 0.28, -1.95), Palette.Iron) -- cooling shroud
	for z = -1.2, -2.8, -0.4 do
		tube(piece, 0.08, 0.68, Vector3.new(0, 0.28, z), Palette.Gunmetal) -- fins
	end
	piece(
		Vector3.new(0.18, 1.3, 1.3),
		CFrame.new(0, 0.62, -0.45) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Brass,
		M.Metal,
		Enum.PartType.Cylinder
	) -- pan magazine
	piece(
		Vector3.new(0.28, 0.5, 1.1),
		CFrame.new(0, 0, 0.75) * CFrame.Angles(-0.15, 0, 0),
		Palette.Wood,
		M.Wood
	)
	tube(piece, 0.5, 0.14, Vector3.new(0, 0.28, -3.2), Palette.Gunmetal)
	attachmentAt(receiver, "Muzzle", (grip * CFrame.new(0, 0.28, -3.5)).Position)
end

local HELD: { [string]: (Model, BasePart, CFrame) -> () } = {
	KestrelPistol = kestrelPistol,
	HarrierCarbine = harrierCarbine,
	LeverCarbine = leverCarbine,
	DrumTrenchGun = drumTrenchGun,
	BlastPikes = blastPikes,
	BulldogRevolver = bulldogRevolver,
	TrenchSweeper = trenchSweeper,
	IronsideRifle = ironsideRifle,
	ThresherGun = thresherGun,
}

local HELD_IDS: { [string]: boolean } = { RigSabres = true }
for id in HELD do
	HELD_IDS[id] = true
	HELD_IDS[id .. "Forged"] = true
end

-- Forged guns keep their shape but trade brass for glowing Aether, with a soft light.
local function forge(weapon: Model)
	local glow: BasePart? = nil
	for _, part in weapon:GetDescendants() do
		if part:IsA("BasePart") then
			if part.Color == Palette.Brass or part.Color == Palette.DarkBrass then
				part.Color = Palette.Aether
				part.Material = M.Neon
				glow = glow or part
			elseif part.Color == Palette.Gunmetal then
				part.Color = Color3.fromRGB(40, 52, 70)
			end
		end
	end
	if glow then
		Build.light(glow, Palette.Aether, 6, 0.6)
	end
end

-- Builds a held weapon model by id (a forged twin builds its base gun, then forges it).
local function buildWeapon(weaponId: string, parent: Model, hand: BasePart, grip: CFrame): Model?
	local config = (Combat.Weapons :: any)[weaponId]
	local baseId = if config and config.baseId then config.baseId else weaponId
	local build = HELD[baseId]
	if not build then
		return nil
	end
	local weapon = Build.model(weaponId, parent)
	build(weapon, hand, grip)
	if config and config.forged then
		forge(weapon)
	end
	return weapon
end

-- A weapon on display (wall buys, the Fortune Crate, the Aether Forge): built around
-- `cframe` (pointing along its -Z) and welded to `anchor`.
function Gear.display(weaponId: string, anchor: BasePart, cframe: CFrame, parent: Instance): Model?
	local holder = Build.model(`Display_{weaponId}`)
	local weapon: Model? = nil
	if weaponId == "RigSabres" then
		weapon = Build.model("RigSabres", holder)
		sabre(weapon :: Model, anchor, cframe)
	else
		weapon = buildWeapon(weaponId, holder, anchor, cframe)
	end
	if not weapon then
		holder:Destroy()
		return nil
	end
	holder.Parent = parent
	return holder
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

-- Adds the loadout (weapon ids, slot order) to `character`. Returns false if the body parts
-- are missing.
function Gear.equip(character: Model, loadout: { string }?): boolean
	local weapons = loadout or Combat.Loadout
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
	for _, weaponId in weapons do
		if buildWeapon(weaponId, model, hand, grip) then
			continue
		elseif weaponId == "RigSabres" then
			local sabres = Build.model("RigSabres", model)
			sabre(sabres, hand, grip)
			if leftHand and leftHand:IsA("BasePart") then
				sabre(sabres, leftHand, leftHand.CFrame * offset)
			end
		end
	end
	rig(model, back, hip, isR15)
	Gear.show(model, weapons[1])
	model.Parent = character
	if not character:FindFirstChild("InkOutline") then
		Build.outline(character, 0.6)
	end
	return true
end

-- Faction uniform over any avatar: Concord soldiers wear a leather aviator cap with round brass
-- goggles and an olive tabard with a gold cog; Dominion soldiers a charcoal helmet with a gas
-- mask and a crimson tabard with an iron gauntlet badge. Readable from across the map.
function Gear.uniform(character: Model, faction: string)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild(if isR15 then "UpperTorso" else "Torso")
	if not (head and head:IsA("BasePart") and torso and torso:IsA("BasePart")) then
		return
	end
	local old = character:FindFirstChild("Uniform")
	if old then
		old:Destroy()
	end
	-- Hide avatar hats and hair so the cap or helmet reads cleanly.
	for _, accessory in character:GetChildren() do
		if accessory:IsA("Accessory") then
			local accessoryType = accessory.AccessoryType
			if accessoryType == Enum.AccessoryType.Hat or accessoryType == Enum.AccessoryType.Hair then
				accessory:Destroy()
			end
		end
	end
	local model = Build.model("Uniform")
	local concord = faction == "BrassConcord"
	local function add(
		to: BasePart,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	)
		local part = Build.part(nil, size, to.CFrame * offset, color, material)
		if shape then
			part.Shape = shape
		end
		addPart(model, to, part)
		return part
	end
	local headSize = head.Size
	local top = headSize.Y / 2
	if concord then
		local leather = Color3.fromRGB(96, 66, 42)
		add(
			head,
			Vector3.new(headSize.X * 1.08, headSize.Y * 0.5, headSize.Z * 1.08),
			CFrame.new(0, top * 0.62, 0.02),
			leather,
			M.Leather
		)
		for _, x in { -1, 1 } do
			add(
				head,
				Vector3.new(0.2, headSize.Y * 0.5, headSize.Z * 0.5),
				CFrame.new(x * headSize.X * 0.53, 0, 0.05),
				leather,
				M.Leather
			)
		end
		add(
			head,
			Vector3.new(headSize.X * 0.98, 0.16, 0.12),
			CFrame.new(0, top * 0.38, -headSize.Z * 0.52),
			Palette.Soot,
			M.Leather
		)
		for _, x in { -0.22, 0.22 } do
			add(
				head,
				Vector3.new(0.14, 0.34, 0.34),
				CFrame.new(x * headSize.X * 1.6, top * 0.38, -headSize.Z * 0.56)
					* CFrame.Angles(0, math.pi / 2, 0),
				Palette.Brass,
				M.Metal,
				Enum.PartType.Cylinder
			)
		end
	else
		add(
			head,
			Vector3.new(headSize.X * 1.18, headSize.Y * 0.42, headSize.Z * 1.18),
			CFrame.new(0, top * 0.72, 0),
			Palette.Gunmetal,
			M.Metal
		)
		add(
			head,
			Vector3.new(headSize.X * 1.4, 0.12, headSize.Z * 1.4),
			CFrame.new(0, top * 0.48, 0.05),
			Palette.Gunmetal,
			M.Metal
		)
		-- Gas mask: a dark face plate, two glass eyes and a filter can.
		add(
			head,
			Vector3.new(headSize.X * 0.9, headSize.Y * 0.55, 0.2),
			CFrame.new(0, -top * 0.15, -headSize.Z * 0.5),
			Palette.Soot,
			M.Rubber
		)
		for _, x in { -0.2, 0.2 } do
			add(
				head,
				Vector3.new(0.1, 0.3, 0.3),
				CFrame.new(x * headSize.X * 1.4, top * 0.05, -headSize.Z * 0.6)
					* CFrame.Angles(0, math.pi / 2, 0),
				Palette.Dominion,
				M.Glass,
				Enum.PartType.Cylinder
			)
		end
		add(
			head,
			Vector3.new(0.5, 0.36, 0.36),
			CFrame.new(0, -top * 0.55, -headSize.Z * 0.66) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Iron,
			M.Metal,
			Enum.PartType.Cylinder
		)
	end
	-- Tabard over the chest in the faction color, with a badge.
	local torsoSize = torso.Size
	local cloth = if concord then Color3.fromRGB(92, 96, 58) else Color3.fromRGB(54, 50, 54)
	local accent = if concord then Palette.Concord else Palette.Dominion
	add(
		torso,
		Vector3.new(torsoSize.X * 0.72, torsoSize.Y * 0.95, 0.12),
		CFrame.new(0, -0.05, -torsoSize.Z / 2 - 0.04),
		cloth,
		M.Fabric
	)
	add(
		torso,
		Vector3.new(torsoSize.X * 0.74, 0.22, 0.14),
		CFrame.new(0, torsoSize.Y * 0.32, -torsoSize.Z / 2 - 0.06),
		accent,
		M.Fabric
	)
	add(
		torso,
		Vector3.new(0.5, 0.5, 0.1),
		CFrame.new(0, torsoSize.Y * 0.05, -torsoSize.Z / 2 - 0.11) * CFrame.Angles(0, 0, math.rad(45)),
		accent,
		M.Metal
	)
	-- Shoulder band on the left arm, the quickest tell at range.
	local arm = character:FindFirstChild(if isR15 then "LeftUpperArm" else "Left Arm")
	if arm and arm:IsA("BasePart") then
		add(
			arm,
			arm.Size * Vector3.new(1.12, 0.3, 1.12),
			CFrame.new(0, arm.Size.Y * 0.18, 0),
			accent,
			M.Fabric
		)
	end
	model.Parent = character
end

return Gear
