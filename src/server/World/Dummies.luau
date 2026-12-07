--!strict
-- Training dummies to practice aim on. They respawn a few seconds after going down.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Build)

local Dummies = {}

local RESPAWN_SECONDS = 4
local M = Enum.Material

local function build(parent: Instance, base: CFrame): Model
	local model = Build.model("Training Dummy")
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local root = Build.part(model, Vector3.new(2, 2, 1), at(0, 3.4, 0), Palette.Canvas, nil, {
		Name = "HumanoidRootPart",
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	Build.part(model, Vector3.new(2, 2.2, 1), at(0, 3.4, 0), Palette.Canvas, M.Fabric, { Name = "Torso" })
	Build.ball(model, 1.3, at(0, 5.15, 0), Palette.Canvas, M.Fabric, { Name = "Head" })
	Build.part(model, Vector3.new(1.7, 0.35, 1.7), at(0, 5.6, 0), Palette.Iron, M.Metal, { Name = "Helmet" })
		:SetAttribute("HitZone", "Head")
	for _, x in { -1.5, 1.5 } do
		Build.part(model, Vector3.new(1, 0.8, 0.8), at(x, 4, 0), Palette.Canvas, M.Fabric, { Name = "Arm" })
	end
	-- Target rings painted on the chest.
	Build.cylinder(
		model,
		0.1,
		1.4,
		at(0, 3.6, -0.52) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Health,
		M.SmoothPlastic
	)
	Build.cylinder(
		model,
		0.12,
		0.6,
		at(0, 3.6, -0.55) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Parchment,
		M.SmoothPlastic
	)
	Build.column(
		model,
		2.3,
		0.5,
		base.Position + base.UpVector * 1.15,
		Palette.Wood,
		M.Wood,
		{ Name = "Post" }
	)
	Build.part(model, Vector3.new(3, 0.4, 3), at(0, 0.2, 0), Palette.Wood, M.WoodPlanks, { Name = "Base" })

	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = Combat.Soldier.maxHealth
	humanoid.Health = Combat.Soldier.maxHealth
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model

	Build.outline(model, 0.5)
	model.PrimaryPart = root
	model.Parent = parent

	-- HealthChanged instead of Died: it fires reliably for anchored, joint-less models.
	local down = false
	humanoid.HealthChanged:Connect(function(health: number)
		if health > 0 or down then
			return
		end
		down = true
		model:PivotTo(model:GetPivot() * CFrame.new(0, -2, 0) * CFrame.Angles(math.rad(-80), 0, 0))
		task.delay(RESPAWN_SECONDS, function()
			model:Destroy()
			build(parent, base)
		end)
	end)
	return model
end

function Dummies.spawnAll(parent: Instance, spots: { CFrame })
	local folder = Instance.new("Folder")
	folder.Name = "TrainingDummies"
	folder.Parent = parent
	for _, spot in spots do
		build(folder, spot)
	end
end

return Dummies
