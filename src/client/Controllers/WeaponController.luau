--!strict
-- WeaponController: the Lever Carbine (fire, aim, spread, recoil, reload) and the Rivet Lance.
-- Shots are drawn right away on this client and sent to CombatService, which decides the hit.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Effects = require(script.Parent.Parent.Effects)

local Weapon = Combat.Weapons.LeverCarbine
local Lance = Combat.Lance
local player = Players.LocalPlayer
local rng = Random.new()

local WeaponController = {
	ammo = Weapon.magazine,
	reloading = false,
	triggerHeld = false,
	lastShot = 0,
	lastMelee = 0,
	reloadToken = 0,
}

type Self = typeof(WeaponController)

local controllers: { [string]: any }
local fireRemote: RemoteEvent
local reloadRemote: RemoteEvent
local meleeRemote: RemoteEvent

local function spread(direction: Vector3, degrees: number): Vector3
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber() * math.pi * 2
	local frame = CFrame.lookAt(Vector3.zero, direction)
	return (frame * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

function WeaponController.CurrentSpread(_self: Self): number
	local degrees = if controllers.CameraController:IsAiming()
		then Weapon.aimSpreadDegrees
		else Weapon.hipSpreadDegrees
	if controllers.RigController:IsFlying() then
		degrees *= Combat.Rig.airborneSpreadMultiplier
	end
	return degrees
end

local function character(): (Model?, BasePart?)
	local model = player.Character
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if model and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return model, root
	end
	return nil, nil
end

function WeaponController.Reload(self: Self)
	if self.reloading or self.ammo >= Weapon.magazine then
		return
	end
	self.reloading = true
	self.reloadToken += 1
	local token = self.reloadToken
	reloadRemote:FireServer()
	controllers.UIController:SetReloading(true)
	task.delay(Weapon.reloadSeconds, function()
		if self.reloadToken == token then
			self.ammo = Weapon.magazine
			self.reloading = false
			controllers.UIController:SetReloading(false)
			controllers.UIController:SetAmmo(self.ammo, Weapon.magazine)
		end
	end)
end

function WeaponController._fire(self: Self)
	local model, _ = character()
	if not model or self.reloading then
		return
	end
	local now = os.clock()
	if now - self.lastShot < Weapon.fireInterval then
		return
	end
	if self.ammo <= 0 then
		self:Reload()
		return
	end
	self.lastShot = now
	self.ammo -= 1

	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local direction = spread(camera.CFrame.LookVector, self:CurrentSpread())

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { model }
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(exclude, effects)
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(origin, direction * Weapon.range, params)
	local endPosition = if hit then hit.Position else origin + direction * Weapon.range

	local muzzle = model:FindFirstChild("Muzzle", true)
	local from = if muzzle and muzzle:IsA("Attachment") then muzzle.WorldPosition else origin
	Effects.tracer(from, endPosition)
	Effects.muzzleFlash(from)
	if hit then
		Effects.impact(hit.Position, Palette.Steam)
	end

	fireRemote:FireServer(origin, direction)
	controllers.CameraController:AddRecoil(Weapon.recoilDegrees)
	controllers.UIController:SetAmmo(self.ammo, Weapon.magazine)
	controllers.UIController:KickCrosshair()
	if self.ammo <= 0 then
		self:Reload()
	end
end

function WeaponController._melee(self: Self)
	local _, root = character()
	if not root then
		return
	end
	local now = os.clock()
	if now - self.lastMelee < Lance.cooldownSeconds then
		return
	end
	self.lastMelee = now
	local look = workspace.CurrentCamera.CFrame.LookVector
	Effects.lance(root, look)
	meleeRemote:FireServer(look)
end

function WeaponController.Init(_self: Self, all: { [string]: any })
	controllers = all
	fireRemote = Net.event("FireWeapon")
	reloadRemote = Net.event("Reload")
	meleeRemote = Net.event("Melee")
end

function WeaponController.Start(self: Self)
	ContextActionService:BindAction("Fire", function(_, state)
		self.triggerHeld = state == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)

	ContextActionService:BindAction("Aim", function(_, state)
		controllers.CameraController:SetAiming(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)

	ContextActionService:BindAction("Reload", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:Reload()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.R, Enum.KeyCode.ButtonX)

	ContextActionService:BindAction("RivetLance", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:_melee()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonR3)

	Net.event("HitConfirmed").OnClientEvent:Connect(function(kind: string, amount: number, position: Vector3)
		controllers.UIController:ShowHit(kind, amount)
		local color = if string.find(kind, "Core") then Palette.Glow else Palette.Parchment
		Effects.impact(position, color)
	end)

	Net.event("ShotFired").OnClientEvent:Connect(function(_shooter: Player, from: Vector3, to: Vector3)
		Effects.tracer(from, to)
		Effects.muzzleFlash(from)
	end)

	player.CharacterAdded:Connect(function()
		self.reloadToken += 1
		self.reloading = false
		self.ammo = Weapon.magazine
		self.triggerHeld = false
		controllers.UIController:SetReloading(false)
		controllers.UIController:SetAmmo(self.ammo, Weapon.magazine)
	end)

	RunService.Heartbeat:Connect(function()
		if self.triggerHeld then
			self:_fire()
		end
	end)
end

return WeaponController
