--!strict
-- RigController: the Skyhook Rig. Q / E fire a cable at the surface under the crosshair
-- (offset to that side); you swing on it like a pendulum. Hold Space to reel in and thrust,
-- spending Steam. Let go to keep your momentum and chain hooks.
--
-- While hooked or flying, the Humanoid is platform-standing so it stops braking your momentum;
-- a RopeConstraint gives the swing and a VectorForce gives boost and steering.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)

local Rig = Combat.Rig
local player = Players.LocalPlayer

type Side = "Left" | "Right"

type Hook = {
	anchor: Attachment,
	rope: RopeConstraint,
	beam: Beam,
}

type Body = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	attachment: Attachment,
	force: VectorForce,
	align: AlignOrientation,
	steam: ParticleEmitter?,
}

-- Steam tank size and hook range come from your class (set when you deploy).
local STEAM_CAPACITY: number = (Classes.ById :: any)[Classes.Default].steamCapacity

-- Last Bastion: the Rig is unpowered until the Boiler is lit (and while you're downed).
local function rigLocked(): boolean
	return player:GetAttribute("RigLocked") == true
end

-- Bellows tonic: a bigger tank that refills faster.
local function steamMult(): number
	local value = player:GetAttribute("SteamMult")
	return if typeof(value) == "number" then math.clamp(value, 1, 2) else 1
end

local RigController = {
	capacity = STEAM_CAPACITY,
	classCapacity = STEAM_CAPACITY,
	hookRange = Rig.hookRange,
	steam = STEAM_CAPACITY,
	hooks = {} :: { [string]: Hook },
	flying = false,
	boostHeld = false,
	airBoost = false, -- boost pressed while airborne and unhooked
	inRange = { Left = false, Right = false } :: { [string]: boolean },
	body = nil :: Body?,
	others = {} :: { [string]: Beam }, -- other players' cables
	nearCrate = false,
	lastDash = 0,
	climbing = false,
	climbNormal = nil :: Vector3?, -- the wall you are on, kept steady while you climb
	climbLost = 0, -- seconds the wall has been out of reach (short gaps are forgiven)
}

type Self = typeof(RigController)

local controllers: { [string]: any }
local hookRequest: RemoteEvent

local function makeBeam(from: Attachment, to: Attachment, parent: Instance): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.Width0 = 0.12
	beam.Width1 = 0.12
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Color = ColorSequence.new(Color3.fromRGB(200, 200, 205))
	beam.LightInfluence = 1
	beam.Parent = parent
	return beam
end

local function hookAttachment(character: Model, side: string, fallback: Attachment): Attachment
	local found = character:FindFirstChild(`Hook{side}`, true)
	if found and found:IsA("Attachment") then
		return found
	end
	return fallback
end

function RigController.GetSteam(self: Self): (number, number)
	return self.steam, self.capacity
end

function RigController.IsFlying(self: Self): boolean
	return self.flying
end

function RigController.IsHooked(self: Self, side: string): boolean
	return self.hooks[side] ~= nil
end

function RigController._setFlying(self: Self, on: boolean)
	local body = self.body
	if not body or self.flying == on then
		return
	end
	self.flying = on
	controllers.CameraController.flying = on
	body.humanoid.PlatformStand = on
	body.align.Enabled = on
	if not on then
		body.force.Force = Vector3.zero
		body.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

-- Raycasts for a hookable surface for `side`. Tries the side-offset aim first, then the crosshair.
function RigController._findTarget(self: Self, side: string): RaycastResult?
	local body = self.body
	if not body then
		return nil
	end
	local camera = workspace.CurrentCamera
	local cf = camera.CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(exclude, other.Character)
		end
	end
	for _, name in { "Effects", "Bots" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(exclude, folder)
		end
	end
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true

	local reach = self.hookRange + (cf.Position - body.root.Position).Magnitude
	local angle = math.rad(Rig.hookSideAngleDegrees) * (if side == "Left" then 1 else -1)
	local directions = {
		CFrame.fromAxisAngle(cf.UpVector, angle):VectorToWorldSpace(cf.LookVector),
		cf.LookVector,
	}
	for _, direction in directions do
		local hit = workspace:Raycast(cf.Position, direction * reach, params)
		if hit and (hit.Position - body.root.Position).Magnitude <= self.hookRange then
			return hit
		end
	end
	return nil
end

function RigController.Detach(self: Self, side: string, notifyServer: boolean)
	local hook = self.hooks[side]
	if not hook then
		return
	end
	self.hooks[side] = nil
	hook.rope:Destroy()
	hook.beam:Destroy()
	hook.anchor:Destroy()
	if notifyServer then
		hookRequest:FireServer(side, nil)
	end
end

function RigController.DetachAll(self: Self, notifyServer: boolean)
	for side in self.hooks do
		self:Detach(side, notifyServer)
	end
end

function RigController.Fire(self: Self, side: Side)
	local body = self.body
	if not body or body.humanoid.Health <= 0 then
		return
	end
	if rigLocked() then
		controllers.UIController:Notice(
			if player:GetAttribute("Downed")
				then "Your Rig is down with you"
				else "Rig unpowered: light the Boiler in the Old Keep"
		)
		return
	end
	if self.steam < Rig.hookCost then
		controllers.UIController:Notice("Out of Steam")
		return
	end
	local hit = self:_findTarget(side)
	if not hit or not hit.Instance:IsA("BasePart") then
		controllers.UIController:Notice("No surface in range")
		return
	end
	self:Detach(side, false)
	local part = hit.Instance :: BasePart

	local anchor = Instance.new("Attachment")
	anchor.Name = "SkyhookAnchor"
	anchor.Parent = part
	anchor.WorldPosition = hit.Position

	local rope = Instance.new("RopeConstraint")
	rope.Attachment0 = body.attachment
	rope.Attachment1 = anchor
	rope.Length = (hit.Position - body.root.Position).Magnitude
	rope.Visible = false
	rope.Restitution = 0
	rope.Parent = body.root

	local beam = makeBeam(hookAttachment(body.character, side, body.attachment), anchor, body.root)
	self.hooks[side] = { anchor = anchor, rope = rope, beam = beam }
	self.steam -= Rig.hookCost
	self:_setFlying(true)
	hookRequest:FireServer(side, part, part.CFrame:PointToObjectSpace(hit.Position))
end

-- The move keys turned into a 3D direction: W follows the camera, so looking up or down
-- while pressing W steers up or down. A and D steer sideways.
function RigController._wishDirection(self: Self): Vector3
	local body = self.body
	if not body then
		return Vector3.zero
	end
	local move = body.humanoid.MoveDirection
	if move.Magnitude < 0.05 then
		return Vector3.zero
	end
	local cf = workspace.CurrentCamera.CFrame
	local flatLook = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = -Vector3.new(cf.UpVector.X, 0, cf.UpVector.Z)
	end
	flatLook = flatLook.Unit
	local right = flatLook:Cross(Vector3.yAxis)
	local wish = cf.LookVector * move:Dot(flatLook) + right * move:Dot(right)
	return if wish.Magnitude > 0.01 then wish.Unit else Vector3.zero
end

-- Shift in the air: a quick steam burst toward where you are steering.
function RigController.AirDash(self: Self): boolean
	local body = self.body
	if not body or body.humanoid.Health <= 0 then
		return false
	end
	local airborne = self.flying or body.humanoid.FloorMaterial == Enum.Material.Air
	local now = os.clock()
	if not airborne or now - self.lastDash < Rig.airDashCooldown or rigLocked() then
		return false
	end
	if self.steam < Rig.airDashCost then
		controllers.UIController:Notice("Out of Steam")
		return false
	end
	self.lastDash = now
	self.steam -= Rig.airDashCost
	local wish = self:_wishDirection()
	local direction = if wish.Magnitude > 0.1 then wish else workspace.CurrentCamera.CFrame.LookVector
	self:_setFlying(true)
	body.root.AssemblyLinearVelocity += direction * Rig.airDashSpeed
	if body.steam then
		body.steam:Emit(30)
	end
	controllers.AnimationController:Play("AirDash", 0.05)
	return true
end

-- The wall right in front of you, if one of your hooks is attached to it. Wall climbing only
-- works on a surface you are hooked to.
function RigController._hookedWall(self: Self, params: RaycastParams): RaycastResult?
	local body = self.body
	if not body then
		return nil
	end
	local root = body.root
	-- Look toward each hook, where the camera faces, where you steer and where you are moving.
	local directions: { Vector3 } = {
		workspace.CurrentCamera.CFrame.LookVector,
		body.humanoid.MoveDirection,
		root.AssemblyLinearVelocity,
	}
	for _, hook in self.hooks do
		table.insert(directions, 1, hook.anchor.WorldPosition - root.Position)
	end
	for _, hook in self.hooks do
		local part = hook.anchor.Parent
		if part then
			for _, direction in directions do
				local flat = Vector3.new(direction.X, 0, direction.Z)
				if flat.Magnitude > 0.05 then
					local hit = workspace:Raycast(root.Position, flat.Unit * Rig.climbReach, params)
					if
						hit
						and math.abs(hit.Normal.Y) < 0.6
						and (hit.Instance == part or hit.Instance.Parent == part.Parent)
					then
						return hit
					end
				end
			end
		end
	end
	return nil
end

local function flatUnit(v: Vector3): Vector3?
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else nil
end

-- Finds the wall to climb this frame. Once you are on a wall its direction is locked, so the
-- body never flips between faces at corners or seams. Returns the wall's outward direction and
-- how far away it is (nil during a short gap, such as a window or a gap between parts).
function RigController._climbWall(self: Self, params: RaycastParams, dt: number): (Vector3?, number?)
	local body = self.body :: Body
	local root = body.root
	local current = self.climbNormal
	if current then
		local hit = workspace:Raycast(root.Position, -current * (Rig.climbReach + 1.5), params)
		local normal = if hit and math.abs(hit.Normal.Y) < 0.6 then flatUnit(hit.Normal) else nil
		if hit and normal and normal:Dot(current) > 0.7 then
			-- Follow gentle curves, never sharp corners.
			self.climbNormal = current:Lerp(normal, math.min(1, dt * 6)).Unit
			self.climbLost = 0
			return self.climbNormal, (hit.Position - root.Position):Dot(-current)
		end
		self.climbLost += dt
		if self.climbLost < 0.2 then
			return current, nil
		end
		self.climbNormal = nil
		return nil, nil
	end
	local hit = self:_hookedWall(params)
	local normal = if hit then flatUnit(hit.Normal) else nil
	if hit and normal then
		self.climbNormal = normal
		self.climbLost = 0
		return normal, (hit.Position - root.Position):Dot(-normal)
	end
	return nil, nil
end

-- Climbs the wall: push toward it (W when facing it) to go up, away to go down, sideways to
-- shimmy. With no input you cling. At the top you mantle onto the ledge. Returns the force
-- to apply this frame.
function RigController._climb(
	self: Self,
	normal: Vector3,
	distance: number?,
	params: RaycastParams,
	dt: number
): Vector3
	local body = self.body :: Body
	local root = body.root
	local facing = -normal
	local right = facing:Cross(Vector3.yAxis)
	local move = body.humanoid.MoveDirection
	local up = move:Dot(facing)
	local strafe = move:Dot(right)
	if self.boostHeld then
		up = 1 -- holding Space (reel in) on a wall climbs straight up
	end
	if self.steam <= 0 then
		up = math.min(up, -0.25) -- out of Steam: you slide down
	elseif math.abs(up) > 0.1 or math.abs(strafe) > 0.1 then
		self.steam = math.max(0, self.steam - Rig.climbSteamPerSecond * dt)
	end

	-- Reached the top: nothing in front of your head any more.
	if up > 0.3 then
		local head =
			workspace:Raycast(root.Position + Vector3.new(0, 2.6, 0), facing * (Rig.climbReach + 1), params)
		if not head then
			self:DetachAll(true)
			self.climbNormal = nil
			self.climbing = false
			self:_setFlying(false)
			if not controllers.MovementController:TryMantle(facing) then
				root.AssemblyLinearVelocity = Vector3.new(0, 32, 0) + facing * 12
			end
			return Vector3.zero
		end
	end

	-- Keep the ropes slack so they never pull you off the wall.
	for _, hook in self.hooks do
		local ropeLength = (hook.anchor.WorldPosition - root.Position).Magnitude
		hook.rope.Length = math.max(Rig.minRopeLength, ropeLength + 0.5)
	end
	-- Hold a steady gap from the wall instead of pressing into it: pressing made the body
	-- grind against the surface and spin.
	local hold = if distance then math.clamp((distance - Rig.climbGap) * 8, -8, 8) else 0
	root.AssemblyLinearVelocity = Vector3.yAxis * (up * Rig.climbSpeed)
		+ right * (strafe * Rig.climbStrafeSpeed)
		+ facing * hold
	-- Stand upright facing the wall, set directly so nothing can tip or spin the body.
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
	body.align.CFrame = CFrame.lookAt(Vector3.zero, facing)
	return Vector3.new(0, workspace.Gravity * root.AssemblyMass, 0) -- cancels gravity
end

-- True while hooked or flying, when the Rig owns movement.
function RigController.IsBusy(self: Self): boolean
	return self.flying or next(self.hooks) ~= nil
end

function RigController._step(self: Self, dt: number)
	local body = self.body
	if not body or not body.root.Parent then
		return
	end
	if body.humanoid.Health <= 0 then
		self:DetachAll(false)
		return
	end
	-- Drop hooks whose surface is gone (for example a Colossus that despawned), and all of
	-- them when the Rig loses power (downed in Last Bastion).
	local locked = rigLocked()
	for side, hook in self.hooks do
		if locked or not hook.anchor:IsDescendantOf(workspace) then
			self:Detach(side, true)
		end
	end

	local root = body.root
	local mass = root.AssemblyMass
	local camera = workspace.CurrentCamera
	local look = camera.CFrame.LookVector
	local wish = self:_wishDirection()
	local crouchHeld = controllers.MovementController.crouchHeld
	local velocity = root.AssemblyLinearVelocity

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { body.character }
	params.RespectCanCollide = true
	local grounded = workspace:Raycast(root.Position, Vector3.new(0, -3.6, 0), params) ~= nil

	local hooked = next(self.hooks) ~= nil
	local boosting = false
	local force = Vector3.zero

	local wallNormal: Vector3?, wallDistance: number? = nil, nil
	if hooked then
		wallNormal, wallDistance = self:_climbWall(params, dt)
	else
		self.climbNormal = nil
	end
	self.climbing = wallNormal ~= nil
	if wallNormal then
		force = self:_climb(wallNormal, wallDistance, params, dt)
	elseif hooked then
		local center = Vector3.zero
		local count = 0
		for _, hook in self.hooks do
			center += hook.anchor.WorldPosition
			count += 1
		end
		center /= count
		if self.boostHeld and self.steam > 0 then
			boosting = true
			for _, hook in self.hooks do
				local distance = (hook.anchor.WorldPosition - root.Position).Magnitude
				hook.rope.Length =
					math.max(Rig.minRopeLength, math.min(hook.rope.Length, distance) - Rig.reelSpeed * dt)
			end
			local toward = center - root.Position
			local thrust = if toward.Magnitude > 0.1 then toward.Unit * 0.65 + look * 0.35 else look
			force += thrust.Unit * Rig.boostAcceleration * mass
		end
		force += wish * Rig.steerAcceleration * mass
		if crouchHeld then
			force += Vector3.new(0, -Rig.diveAcceleration, 0) * mass
		end
	elseif self.flying then
		if self.boostHeld and self.steam > 0 then
			boosting = true
			local direction = if wish.Magnitude > 0.1 then wish.Unit else look
			force += direction * Rig.airBoostAcceleration * mass
		end
		-- Full 3D air control: steer sideways, and up or down by looking that way.
		force += wish * Rig.airSteerAcceleration * mass
		if crouchHeld then
			force += Vector3.new(0, -Rig.diveAcceleration, 0) * mass
		end
		if grounded and velocity.Y <= 2 then
			self:_setFlying(false)
		end
	else
		if grounded then
			self.steam = math.min(self.capacity, self.steam + Rig.groundRefillPerSecond * steamMult() * dt)
		elseif self.airBoost and self.steam > 0 then
			-- Boost pressed mid-air: start flying on steam jets alone.
			self:_setFlying(true)
		end
	end

	if boosting then
		self.steam = math.max(0, self.steam - Rig.boostCostPerSecond * dt)
	end
	if body.steam then
		body.steam.Enabled = boosting
	end
	body.force.Force = if self.flying then force else Vector3.zero

	-- Supply crates refill Steam instantly.
	local nearCrate = false
	for _, crate in CollectionService:GetTagged("SupplyCrate") do
		if
			crate:IsA("Model")
			and (crate:GetPivot().Position - root.Position).Magnitude <= Rig.supplyCrateRadius
		then
			nearCrate = true
		end
	end
	if nearCrate and not self.nearCrate and self.steam < self.capacity then
		controllers.UIController:Notice("Steam refilled")
	end
	if nearCrate then
		self.steam = self.capacity
	end
	self.nearCrate = nearCrate

	-- Stay under the Rig's top speed (the server checks it too).
	local limit = Rig.maxSpeed * 0.97
	if self.flying and not self.climbing and velocity.Magnitude > limit then
		root.AssemblyLinearVelocity = velocity.Unit * limit
	end

	if self.flying and not self.climbing then
		body.align.CFrame = controllers.CameraController:GetYawCFrame()
		-- Only turning around the vertical axis is allowed, and not too fast, so scraping a
		-- wall or ledge can never send the body tumbling.
		local spin = root.AssemblyAngularVelocity
		root.AssemblyAngularVelocity = Vector3.new(0, math.clamp(spin.Y, -12, 12), 0)
		local heading = flatUnit(root.CFrame.LookVector)
		if heading and root.CFrame.UpVector.Y < 0.98 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + heading)
		end
	end

	self.inRange.Left = self:_findTarget("Left") ~= nil
	self.inRange.Right = self:_findTarget("Right") ~= nil
end

function RigController._onCharacter(self: Self, character: Model)
	local class = (Classes.ById :: any)[player:GetAttribute("Class") or Classes.Default]
		or (Classes.ById :: any)[Classes.Default]
	self.classCapacity = class.steamCapacity
	self.capacity = class.steamCapacity * steamMult()
	self.hookRange = class.hookRange
	self:DetachAll(false)
	self.flying = false
	self.boostHeld = false
	self.airBoost = false
	self.steam = self.capacity
	self.climbNormal = nil
	self.climbing = false
	self.body = nil

	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "RigRoot"
	attachment.Parent = root

	local force = Instance.new("VectorForce")
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Force = Vector3.zero
	force.Parent = root

	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.Responsiveness = 30
	align.MaxTorque = math.huge
	align.Enabled = false
	align.Parent = root

	self.body = {
		character = character,
		humanoid = humanoid,
		root = root,
		attachment = attachment,
		force = force,
		align = align,
		steam = nil,
	}

	-- Steam jet on the backpack vent, once the server has put the gear on.
	task.spawn(function()
		local loadout = character:WaitForChild("Loadout", 15)
		local vent = if loadout then loadout:FindFirstChild("SteamVent", true) else nil
		local body = self.body
		if vent and vent:IsA("Attachment") and body and body.character == character then
			local jet = Instance.new("ParticleEmitter")
			jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
			jet.Color = ColorSequence.new(Palette.Steam)
			jet.EmissionDirection = Enum.NormalId.Bottom
			jet.Rate = 60
			jet.Lifetime = NumberRange.new(0.3, 0.6)
			jet.Speed = NumberRange.new(12, 18)
			jet.SpreadAngle = Vector2.new(10, 10)
			jet.Size = NumberSequence.new(0.6, 2.2)
			jet.Transparency = NumberSequence.new(0.2, 1)
			jet.Enabled = false
			jet.Parent = vent
			body.steam = jet
		end
	end)

	humanoid.Died:Connect(function()
		self:DetachAll(false)
	end)
end

-- Draws or removes another player's cable.
local function onHookState(self: Self, owner: Player, side: string, part: BasePart?, offset: Vector3?)
	if owner == player then
		if part == nil then
			self:Detach(side, false) -- the server rejected this hook
		end
		return
	end
	local key = `{owner.UserId}:{side}`
	local existing = self.others[key]
	if existing then
		local anchor = existing.Attachment1
		existing:Destroy()
		if anchor then
			anchor:Destroy()
		end
		self.others[key] = nil
	end
	local character = owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if part and offset and character and root and root:IsA("BasePart") then
		local anchor = Instance.new("Attachment")
		anchor.Position = offset
		anchor.Parent = part
		local from = character:FindFirstChild(`Hook{side}`, true)
		local start: Attachment
		if from and from:IsA("Attachment") then
			start = from
		else
			start = Instance.new("Attachment")
			start.Parent = root
		end
		self.others[key] = makeBeam(start, anchor, root)
	end
end

function RigController.Init(_self: Self, all: { [string]: any })
	controllers = all
	hookRequest = Net.event("HookRequest")
end

function RigController.Start(self: Self)
	player:GetAttributeChangedSignal("SteamMult"):Connect(function()
		self.capacity = self.classCapacity * steamMult()
		self.steam = math.min(self.steam, self.capacity)
	end)
	local function hookAction(side: Side)
		return function(_: string, state: Enum.UserInputState): Enum.ContextActionResult
			if state == Enum.UserInputState.Begin then
				self:Fire(side)
			elseif state == Enum.UserInputState.End then
				self:Detach(side, true)
			end
			return Enum.ContextActionResult.Sink
		end
	end
	ContextActionService:BindAction(
		"HookLeft",
		hookAction("Left"),
		false,
		Enum.KeyCode.Q,
		Enum.KeyCode.ButtonL1
	)
	ContextActionService:BindAction(
		"HookRight",
		hookAction("Right"),
		false,
		Enum.KeyCode.E,
		Enum.KeyCode.ButtonR1
	)
	ContextActionService:BindAction("RigBoost", function(_, state)
		if state == Enum.UserInputState.Begin then
			self.boostHeld = true
			local body = self.body
			self.airBoost = body ~= nil and body.humanoid.FloorMaterial == Enum.Material.Air
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			self.boostHeld = false
			self.airBoost = false
		end
		return Enum.ContextActionResult.Pass -- Space still jumps when on the ground
	end, false, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	Net.event("HookState").OnClientEvent
		:Connect(function(owner: Player, side: string, part: BasePart?, offset: Vector3?)
			onHookState(self, owner, side, part, offset)
		end)

	Net.event("Knockback").OnClientEvent:Connect(function(velocity: Vector3)
		local body = self.body
		if not body then
			return
		end
		self:DetachAll(true)
		self:_setFlying(true)
		body.root.AssemblyLinearVelocity = velocity
	end)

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
end

return RigController
