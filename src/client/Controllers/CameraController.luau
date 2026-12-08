--!strict
-- CameraController: over-the-shoulder camera with shoulder swap, aim zoom, recoil, speed FOV
-- and wall collision. The character turns with the camera while on foot; the Skyhook Rig
-- turns it while flying.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)

local Tuning = Combat.Camera
local player = Players.LocalPlayer

local CameraController = {
	yaw = 0,
	pitch = 0,
	side = 1, -- 1 = right shoulder, -1 = left
	aiming = false,
	cursorFree = false,
	flying = false, -- set by RigController; the camera stops turning the body while flying
	gamepadLook = Vector2.zero,
	currentSide = 1,
	currentDistance = Tuning.distance,
	-- Set by MovementController each frame.
	drop = 0, -- studs to lower the camera (crouch, slide, prone)
	roll = 0, -- radians of camera tilt (slides)
	fovBonus = 0, -- extra FOV (sprint)
	turnBody = true, -- false while sliding, diving or mantling, so the body keeps its heading
	currentDrop = 0,
	aimFov = Tuning.aimFov, -- set per weapon by WeaponController
	currentRoll = 0,
}

type Self = typeof(CameraController)

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function CameraController.SetAiming(self: Self, on: boolean)
	self.aiming = on
end

function CameraController.IsAiming(self: Self): boolean
	return self.aiming
end

function CameraController.AddRecoil(self: Self, degrees: number)
	self.pitch += math.rad(degrees)
	self.yaw += math.rad(degrees) * (math.random() - 0.5) * 0.6
end

-- The camera's flat facing, used to turn the character.
function CameraController.GetYawCFrame(self: Self): CFrame
	return CFrame.Angles(0, self.yaw, 0)
end

function CameraController.Init(_self: Self, _controllers: { [string]: any }) end

function CameraController._update(self: Self, dt: number)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	if self.cursorFree then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end

	local sensitivity = if self.aiming then Tuning.aimSensitivityMultiplier else 1
	if not self.cursorFree then
		local delta = UserInputService:GetMouseDelta()
		self.yaw -= delta.X * Tuning.mouseSensitivity * sensitivity
		self.pitch -= delta.Y * Tuning.mouseSensitivity * sensitivity
	end
	local stick = self.gamepadLook
	if stick.Magnitude > 0.15 then
		self.yaw -= stick.X * Tuning.gamepadSensitivity * sensitivity * dt
		self.pitch += stick.Y * Tuning.gamepadSensitivity * sensitivity * dt
	end
	self.pitch = math.clamp(self.pitch, -Tuning.pitchLimit, Tuning.pitchLimit)

	local smooth = math.min(1, dt * 12)
	self.currentSide = lerp(self.currentSide, self.side, smooth)
	local wantDistance = if self.aiming then Tuning.aimDistance else Tuning.distance
	self.currentDistance = lerp(self.currentDistance, wantDistance, smooth)

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") then
		return
	end

	-- Widen the view at high Rig speed so flying feels fast.
	local speed = root.AssemblyLinearVelocity.Magnitude
	local speedBonus = math.clamp((speed - 40) / 80, 0, 1) * Tuning.speedFovBonus
	local wantFov = if self.aiming then self.aimFov else Tuning.fov + math.max(speedBonus, self.fovBonus)
	camera.FieldOfView = lerp(camera.FieldOfView, wantFov, math.min(1, dt * 8))

	self.currentDrop = lerp(self.currentDrop, self.drop, math.min(1, dt * 10))
	self.currentRoll = lerp(self.currentRoll, self.roll, math.min(1, dt * 8))
	local rotation = CFrame.fromEulerAnglesYXZ(self.pitch, self.yaw, 0)
	local focus = root.Position + Vector3.new(0, Tuning.height - self.currentDrop, 0)
	local shoulder = focus + rotation.RightVector * (Tuning.shoulderOffset * self.currentSide)
	local desired = shoulder - rotation.LookVector * self.currentDistance

	-- Keep the camera out of walls: check focus -> shoulder, then shoulder -> desired spot.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(focus, shoulder - focus, params)
	if hit then
		shoulder = hit.Position + hit.Normal * 0.4
	end
	hit = workspace:Raycast(shoulder, desired - shoulder, params)
	local position = if hit then hit.Position + hit.Normal * 0.4 else desired

	camera.CFrame = CFrame.new(position) * rotation * CFrame.Angles(0, 0, self.currentRoll)
	camera.Focus = CFrame.new(focus)

	if humanoid and humanoid.Health > 0 and not self.flying and self.turnBody and not humanoid.Sit then
		humanoid.AutoRotate = false
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, self.yaw, 0)
	end
end

function CameraController.Start(self: Self)
	local camera = workspace.CurrentCamera
	local _, yaw, _ = camera.CFrame:ToEulerAnglesYXZ()
	self.yaw = yaw

	RunService:BindToRenderStep("Nexus9Camera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		self:_update(dt)
	end)

	ContextActionService:BindAction("SwapShoulder", function(_, state)
		if state == Enum.UserInputState.Begin then
			self.side = -self.side
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseButton3, Enum.KeyCode.DPadRight)

	-- Left Alt frees the mouse, for clicking outside the game window while testing.
	ContextActionService:BindAction("FreeCursor", function(_, state)
		if state == Enum.UserInputState.Begin then
			self.cursorFree = not self.cursorFree
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.LeftAlt)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			self.gamepadLook = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	player.CharacterAdded:Connect(function(character: Model)
		self.aiming = false
		self.flying = false
		-- Face the way the spawn point faces.
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if root and root:IsA("BasePart") then
			local _, rootYaw, _ = root.CFrame:ToEulerAnglesYXZ()
			self.yaw = rootYaw
			self.pitch = 0
		end
	end)
end

return CameraController
