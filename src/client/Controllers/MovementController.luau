--!strict
-- MovementController: on-foot omni-movement. Sprint in any direction (Shift), crouch (C or
-- Ctrl), slide (crouch while sprinting), dive (hold crouch while sprinting, or crouch in the
-- air during a sprint jump), and mantle (jump at a ledge). While the Skyhook Rig is flying,
-- the Rig owns movement and this controller stays out of the way. Downed in Last Bastion, you
-- crawl and can't jump; the Fleetfoot tonic speeds up sprints and slides.
--
-- Each state plays its animation through AnimationController. Until an animation is uploaded,
-- that state falls back to tilting and lowering the root joint (visible only to you).
local ContextActionService = game:GetService("ContextActionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)

local Tuning = Combat.Movement
local MANTLE_GROUP = "NexusMantle" -- registered by WorldService; passes through the world
local WALK_SPEED = Combat.Soldier.walkSpeed
local player = Players.LocalPlayer

type State = "Walk" | "Sprint" | "Crouch" | "Slide" | "Dive" | "Prone" | "Mantle"

type Body = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	rootJoint: Motor6D?,
	baseC0: CFrame,
	isR15: boolean,
}

type Mantle = {
	from: Vector3,
	top: Vector3, -- root position level with the ledge, still in front of it
	finish: Vector3, -- root position standing on the ledge
	yaw: CFrame,
	t: number,
	seconds: number,
}

local POSES: { [string]: CFrame } = {
	Walk = CFrame.identity,
	Sprint = CFrame.Angles(-0.12, 0, 0),
	Crouch = CFrame.new(0, -1.1, 0) * CFrame.Angles(-0.25, 0, 0),
	Slide = CFrame.new(0, -1.7, 0) * CFrame.Angles(0.85, 0, 0),
	Dive = CFrame.new(0, -0.6, 0) * CFrame.Angles(-1.2, 0, 0),
	Prone = CFrame.new(0, -2.2, 0) * CFrame.Angles(-1.45, 0, 0),
	Mantle = CFrame.Angles(-0.35, 0, 0),
}

-- The animation that replaces each state's fallback tilt.
local STATE_ANIMATION: { [string]: string } = {
	Sprint = "Sprint",
	Crouch = "CrouchIdle",
	Slide = "Slide",
	Dive = "Dive",
	Prone = "Prone",
	Mantle = "Mantle",
}

local MovementController = {
	state = "Walk" :: State,
	stateTime = 0,
	sprintHeld = false,
	sprintToggled = false, -- gamepad L3 toggles sprint
	crouchHeld = false, -- also read by RigController (crouch while flying pulls you down)
	jumpHeld = false,
	crouchToggled = false,
	lastSlideEnd = 0,
	slideDirection = Vector3.zero,
	carrySprint = false, -- the slide or dive started from a sprint
	diveDirection = Vector3.zero,
	mantle = nil :: Mantle?,
	ghosted = {} :: { [BasePart]: string }, -- collision groups to restore after a mantle
	body = nil :: Body?,
	pose = CFrame.identity,
	wasDowned = false,
}
type Self = typeof(MovementController)

local controllers: { [string]: any }
local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.zero
end

-- Fleetfoot (Last Bastion): sprint and slide speed multiplier.
local function sprintMult(): number
	local value = player:GetAttribute("SprintMult")
	return if typeof(value) == "number" then math.clamp(value, 1, 1.5) else 1
end

local function rigBusy(): boolean
	return controllers.RigController:IsBusy()
end

function MovementController._enter(self: Self, state: State)
	local previous = self.state
	self.state = state
	self.stateTime = 0
	local body = self.body
	if not body then
		return
	end
	if previous == "Slide" then
		self.lastSlideEnd = os.clock()
	end
	-- Coming out of a slide or dive with the move keys still held keeps you sprinting.
	if (state == "Walk" or state == "Sprint") and (previous == "Slide" or previous == "Prone") then
		if self.carrySprint and body.humanoid.MoveDirection.Magnitude > 0.1 then
			self.sprintToggled = true
		end
		self.carrySprint = false
	end
	controllers.CameraController.turnBody = state ~= "Mantle"
	if state == "Dive" or state == "Mantle" then
		controllers.AnimationController:Play(state, 0.05)
	end
end

-- Where the move keys point, flattened; falls back to the camera's facing.
function MovementController._moveOrFacing(self: Self): Vector3
	local body = self.body
	local move = if body then flat(body.humanoid.MoveDirection) else Vector3.zero
	if move.Magnitude > 0 then
		return move
	end
	return flat(workspace.CurrentCamera.CFrame.LookVector)
end

function MovementController._startSlide(self: Self)
	self.carrySprint = self.state == "Sprint"
	self.slideDirection = self:_moveOrFacing()
	self:_enter("Slide")
end

function MovementController._startDive(self: Self, direction: Vector3)
	local body = self.body
	if not body then
		return
	end
	self.carrySprint = self.carrySprint or self.state == "Sprint"
	self.diveDirection = direction
	self:_enter("Dive")
	body.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	body.root.AssemblyLinearVelocity = direction * Tuning.diveSpeed + Vector3.new(0, Tuning.diveUpSpeed, 0)
end

-- While mantling, the body passes through the ledge instead of grinding against its edge
-- (the grinding is what spun the character). Physics is off for the body until it stands.
function MovementController._setGhost(self: Self, on: boolean)
	local body = self.body
	for part, group in self.ghosted do
		if part.Parent then
			part.CollisionGroup = group
		end
	end
	table.clear(self.ghosted)
	if not body then
		return
	end
	if on then
		if PhysicsService:IsCollisionGroupRegistered(MANTLE_GROUP) then
			for _, part in body.character:GetDescendants() do
				if part:IsA("BasePart") then
					self.ghosted[part] = part.CollisionGroup
					part.CollisionGroup = MANTLE_GROUP
				end
			end
		end
		body.humanoid.PlatformStand = true
	else
		body.humanoid.PlatformStand = false
		if body.humanoid.Health > 0 then
			body.humanoid:ChangeState(Enum.HumanoidStateType.Running)
		end
	end
end

-- Looks for a ledge in front of the soldier and starts climbing it. Returns true if it did.
-- `direction` overrides where to look (the wall-climb passes the wall it is on).
function MovementController.TryMantle(self: Self, direction: Vector3?): boolean
	local body = self.body
	if not body or self.state == "Mantle" or self.state == "Dive" or body.humanoid.Health <= 0 then
		return false
	end
	if next(controllers.RigController.hooks) ~= nil then
		return false
	end
	local root = body.root
	local forward = if direction then flat(direction) else self:_moveOrFacing()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { body.character }
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(exclude, effects)
	end
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true

	local legs = if body.isR15 then body.humanoid.HipHeight else 2
	local rootAboveFeet = root.Size.Y / 2 + legs
	local feetY = root.Position.Y - rootAboveFeet

	-- 1. A wall within reach, checked from knee height up to the head.
	local wall: RaycastResult? = nil
	for _, height in { 1.2, 2.6, 4.2, 6 } do
		local origin = Vector3.new(root.Position.X, feetY + height, root.Position.Z)
		local hit = workspace:Raycast(origin, forward * Tuning.mantleReach, params)
		if hit and math.abs(hit.Normal.Y) < 0.5 then
			wall = hit
			break
		end
	end
	if not wall then
		return false
	end
	-- 2. The top of that wall, found by casting down just past its face.
	local inward = -flat(wall.Normal)
	local probeX = wall.Position + inward * 1.2
	local probeTop = Vector3.new(probeX.X, feetY + Tuning.mantleMaxHeight + 0.5, probeX.Z)
	local ledge = workspace:Raycast(probeTop, Vector3.new(0, -(Tuning.mantleMaxHeight + 0.5), 0), params)
	if not ledge or ledge.Normal.Y < 0.7 then
		return false
	end
	local height = ledge.Position.Y - feetY
	if height < Tuning.mantleMinHeight or height > Tuning.mantleMaxHeight then
		return false
	end
	-- 3. Room to stand up there.
	local standAt = ledge.Position + inward * 0.6
	if
		workspace:Raycast(standAt + Vector3.new(0, 0.2, 0), Vector3.new(0, rootAboveFeet + 2.5, 0), params)
	then
		return false
	end

	if controllers.RigController:IsFlying() then
		controllers.RigController:_setFlying(false)
	end
	local finish = standAt + Vector3.new(0, rootAboveFeet + 0.1, 0)
	self.mantle = {
		from = root.Position,
		top = Vector3.new(root.Position.X, finish.Y, root.Position.Z),
		finish = finish,
		yaw = CFrame.lookAt(Vector3.zero, inward).Rotation,
		t = 0,
		seconds = Tuning.mantleSeconds
			+ Tuning.mantleSecondsPerStud * math.max(0, height - Tuning.mantleMinHeight),
	}
	self:_setGhost(true)
	self:_enter("Mantle")
	return true
end

function MovementController._step(self: Self, dt: number)
	local body = self.body
	if not body or not body.root.Parent then
		return
	end
	local humanoid = body.humanoid
	local root = body.root
	if humanoid.Health <= 0 then
		return
	end
	self.stateTime += dt
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local state = self.state

	-- The Rig owns movement while it flies; drop back to walking.
	if rigBusy() and state ~= "Walk" and state ~= "Mantle" then
		self:_enter("Walk")
		state = "Walk"
	end

	local isDowned = player:GetAttribute("Downed") == true
	if isDowned ~= self.wasDowned then
		self.wasDowned = isDowned
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not isDowned)
		if not isDowned then
			self:_enter("Walk")
			state = "Walk"
		end
	end

	if isDowned then
		-- Last stand: crawl, pistol only.
		if state ~= "Prone" then
			self:_enter("Prone")
		end
		self.stateTime = 0
		humanoid.WalkSpeed = Bastion.downedCrawlSpeed
	elseif state == "Slide" then
		local t = math.clamp(self.stateTime / Tuning.slideSeconds, 0, 1)
		humanoid.WalkSpeed = (Tuning.slideSpeed + (Tuning.slideEndSpeed - Tuning.slideSpeed) * t)
			* sprintMult()
		if
			self.crouchHeld
			and self.stateTime >= Tuning.holdToDiveSeconds
			and self.stateTime < Tuning.holdToDiveSeconds + dt * 1.5
		then
			self:_startDive(self.slideDirection) -- held crouch: turn the slide into a dive
		elseif self.stateTime >= Tuning.slideSeconds or not grounded then
			self:_enter(if self.crouchHeld or self.crouchToggled then "Crouch" else "Walk")
		end
	elseif state == "Dive" then
		humanoid.WalkSpeed = Tuning.diveSpeed
		if grounded and self.stateTime > 0.15 then
			self:_enter("Prone")
		end
	elseif state == "Prone" then
		humanoid.WalkSpeed = Tuning.proneSpeed
		if self.stateTime >= Tuning.proneAfterDiveSeconds then
			self:_enter(if self.crouchHeld or self.crouchToggled then "Crouch" else "Walk")
		end
	elseif state == "Mantle" then
		local m = self.mantle
		if not m then
			self:_setGhost(false)
			self:_enter("Walk")
		else
			m.t += dt / m.seconds
			local t = math.clamp(m.t, 0, 1)
			local position
			if t < 0.6 then
				local a = t / 0.6
				position = m.from:Lerp(m.top, 1 - (1 - a) * (1 - a))
			else
				position = m.top:Lerp(m.finish, (t - 0.6) / 0.4)
			end
			root.CFrame = CFrame.new(position) * m.yaw
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if t >= 1 then
				self.mantle = nil
				self:_setGhost(false)
				self:_enter("Walk")
			end
		end
	else
		-- Walk, Sprint and Crouch.
		local sprinting = (self.sprintHeld or self.sprintToggled) and moving and not self.crouchToggled
		if controllers.CameraController:IsAiming() then
			sprinting = false
		end
		if not moving then
			self.sprintToggled = false
		end
		local want: State = if self.crouchToggled then "Crouch" elseif sprinting then "Sprint" else "Walk"
		if want ~= state then
			self:_enter(want)
		end
		humanoid.WalkSpeed = if want == "Crouch"
			then Tuning.crouchSpeed
			elseif want == "Sprint" then Tuning.sprintSpeed * sprintMult()
			else WALK_SPEED
		-- Holding jump in the air against a ledge climbs it.
		if not grounded and self.jumpHeld and moving and not rigBusy() then
			self:TryMantle()
		end
	end

	-- Camera and pose follow the state.
	local camera = controllers.CameraController
	local s = self.state
	camera.drop = (Tuning.cameraDrop :: any)[s] or 0
	camera.roll = if s == "Slide" then 0.07 else 0
	camera.fovBonus = if s == "Sprint"
		then Tuning.sprintFovBonus
		elseif s == "Slide" or s == "Dive" then Tuning.sprintFovBonus * 1.6
		else 0
	-- Looping animation for the current state; the body tilt is only a fallback for states
	-- whose animation is not uploaded yet.
	local anims = controllers.AnimationController
	local flying = controllers.RigController:IsFlying()
	local climbing = controllers.RigController.climbing
	local loop: string? = if climbing and anims:Has("WallClimb")
		then "WallClimb"
		elseif flying then "RigFly"
		elseif s == "Sprint" then "Sprint"
		elseif s == "Crouch" then (if humanoid.MoveDirection.Magnitude > 0.1
			then "CrouchWalk"
			else "CrouchIdle")
		elseif s == "Slide" then "Slide"
		elseif s == "Prone" then "Prone"
		else nil
	anims:SetGroup("move", loop)
	if loop == "WallClimb" then
		-- Climb at the speed you move; hold still and the pose holds too.
		anims:SetSpeed(
			"WallClimb",
			math.clamp(root.AssemblyLinearVelocity.Magnitude / Combat.Rig.climbSpeed, 0, 1.5)
		)
	end
	local animated = s == "Walk" or anims:Has(STATE_ANIMATION[s] or loop)
	local target = if animated then CFrame.identity else (POSES[s] or CFrame.identity)
	self.pose = self.pose:Lerp(target, math.min(1, dt * 14))
	if body.rootJoint and body.rootJoint.Parent then
		body.rootJoint.C0 = self.pose * body.baseC0
	end
end

function MovementController._onCrouch(self: Self, began: boolean)
	self.crouchHeld = began
	if not began then
		return
	end
	local body = self.body
	if not body or rigBusy() then
		return
	end
	local grounded = body.humanoid.FloorMaterial ~= Enum.Material.Air
	local state = self.state
	if state == "Sprint" and grounded and os.clock() - self.lastSlideEnd > Tuning.slideCooldown then
		self.crouchToggled = false
		self:_startSlide()
	elseif state == "Sprint" and not grounded then
		self:_startDive(self:_moveOrFacing())
	elseif state == "Walk" or state == "Crouch" or state == "Sprint" then
		self.crouchToggled = not self.crouchToggled
	elseif state == "Prone" then
		self.crouchToggled = true
	end
end

function MovementController._onCharacter(self: Self, character: Model)
	table.clear(self.ghosted)
	self.body = nil
	self.mantle = nil
	self.state = "Walk"
	self.crouchToggled = false
	self.sprintToggled = false
	self.pose = CFrame.identity
	self.wasDowned = false
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		return
	end
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local joint: Instance? = nil
	if isR15 then
		local lower = character:WaitForChild("LowerTorso", 5)
		joint = lower and lower:FindFirstChild("Root")
	else
		joint = root:FindFirstChild("RootJoint")
	end
	local rootJoint = if joint and joint:IsA("Motor6D") then joint else nil
	self.body = {
		character = character,
		humanoid = humanoid,
		root = root,
		rootJoint = rootJoint,
		baseC0 = if rootJoint then rootJoint.C0 else CFrame.identity,
		isR15 = isR15,
	}
end

function MovementController.Init(_self: Self, all: { [string]: any })
	controllers = all
end

function MovementController.Start(self: Self)
	ContextActionService:BindAction("Sprint", function(_, state, input: InputObject)
		local began = state == Enum.UserInputState.Begin
		if input.KeyCode == Enum.KeyCode.ButtonL3 then
			if began then
				self.sprintToggled = not self.sprintToggled
			end
		else
			self.sprintHeld = began
		end
		-- In the air, the same key fires a steam dash.
		if began and self.body and self.body.humanoid.FloorMaterial == Enum.Material.Air then
			controllers.RigController:AirDash()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

	ContextActionService:BindAction("Crouch", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:_onCrouch(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			self:_onCrouch(false)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB)

	-- Jump: climbs a ledge when there is one, cancels a slide, otherwise jumps as usual.
	ContextActionService:BindActionAtPriority("MantleOrJump", function(_, state)
		if state == Enum.UserInputState.Begin then
			self.jumpHeld = true
			if not rigBusy() and self:TryMantle() then
				return Enum.ContextActionResult.Sink
			end
			if self.state == "Slide" or self.state == "Prone" or self.state == "Crouch" then
				self.crouchToggled = false
				self:_enter("Walk")
			end
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			self.jumpHeld = false
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	player.CharacterAdded:Connect(function(character)
		self:_onCharacter(character)
	end)
	if player.Character then
		task.spawn(function()
			self:_onCharacter(player.Character :: Model)
		end)
	end
	RunService.Heartbeat:Connect(function(dt: number)
		self:_step(dt)
	end)
	-- Slides and dives steer the character themselves. This runs right after Roblox's control
	-- script each frame, so your keys stay held (no need to press W again afterwards).
	RunService:BindToRenderStep("NexusMovementOverride", Enum.RenderPriority.Input.Value + 1, function()
		local body = self.body
		if not body then
			return
		end
		if self.state == "Slide" then
			body.humanoid:Move(self.slideDirection, false)
		elseif self.state == "Dive" then
			body.humanoid:Move(self.diveDirection, false)
		end
	end)
end

return MovementController
