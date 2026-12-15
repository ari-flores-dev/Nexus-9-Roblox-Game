--!strict
-- One AI Colossus: picks targets, walks the freight lot, stomps, swipes, shakes off riders,
-- takes damage by zone, cripples limbs, moves its Boiler Core and collapses when killed.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local ColossusModel = require(script.Parent.ColossusModel)

local Tuning = Combat.Colossus
local Kinds: { [string]: any } = Combat.ColossusKinds :: any

local Colossus = {}

type ActionKind = "Stomp" | "Swipe" | "Shake"

type Action = {
	kind: ActionKind,
	t: number,
	windup: number,
	strike: number,
	recover: number,
	hitDone: boolean,
}

export type DamageResult = {
	dealt: number,
	zone: CombatMath.Zone,
	killed: boolean,
	crippled: string?, -- limb name, the moment it gets crippled
	coreShiftedTo: string?,
	name: string, -- the kind's display name, for the kill feed
}

export type Colossus = {
	rig: ColossusModel.Rig,
	kind: any, -- an entry of Combat.ColossusKinds
	scale: number, -- size relative to the 31-stud base model
	hip: number, -- hip height in studs at this scale
	maxHealth: number,
	health: number,
	position: Vector3, -- point on the ground under the hips
	yaw: number,
	phase: number,
	moveBlend: number,
	action: Action?,
	cooldown: number,
	coreSpot: string,
	damageSinceShift: number,
	limbDamage: { [string]: number },
	crippled: { [string]: boolean },
	riderTime: number,
	wanderGoal: Vector3?,
	wanderTimer: number,
	dead: boolean,
	deadTime: number,
	roamMin: Vector3,
	roamMax: Vector3,
	time: number,
	-- Set by a controller (Last Bastion's horde) to steer the giant; nil walks to the nearest
	-- soldier or wanders the roam box as before.
	goal: Vector3?,
	goalIsTarget: boolean, -- the goal is a soldier, so stop at striking distance
	holdStill: boolean, -- stand in place (tearing down a barricade)
	speedScale: number,
	hitDamage: number?, -- fixed damage per stomp or swipe, instead of the kind's
	groundFn: ((Vector3, number) -> number)?, -- ground height under a point (None: roamMin.Y)
	unclamped: boolean, -- ignore the roam box (the horde keeps itself in the map)
	brain: ((Colossus, number) -> ())?, -- called every step before moving
	leap: { from: Vector3, to: Vector3, t: number, duration: number, height: number }?,
	poseInterval: number,
	sincePose: number,
	gait: number, -- 0 walk, 0.5 speedwalk, 1 sprint: how hard it leans and pumps its arms
}

export type Options = {
	health: number?,
	speedScale: number?,
	hitDamage: number?,
	groundFn: ((Vector3, number) -> number)?,
	unclamped: boolean?,
	poseInterval: number?, -- seconds between joint updates (save bandwidth on big hordes)
	boss: boolean?,
	gait: number?,
}

local knockbackEvent = Net.event("Knockback")
local rng = Random.new()

-- Every soldier a giant may go after (players and bots, not ones in last stand).
local function targets(): { Soldiers.Soldier }
	return Soldiers.targets()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function shockwave(position: Vector3, radius: number, color: Color3)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.3
	ring.Size = Vector3.new(0.4, 2, 2)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = workspace:FindFirstChild("Effects") or workspace
	local tween =
		TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.4, radius * 2, radius * 2),
			Transparency = 1,
		})
	tween:Play()
	tween.Completed:Once(function()
		ring:Destroy()
	end)
end

function Colossus.new(
	kindId: string,
	spawn: CFrame,
	parent: Instance,
	roamMin: Vector3,
	roamMax: Vector3,
	options: Options?
): Colossus
	local opts: Options = options or {}
	local kind = Kinds[kindId] or Kinds.Colossus
	local scale = kind.heightMeters * Combat.studsPerMeter / ColossusModel.HEIGHT
	local hip = ColossusModel.HIP_HEIGHT * scale
	local spots = Tuning.coreSpots
	local coreSpot = spots[rng:NextInteger(1, #spots)]
	local _, yaw, _ = spawn:ToEulerAnglesYXZ()
	local rig = ColossusModel.build(
		spawn * CFrame.new(0, ColossusModel.HIP_HEIGHT, 0),
		parent,
		coreSpot,
		{ scale = scale, hide = kind.hide, outline = kind.outline }
	)
	rig.root.CFrame = spawn * CFrame.new(0, hip, 0)
	local maxHealth = opts.health or kind.maxHealth
	local self: Colossus = {
		rig = rig,
		kind = kind,
		scale = scale,
		hip = hip,
		maxHealth = maxHealth,
		health = maxHealth,
		position = spawn.Position,
		yaw = yaw,
		phase = 0,
		moveBlend = 0,
		action = nil,
		cooldown = 2,
		coreSpot = coreSpot,
		damageSinceShift = 0,
		limbDamage = {},
		crippled = {},
		riderTime = 0,
		wanderGoal = nil,
		wanderTimer = 0,
		dead = false,
		deadTime = 0,
		roamMin = roamMin,
		roamMax = roamMax,
		time = 0,
		goal = nil,
		goalIsTarget = false,
		holdStill = false,
		speedScale = opts.speedScale or 1,
		hitDamage = opts.hitDamage,
		groundFn = opts.groundFn,
		unclamped = opts.unclamped == true,
		brain = nil,
		leap = nil,
		poseInterval = opts.poseInterval or 0,
		sincePose = 0,
		gait = opts.gait or 0,
	}
	if kind.eyes then
		for _, eye in rig.eyes do
			eye.Color = kind.eyes
		end
	end
	local model = rig.model
	model:SetAttribute("Health", self.health)
	model:SetAttribute("MaxHealth", maxHealth)
	model:SetAttribute("Boss", opts.boss == true)
	model:SetAttribute("DisplayName", kind.displayName)
	model:SetAttribute("HeightMeters", kind.heightMeters)
	model.Name = kind.displayName
	model:SetAttribute("CoreSpot", coreSpot)
	model:SetAttribute("Crippled", "")
	CollectionService:AddTag(model, "Colossus")
	return self
end

local function forward(self: Colossus): Vector3
	return Vector3.new(-math.sin(self.yaw), 0, -math.cos(self.yaw))
end

local function nearestTarget(self: Colossus): BasePart?
	local best: BasePart? = nil
	local bestDistance = self.kind.aggroRange
	for _, soldier in targets() do
		local root = soldier.root
		local distance = flat(root.Position - self.position).Magnitude
		if distance < bestDistance then
			best, bestDistance = root, distance
		end
	end
	return best
end

-- Soldiers standing or hooked on the giant's back and shoulders.
local function riders(self: Colossus): { Soldiers.Soldier }
	local torso = self.rig.segments.Torso
	local list = {}
	for _, soldier in targets() do
		local root = soldier.root
		if
			(root.Position - torso.Position).Magnitude < Tuning.shakeRadius * self.scale
			and root.Position.Y > self.rig.root.Position.Y + 2 * self.scale
		then
			table.insert(list, soldier)
		end
	end
	return list
end

local function hurtPlayersIn(center: Vector3, radius: number, damage: number, push: (Vector3) -> Vector3)
	for _, soldier in targets() do
		local root = soldier.root
		if (root.Position - center).Magnitude <= radius then
			Soldiers.damage(soldier, nil, damage, "Colossus")
			Soldiers.push(soldier, push(root.Position), knockbackEvent)
		end
	end
end

local function impact(self: Colossus, kind: ActionKind)
	local s = self.scale
	local power = self.kind.damageScale
	local knock = Tuning.knockback * math.clamp(power, 0.5, 1.4)
	-- A fixed hit (Last Bastion) replaces the kind's damage: stomp and swipe deal it in full,
	-- the shake half.
	local fixed = self.hitDamage
	local stompDamage = if fixed then fixed else Tuning.stompDamage * power
	local swipeDamage = if fixed then fixed else Tuning.swipeDamage * power
	local shakeDamage = if fixed then fixed * 0.5 else Tuning.shakeDamage * power
	if kind == "Stomp" then
		local foot = self.rig.segments.RightShin.Position
		local center = Vector3.new(foot.X, self.position.Y + 2 * s, foot.Z)
		shockwave(Vector3.new(foot.X, self.position.Y + 0.6, foot.Z), Tuning.stompRange * s, Palette.Steam)
		hurtPlayersIn(center, Tuning.stompRange * s, stompDamage, function(at: Vector3)
			local away = flat(at - center)
			local dir = if away.Magnitude > 0.1 then away.Unit else forward(self)
			return dir * knock + Vector3.new(0, knock * 0.5, 0)
		end)
	elseif kind == "Swipe" then
		local center = (self.rig.root.CFrame * CFrame.new(2 * s, -4 * s, -13 * s)).Position
		local right = self.rig.root.CFrame.RightVector
		hurtPlayersIn(center, 13 * s, swipeDamage, function()
			return (forward(self) * 0.5 - right * 0.8).Unit * knock + Vector3.new(0, knock * 0.4, 0)
		end)
	else
		local center = self.rig.segments.Torso.Position
		for _, vent in self.rig.vents do
			vent:Emit(40)
		end
		shockwave(center, Tuning.shakeRadius * s, Palette.Steam)
		hurtPlayersIn(center, (Tuning.shakeRadius + 2) * s, shakeDamage, function(at: Vector3)
			local away = flat(at - center)
			local dir = if away.Magnitude > 0.1 then away.Unit else -forward(self)
			return dir * knock + Vector3.new(0, knock * 0.6, 0)
		end)
	end
end

local function startAction(self: Colossus, kind: ActionKind)
	local windup = if kind == "Stomp"
		then Tuning.stompWindupSeconds
		elseif kind == "Swipe" then Tuning.swipeWindupSeconds
		else Tuning.shakeWindupSeconds
	local pace = self.kind.attackSpeed
	self.action = {
		kind = kind,
		t = 0,
		windup = windup / pace,
		strike = (if kind == "Swipe" then 0.22 else 0.15) / math.min(pace, 1.2),
		recover = 0.6 / pace,
		hitDone = false,
	}
	for _, eye in self.rig.eyes do
		eye.Color = Color3.fromRGB(255, 230, 160) -- eyes flare as a telegraph
	end
	if kind == "Shake" then
		for _, vent in self.rig.vents do
			vent.Rate = 30
		end
	end
end

local function finishAction(self: Colossus)
	self.action = nil
	local armHurt = self.crippled.LeftArm or self.crippled.RightArm
	self.cooldown = Tuning.attackCooldownSeconds * (if armHurt then 1.5 else 1) / self.kind.attackSpeed
	for _, eye in self.rig.eyes do
		eye.Color = self.kind.eyes or Palette.Glow
	end
	for _, vent in self.rig.vents do
		vent.Rate = 4
	end
end

-- Fills `pose` with joint rotations for the current attack.
local function actionPose(action: Action, pose: { [string]: CFrame })
	local t = action.t
	local w = ease(t / action.windup)
	local s = math.clamp((t - action.windup) / action.strike, 0, 1)
	local r = ease((t - action.windup - action.strike) / action.recover)
	if action.kind == "Stomp" then
		local lift = if t < action.windup then w else (1 - s)
		pose.RightThigh = CFrame.Angles(1.1 * lift, 0, 0)
		pose.RightShin = CFrame.Angles(-1.5 * lift, 0, 0)
		pose.Torso = CFrame.Angles(0.15 * lift - 0.12 * (1 - r) * s, 0, 0)
		pose.LeftUpperArm = CFrame.Angles(0, 0, -0.5 * lift)
		pose.RightUpperArm = CFrame.Angles(0, 0, 0.5 * lift)
	elseif action.kind == "Swipe" then
		local raise, roll, twist
		if t < action.windup then
			raise, roll, twist = 1.0 * w, 1.4 * w, -0.35 * w
		elseif s < 1 then
			raise, roll, twist = 1.0 + 0.6 * s, 1.4 - 2.0 * s, -0.35 + 0.7 * s
		else
			raise, roll, twist = 1.6 * (1 - r), -0.6 * (1 - r), 0.35 * (1 - r)
		end
		pose.RightUpperArm = CFrame.Angles(raise, 0, roll)
		pose.RightForearm = CFrame.Angles(0.5 * math.min(raise, 1), 0, 0)
		pose.Torso = CFrame.Angles(-0.15, twist, 0)
	else
		local tremble = if t < action.windup then w else 1 - r
		local jitter = math.sin(t * 40) * 0.05 * tremble
		pose.Torso = CFrame.Angles(-0.3 * tremble + jitter, math.sin(t * 33) * 0.06 * tremble, 0)
		pose.LeftUpperArm = CFrame.Angles(0.4 * tremble, 0, -1.1 * tremble)
		pose.RightUpperArm = CFrame.Angles(0.4 * tremble, 0, 1.1 * tremble)
		pose.Head = CFrame.Angles(0.4 * tremble, 0, 0)
	end
end

local function walkPose(self: Colossus, pose: { [string]: CFrame })
	-- Faster gaits lean in, stride longer and pump bent arms.
	local run = self.gait * self.moveBlend
	local swing = math.sin(self.phase) * (0.5 + 0.35 * self.gait) * self.moveBlend
	local lift = self.moveBlend * (0.8 + 0.7 * self.gait)
	local breathe = math.sin(self.time * 1.6) * 0.03
	pose.Torso = CFrame.Angles(-0.18 - 0.4 * run + breathe, math.sin(self.phase) * 0.08 * self.moveBlend, 0)
	pose.Head = CFrame.Angles(0.12 + 0.3 * run - breathe, 0, 0)
	pose.LeftThigh = CFrame.Angles(swing, 0, 0)
	pose.RightThigh = CFrame.Angles(-swing, 0, 0)
	pose.LeftShin = CFrame.Angles(-math.max(0, math.cos(self.phase)) * lift, 0, 0)
	pose.RightShin = CFrame.Angles(-math.max(0, -math.cos(self.phase)) * lift, 0, 0)
	pose.LeftUpperArm = CFrame.Angles(-swing * (0.7 + 0.6 * self.gait), 0, -0.08)
	pose.RightUpperArm = CFrame.Angles(swing * (0.7 + 0.6 * self.gait), 0, 0.08)
	pose.LeftForearm = CFrame.Angles(0.3 + 1.1 * run, 0, 0)
	pose.RightForearm = CFrame.Angles(0.3 + 1.1 * run, 0, 0)
end

local function applyPose(self: Colossus, pose: { [string]: CFrame })
	for name, motor in self.rig.joints do
		motor.C0 = self.rig.baseC0[name] * (pose[name] or CFrame.identity)
	end
end

local function clampToRoam(self: Colossus, position: Vector3): Vector3
	local x, z = position.X, position.Z
	if not self.unclamped then
		x = math.clamp(x, self.roamMin.X, self.roamMax.X)
		z = math.clamp(z, self.roamMin.Z, self.roamMax.Z)
	end
	local groundFn = self.groundFn
	if groundFn then
		-- Follow the ground, stepping up onto low ledges and dropping off higher ones smoothly.
		local ground = groundFn(Vector3.new(x, position.Y, z), self.hip)
		local y = if ground >= position.Y then ground else math.max(ground, position.Y - 60 * 0.016 * 4)
		return Vector3.new(x, y, z)
	end
	return Vector3.new(x, self.roamMin.Y, z)
end

local function stepDead(self: Colossus, dt: number)
	self.deadTime += dt
	local fall = ease(self.deadTime / 2.5)
	self.rig.root.CFrame = CFrame.new(self.position)
		* CFrame.Angles(0, self.yaw, 0)
		* CFrame.Angles(-1.35 * fall, 0, 0)
		* CFrame.new(0, self.hip * (1 - 0.75 * fall), 0)
	local pose = {
		LeftThigh = CFrame.Angles(1.2 * fall, 0, 0),
		RightThigh = CFrame.Angles(1.0 * fall, 0, 0),
		LeftShin = CFrame.Angles(-1.4 * fall, 0, 0),
		RightShin = CFrame.Angles(-1.2 * fall, 0, 0),
		LeftUpperArm = CFrame.Angles(1.6 * fall, 0, -0.4 * fall),
		RightUpperArm = CFrame.Angles(1.4 * fall, 0, 0.5 * fall),
		Head = CFrame.Angles(0.5 * fall, 0, 0),
	}
	applyPose(self, pose)
end

function Colossus.step(self: Colossus, dt: number)
	self.time += dt
	if self.dead then
		stepDead(self, dt)
		return
	end
	self.cooldown = math.max(0, self.cooldown - dt)
	local brain = self.brain
	if brain then
		brain(self, dt)
	end

	local pose: { [string]: CFrame } = {}
	local speed = 0
	local target = nearestTarget(self)

	-- A leap (onto a rooftop or across a gap): a fixed arc, arms thrown forward.
	local leap = self.leap
	if leap then
		leap.t += dt
		local f = math.clamp(leap.t / leap.duration, 0, 1)
		local flatPos = leap.from:Lerp(leap.to, f)
		self.position = flatPos + Vector3.new(0, math.sin(f * math.pi) * leap.height, 0)
		local offset = flat(leap.to - leap.from)
		if offset.Magnitude > 0.5 then
			self.yaw = math.atan2(-offset.X, -offset.Z)
		end
		pose.Torso = CFrame.Angles(-0.5, 0, 0)
		pose.LeftUpperArm = CFrame.Angles(1.4, 0, -0.3)
		pose.RightUpperArm = CFrame.Angles(1.4, 0, 0.3)
		pose.LeftThigh = CFrame.Angles(0.9, 0, 0)
		pose.RightThigh = CFrame.Angles(-0.4, 0, 0)
		pose.LeftShin = CFrame.Angles(-1.2, 0, 0)
		if f >= 1 then
			self.leap = nil
			self.position = leap.to
			shockwave(leap.to + Vector3.new(0, 0.6, 0), 10 * self.scale, Palette.Steam)
		end
		self.rig.root.CFrame = CFrame.new(self.position + Vector3.new(0, self.hip, 0))
			* CFrame.Angles(0, self.yaw, 0)
		applyPose(self, pose)
		return
	end

	if #riders(self) > 0 then
		self.riderTime += dt
	else
		self.riderTime = 0
	end

	if not self.action and self.cooldown <= 0 then
		if self.riderTime > Tuning.riderSecondsBeforeShake then
			startAction(self, "Shake")
		elseif target then
			local offset = flat(target.Position - self.position)
			local distance = offset.Magnitude
			local facing = if distance > 0.1 then forward(self):Dot(offset.Unit) else 1
			local low = target.Position.Y < self.position.Y + self.hip
			if distance < Tuning.stompRange * self.scale and facing > math.cos(math.rad(75)) and low then
				startAction(self, "Stomp")
			elseif distance < Tuning.swipeRange * self.scale and facing > math.cos(math.rad(55)) then
				startAction(self, "Swipe")
			end
		end
	end

	local action = self.action
	if action then
		action.t += dt
		if not action.hitDone and action.t >= action.windup + action.strike then
			action.hitDone = true
			impact(self, action.kind)
		end
		if action.t >= action.windup + action.strike + action.recover then
			finishAction(self)
		end
	elseif not self.holdStill then
		-- Walk toward the controller's goal, the target, or wander around the lot.
		local steered = self.goal
		local goal: Vector3? = steered or (if target then target.Position else self.wanderGoal)
		self.wanderTimer -= dt
		if
			not steered
			and not target
			and (not goal or self.wanderTimer <= 0 or flat(goal - self.position).Magnitude < 8 * self.scale)
		then
			goal = Vector3.new(
				rng:NextNumber(self.roamMin.X, self.roamMax.X),
				self.roamMin.Y,
				rng:NextNumber(self.roamMin.Z, self.roamMax.Z)
			)
			self.wanderGoal = goal
			self.wanderTimer = rng:NextNumber(6, 12)
		end
		if goal then
			local offset = flat(goal - self.position)
			if offset.Magnitude > 0.5 then
				local desired = math.atan2(-offset.X, -offset.Z)
				local diff = (desired - self.yaw + math.pi) % (2 * math.pi) - math.pi
				local turn = self.kind.turnSpeed * dt
				self.yaw += math.clamp(diff, -turn, turn)
				local stopAt = if steered
					then (if self.goalIsTarget then Tuning.stompRange * 0.45 * self.scale else 0.5)
					elseif target then Tuning.stompRange * 0.6 * self.scale
					else 4 * self.scale
				if offset.Magnitude > stopAt and math.abs(diff) < math.rad(70) then
					local legHurt = self.crippled.LeftLeg or self.crippled.RightLeg
					speed = (if legHurt then self.kind.walkSpeed * 0.5 else self.kind.walkSpeed)
						* self.speedScale
					speed = math.min(speed, offset.Magnitude / math.max(dt, 1 / 240))
				end
			end
		end
	end

	self.position = clampToRoam(self, self.position + forward(self) * speed * dt)
	local targetBlend = if speed > 0 then 1 else 0
	self.moveBlend += (targetBlend - self.moveBlend) * math.min(1, dt * 4)
	self.phase += dt * speed * 0.32 / self.scale -- bigger giants take longer strides

	local bob = math.abs(math.sin(self.phase)) * 0.6 * self.scale * self.moveBlend
	self.rig.root.CFrame = CFrame.new(self.position + Vector3.new(0, self.hip - bob, 0))
		* CFrame.Angles(0, self.yaw, 0)
	self.sincePose += dt
	if self.sincePose >= self.poseInterval then
		self.sincePose = 0
		walkPose(self, pose)
		if action then
			actionPose(action, pose)
		end
		applyPose(self, pose)
	end
end

-- Starts an attack now, if the giant is free (used to tear down barricades).
function Colossus.attack(self: Colossus, kind: ActionKind): boolean
	if self.dead or self.action or self.leap then
		return false
	end
	startAction(self, kind)
	return true
end

-- Leaps in an arc to `to` (a point on the ground or a roof). `height` overrides the arc's
-- peak above the start (to clear a wall).
function Colossus.leapTo(self: Colossus, to: Vector3, duration: number?, height: number?)
	if self.dead or self.leap then
		return
	end
	self.action = nil
	local distance = (to - self.position).Magnitude
	self.leap = {
		from = self.position,
		to = to,
		t = 0,
		duration = duration or math.clamp(distance / 45, 0.6, 1.6),
		height = height or math.max(8, (to.Y - self.position.Y) + 10 + distance * 0.15),
	}
end

function Colossus.isBusy(self: Colossus): boolean
	return self.action ~= nil or self.leap ~= nil
end

local function shiftCore(self: Colossus): string
	local options = {}
	for _, spot in Tuning.coreSpots do
		if spot ~= self.coreSpot then
			table.insert(options, spot)
		end
	end
	local spot = options[rng:NextInteger(1, #options)]
	self.coreSpot = spot
	local spotFrame = ColossusModel.CORE_SPOTS[spot]
	self.rig.coreWeld.C0 = CFrame.new(spotFrame.Position * self.scale) * spotFrame.Rotation
	self.rig.model:SetAttribute("CoreSpot", spot)
	for _, vent in self.rig.vents do
		vent:Emit(25)
	end
	return spot
end

local function cripple(self: Colossus, limb: string)
	self.crippled[limb] = true
	for _, part in self.rig.limbParts[limb] do
		part.Color = part.Color:Lerp(Palette.Soot, 0.45)
	end
	local smoke = Instance.new("Smoke")
	smoke.Color = Palette.Soot
	smoke.Size = 4 * self.scale
	smoke.RiseVelocity = 6
	smoke.Parent = self.rig.limbParts[limb][1]
	local names = {}
	for name in self.crippled do
		table.insert(names, name)
	end
	table.sort(names)
	self.rig.model:SetAttribute("Crippled", table.concat(names, ","))
end

local function die(self: Colossus)
	self.dead = true
	self.deadTime = 0
	self.action = nil
	local core = self.rig.core
	local blast = Instance.new("Explosion")
	blast.Position = core.Position
	blast.BlastPressure = 0
	blast.BlastRadius = 12 * self.scale
	blast.DestroyJointRadiusPercent = 0
	blast.Parent = workspace
	core.Color = Palette.Soot
	core.Material = Enum.Material.Slate
	for _, eye in self.rig.eyes do
		eye.Color = Palette.Soot
		eye.Material = Enum.Material.Slate
	end
	for _, vent in self.rig.vents do
		vent.Rate = 15
	end
	local light = core:FindFirstChildOfClass("PointLight")
	if light then
		light.Enabled = false
	end
end

-- Applies a hit on `part` and returns what happened, or nil if the giant is already down.
function Colossus.damage(
	self: Colossus,
	part: BasePart,
	base: number,
	kind: CombatMath.DamageKind
): DamageResult?
	if self.dead then
		return nil
	end
	local region = (part:GetAttribute("Region") :: string?) or "Body"
	local zone: CombatMath.Zone = if region == "Core"
		then "Core"
		elseif self.rig.limbParts[region] then "Limb"
		else "Body"
	local dealt = CombatMath.colossusDamage(base, kind, zone)
	if zone ~= "Core" then
		dealt = math.floor(dealt * self.kind.bodyDamageScale + 0.5)
	end
	local result: DamageResult = { dealt = dealt, zone = zone, killed = false, name = self.kind.displayName }
	local healthShare = self.maxHealth / Tuning.maxHealth

	if zone == "Limb" and not self.crippled[region] then
		self.limbDamage[region] = (self.limbDamage[region] or 0) + base
		if self.limbDamage[region] >= Tuning.limbCrippleDamage * healthShare then
			cripple(self, region)
			result.crippled = region
		end
	end

	self.health = math.max(0, self.health - dealt)
	self.damageSinceShift += dealt
	self.rig.model:SetAttribute("Health", self.health)

	if self.health <= 0 then
		result.killed = true
		die(self)
	elseif self.damageSinceShift >= self.maxHealth * Tuning.coreShiftHealthFraction then
		self.damageSinceShift = 0
		result.coreShiftedTo = shiftCore(self)
	end
	return result
end

function Colossus.destroy(self: Colossus)
	self.rig.model:Destroy()
end

return Colossus
