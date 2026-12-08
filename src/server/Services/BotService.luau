--!strict
-- BotService: AI soldiers that fill both teams up to Match.teamSize, so a full 12 v 12
-- Breakthrough plays even when you test alone.
--
-- Bots are ordinary R15 characters in their faction's uniform with a real class loadout. They
-- walk to the active objectives with PathfindingService (attackers push onto the points,
-- defenders hold them), shoot the nearest enemy they can see with a short reaction delay and
-- some aim error, slash anyone who gets close, and plink at the wild Colossus's Boiler Core
-- when no soldier is around. They do not use the Skyhook Rig.
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Animations = require(ReplicatedStorage.Shared.Config.Animations)
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local Gear = require(script.Parent.Parent.World.Gear)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)

local Tuning = Match.Bots
local Weapons: { [string]: any } = Combat.Weapons :: any
local Soldier = Combat.Soldier
local RUN_SPEED = 21
local MELEE_RANGE = 8
local CLEAR_BODY_SECONDS = 3.5

-- Roblox's stock R15 animations (free for every game).
local STOCK: { [string]: string } = {
	Idle = "rbxassetid://507766666",
	Walk = "rbxassetid://507777826",
	Run = "rbxassetid://507767714",
	Fall = "rbxassetid://507767968",
}
local HOLDS: { [string]: string } = {
	KestrelPistol = "HoldPistol",
	HarrierCarbine = "HoldRifle",
	LeverCarbine = "HoldRifle",
	DrumTrenchGun = "HoldRifle",
}

-- Class mix for a 12-strong team, repeated if the team is bigger.
local CLASS_CYCLE = {
	"Fusilier",
	"SkyhookRanger",
	"Grenadier",
	"Fusilier",
	"FieldOfficer",
	"SkyhookRanger",
	"Fusilier",
	"Grenadier",
	"FieldOfficer",
	"Fusilier",
	"SkyhookRanger",
	"Grenadier",
}

local SKIN_TONES = {
	Color3.fromRGB(234, 192, 160),
	Color3.fromRGB(204, 150, 110),
	Color3.fromRGB(160, 108, 76),
	Color3.fromRGB(110, 74, 52),
	Color3.fromRGB(244, 210, 182),
}

local UNIFORM: { [string]: { coat: Color3, trousers: Color3 } } = {
	BrassConcord = { coat = Color3.fromRGB(92, 96, 58), trousers = Color3.fromRGB(70, 66, 46) },
	IronDominion = { coat = Color3.fromRGB(58, 56, 60), trousers = Color3.fromRGB(40, 38, 42) },
}

type Bot = {
	combatant: Soldiers.Combatant,
	slot: number,
	alive: boolean,
	spawning: boolean,
	respawnAt: number,
	model: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	soldier: Soldiers.Soldier?,
	tracks: { [string]: AnimationTrack },
	moveTrack: string?,
	weaponId: string,
	magazine: number,
	reloadUntil: number,
	lastShot: number,
	lastMelee: number,
	target: Soldiers.Soldier?,
	targetSince: number,
	aimPart: BasePart?, -- set when shooting a Colossus core instead of a soldier
	goal: Vector3?,
	goalObjective: string?,
	waypoints: { PathWaypoint },
	waypointIndex: number,
	pathing: boolean,
	lastRepath: number,
	lastPosition: Vector3,
	stuckTime: number,
	lastHealth: number,
	lastHurt: number,
	strafe: number,
	nextStrafe: number,
	nextThink: number,
}

local BotService = {}

local services: { [string]: any }
local bots: { Bot } = {}
local folder: Folder
local rng = Random.new()

local function clock(): number
	return os.clock()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Building ---------------------------------------------------------------------------------

local function loadTrack(
	animator: Animator,
	id: string,
	priority: Enum.AnimationPriority,
	looped: boolean
): AnimationTrack?
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not track then
		return nil
	end
	track.Priority = priority
	track.Looped = looped
	return track
end

local function buildModel(bot: Bot): Model?
	local c = bot.combatant
	local look = UNIFORM[c.team]
	local description = Instance.new("HumanoidDescription")
	local skin = SKIN_TONES[(bot.slot - 1) % #SKIN_TONES + 1]
	description.HeadColor = skin
	description.LeftArmColor = look.coat
	description.RightArmColor = look.coat
	description.TorsoColor = look.coat
	description.LeftLegColor = look.trousers
	description.RightLegColor = look.trousers
	local ok, model = pcall(function()
		local players = Players :: any
		if players.CreateHumanoidModelFromDescriptionAsync then
			return players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
		end
		return players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn(`[Nexus9] Could not build a bot: {model}`)
		return nil
	end
	model.Name = c.name
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.MaxHealth = Soldier.maxHealth
	humanoid.Health = Soldier.maxHealth
	humanoid.WalkSpeed = RUN_SPEED
	humanoid.BreakJointsOnDeath = true
	-- Keep bots on their feet: no tripping, no seats.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	return model
end

local function playMove(bot: Bot, name: string?)
	if bot.moveTrack == name then
		return
	end
	if bot.moveTrack then
		local current = bot.tracks[bot.moveTrack]
		if current then
			current:Stop(0.2)
		end
	end
	bot.moveTrack = name
	local track = if name then bot.tracks[name] else nil
	if track then
		track:Play(0.2)
	end
end

local function spawnBot(bot: Bot)
	if bot.spawning or bot.alive then
		return
	end
	bot.spawning = true
	local c = bot.combatant
	local model = buildModel(bot)
	if not model or not table.find(bots, bot) or services.MatchService:GetState() ~= "Battle" then
		bot.spawning = false
		if model then
			model:Destroy()
		end
		return
	end
	local class = Classes.ById[c.class :: any]
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model:PivotTo(services.MatchService:SpawnPoint(c.team))
	model.Parent = folder
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	Gear.equip(model, class.loadout)
	Gear.uniform(model, c.team)
	services.MatchService:Protect(model)

	bot.model, bot.humanoid, bot.root = model, humanoid, root
	bot.soldier = Soldiers.register(c, model)
	bot.alive = true
	bot.spawning = false
	bot.weaponId = class.loadout[1]
	bot.magazine = Weapons[bot.weaponId].magazine
	bot.reloadUntil = 0
	bot.target = nil
	bot.aimPart = nil
	bot.goal = nil
	bot.goalObjective = nil
	bot.waypoints = {}
	bot.waypointIndex = 1
	bot.lastRepath = 0
	bot.lastPosition = root.Position
	bot.stuckTime = 0
	bot.lastHealth = humanoid.Health
	bot.lastHurt = 0
	bot.nextThink = clock() + rng:NextNumber(0, Tuning.thinkSeconds)

	-- Animations: stock locomotion plus the weapon hold uploaded for players.
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	bot.tracks = {}
	bot.moveTrack = nil
	for name, id in STOCK do
		local track = loadTrack(animator :: Animator, id, Enum.AnimationPriority.Core, name ~= "Fall")
		if track then
			bot.tracks[name] = track
		end
	end
	local holdName = HOLDS[bot.weaponId]
	local holdId = holdName and (Animations :: any)[holdName]
	if holdId and holdId ~= 0 then
		local hold =
			loadTrack(animator :: Animator, `rbxassetid://{holdId}`, Enum.AnimationPriority.Action, true)
		if hold then
			hold:Play(0.2)
			bot.tracks.Hold = hold
		end
	end
	playMove(bot, "Idle")
end

local function despawnModel(bot: Bot)
	local model = bot.model
	bot.model, bot.humanoid, bot.root, bot.soldier = nil, nil, nil, nil
	bot.alive = false
	bot.target = nil
	if model then
		Soldiers.unregister(model)
		model:Destroy()
	end
end

-- Senses -----------------------------------------------------------------------------------

local function sightParams(bot: Bot): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { bot.model :: Model }
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(exclude, effects)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

local function eye(bot: Bot): Vector3
	return (bot.root :: BasePart).Position + Vector3.new(0, 1.6, 0)
end

local function aimPoint(target: Soldiers.Soldier): Vector3
	local torso = target.character:FindFirstChild("UpperTorso") or target.character:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.Position
	end
	return target.root.Position + Vector3.new(0, 1, 0)
end

local function canSee(bot: Bot, model: Instance, point: Vector3, params: RaycastParams): boolean
	local from = eye(bot)
	local result = workspace:Raycast(from, point - from, params)
	return result == nil or result.Instance:IsDescendantOf(model)
end

local function findTarget(bot: Bot, params: RaycastParams): Soldiers.Soldier?
	local position = (bot.root :: BasePart).Position
	local candidates: { { soldier: Soldiers.Soldier, distance: number } } = {}
	for _, other in Soldiers.alive() do
		if other.combatant.team ~= bot.combatant.team then
			local distance = (other.root.Position - position).Magnitude
			if distance <= Tuning.sightRange then
				table.insert(candidates, { soldier = other, distance = distance })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	-- Keep the current target while it stays visible, so bots don't flick between people.
	local current = bot.target
	if current and Soldiers.isAlive(current) then
		local distance = (current.root.Position - position).Magnitude
		if distance <= Tuning.sightRange and canSee(bot, current.character, aimPoint(current), params) then
			return current
		end
	end
	for i = 1, math.min(4, #candidates) do
		local soldier = candidates[i].soldier
		if canSee(bot, soldier.character, aimPoint(soldier), params) then
			return soldier
		end
	end
	return nil
end

-- Movement ---------------------------------------------------------------------------------

local function chooseGoal(bot: Bot)
	local active = services.MatchService:ActiveObjectives()
	if #active == 0 then
		bot.goal = nil
		return
	end
	local position = (bot.root :: BasePart).Position
	local pick = active[1]
	if bot.combatant.team == Match.Attackers then
		-- Attackers mostly go for the nearest point, with some spread across the others.
		table.sort(active, function(a, b)
			return (a.position - position).Magnitude < (b.position - position).Magnitude
		end)
		pick = if #active > 1 and rng:NextNumber() < 0.35 then active[2] else active[1]
	else
		-- Defenders split across the points, favoring the one under the most pressure.
		table.sort(active, function(a, b)
			return a.progress > b.progress
		end)
		pick = if rng:NextNumber() < 0.6 then active[1] else active[rng:NextInteger(1, #active)]
	end
	local radius = Match.Breakthrough.captureRadius * 0.7
	local angle = rng:NextNumber() * math.pi * 2
	local distance = rng:NextNumber() * radius
	bot.goal = pick.position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	bot.goalObjective = pick.id
end

local function computePath(bot: Bot, goal: Vector3)
	if bot.pathing then
		return
	end
	bot.pathing = true
	bot.lastRepath = clock()
	task.spawn(function()
		local root = bot.root
		if not root then
			bot.pathing = false
			return
		end
		local path = PathfindingService:CreatePath({
			AgentRadius = 2.2,
			AgentHeight = 5.5,
			AgentCanJump = true,
			AgentCanClimb = false,
			WaypointSpacing = 10,
		})
		local ok = pcall(function()
			path:ComputeAsync(root.Position, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			bot.waypoints = path:GetWaypoints()
			bot.waypointIndex = math.min(2, #bot.waypoints)
		else
			bot.waypoints = {}
			bot.waypointIndex = 1
		end
		bot.pathing = false
	end)
end

local function moveAlongPath(bot: Bot)
	local humanoid = bot.humanoid :: Humanoid
	local root = bot.root :: BasePart
	local goal = bot.goal
	if not goal then
		humanoid:MoveTo(root.Position)
		return
	end
	if flat(goal - root.Position).Magnitude < 4 then
		humanoid:MoveTo(root.Position)
		return
	end
	if clock() - bot.lastRepath > Tuning.repathSeconds then
		computePath(bot, goal)
	end
	local waypoint = bot.waypoints[bot.waypointIndex]
	while waypoint and flat(waypoint.Position - root.Position).Magnitude < 4 do
		bot.waypointIndex += 1
		waypoint = bot.waypoints[bot.waypointIndex]
	end
	if waypoint then
		humanoid:MoveTo(waypoint.Position)
		if waypoint.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
	else
		humanoid:MoveTo(goal) -- no path yet: head straight there
	end
end

-- Combat -----------------------------------------------------------------------------------

local function spreadDirection(direction: Vector3, degrees: number): Vector3
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber() * math.pi * 2
	local frame = CFrame.lookAt(Vector3.zero, direction)
	return (frame * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

local function tryFire(bot: Bot, point: Vector3, velocity: Vector3)
	local weapon = Weapons[bot.weaponId]
	local now = clock()
	if now < bot.reloadUntil then
		return
	end
	if bot.magazine <= 0 then
		bot.magazine = weapon.magazine
		bot.reloadUntil = now + weapon.reloadSeconds
		return
	end
	if now - bot.lastShot < weapon.fireInterval * Tuning.fireIntervalMultiplier then
		return
	end
	local origin = eye(bot)
	local distance = (point - origin).Magnitude
	local lead = velocity * math.clamp(distance / 600, 0, 0.25)
	local direction = (point + lead - origin).Unit
	local error = Tuning.aimErrorDegrees + distance / 70
	-- One aim error per shot; trench gun pellets then spread like the real gun.
	local aimed = spreadDirection(direction, error)
	local directions = {}
	if weapon.pellets then
		for _ = 1, weapon.pellets do
			table.insert(directions, spreadDirection(aimed, weapon.hipSpreadDegrees))
		end
	else
		directions[1] = aimed
	end
	bot.lastShot = now
	bot.magazine -= 1
	services.CombatService:BotFire(bot.model, bot.weaponId, origin, directions)
end

local function face(bot: Bot, point: Vector3)
	local root = bot.root :: BasePart
	local look = flat(point - root.Position)
	if look.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
	end
end

local function think(bot: Bot, dt: number)
	local humanoid = bot.humanoid :: Humanoid
	local root = bot.root :: BasePart
	local now = clock()

	-- Health regen, the same rule as players.
	if humanoid.Health < bot.lastHealth then
		bot.lastHurt = now
	end
	if humanoid.Health < humanoid.MaxHealth and now - bot.lastHurt >= Soldier.regenDelaySeconds then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + Soldier.regenPerSecond * dt)
	end
	bot.lastHealth = humanoid.Health

	-- Objective goal: refresh when there is none, the point fell, or we arrived and lingered.
	local active = services.MatchService:ActiveObjectives()
	local goalStillActive = false
	for _, o in active do
		if o.id == bot.goalObjective then
			goalStillActive = true
		end
	end
	if not bot.goal or not goalStillActive or rng:NextNumber() < 0.004 then
		chooseGoal(bot)
		bot.waypoints = {}
		if bot.goal then
			computePath(bot, bot.goal)
		end
	end

	-- Targets.
	local params = sightParams(bot)
	local target = findTarget(bot, params)
	if target ~= bot.target then
		bot.target = target
		bot.targetSince = now
	end
	bot.aimPart = nil
	if not target then
		local giant, core = services.GiantService:Nearest(root.Position, 150)
		if giant and core and canSee(bot, giant, core.Position, params) then
			bot.aimPart = core
		end
	end

	-- Move: toward the goal, but circle-strafe a close enemy.
	local fighting = target ~= nil or bot.aimPart ~= nil
	if target and (target.root.Position - root.Position).Magnitude < 30 then
		if now >= bot.nextStrafe then
			bot.strafe = if rng:NextNumber() < 0.5 then -1 else 1
			bot.nextStrafe = now + rng:NextNumber(0.8, 1.8)
		end
		local toTarget = flat(target.root.Position - root.Position)
		local side = toTarget.Unit:Cross(Vector3.yAxis) * bot.strafe
		local closeIn = if bot.weaponId == "DrumTrenchGun" then toTarget.Unit * 0.6 else Vector3.zero
		humanoid:MoveTo(root.Position + (side + closeIn) * 10)
	else
		moveAlongPath(bot)
	end
	humanoid.AutoRotate = not fighting

	-- Stuck? Hop and try another route.
	local moved = flat(root.Position - bot.lastPosition).Magnitude
	bot.lastPosition = root.Position
	if humanoid.MoveDirection.Magnitude > 0.1 and moved < 0.4 * dt * RUN_SPEED then
		bot.stuckTime += dt
		if bot.stuckTime > 1.2 then
			humanoid.Jump = true
			bot.stuckTime = 0
			bot.waypoints = {}
			if bot.goal then
				local angle = rng:NextNumber() * math.pi * 2
				bot.goal += Vector3.new(math.cos(angle) * 8, 0, math.sin(angle) * 8)
				computePath(bot, bot.goal)
			end
		end
	else
		bot.stuckTime = 0
	end

	-- Locomotion animation.
	local speed = flat(root.AssemblyLinearVelocity).Magnitude
	if humanoid.FloorMaterial == Enum.Material.Air then
		playMove(bot, "Fall")
	elseif speed > 12 then
		playMove(bot, "Run")
	elseif speed > 1 then
		playMove(bot, "Walk")
	else
		playMove(bot, "Idle")
	end

	-- Shoot.
	if target then
		local point = aimPoint(target)
		local distance = (point - root.Position).Magnitude
		if distance <= MELEE_RANGE and now - bot.lastMelee > Combat.Blade.cooldownSeconds * 2 then
			bot.lastMelee = now
			services.CombatService:BotMelee(bot.model, root, point - root.Position)
		elseif now - bot.targetSince >= Tuning.reactionSeconds then
			local weapon = Weapons[bot.weaponId]
			if distance <= weapon.falloffEnd * 1.4 then
				tryFire(bot, point, target.root.AssemblyLinearVelocity)
			end
		end
	elseif bot.aimPart then
		tryFire(bot, bot.aimPart.Position, Vector3.zero)
	end
end

-- Faces fighting bots toward their target every frame, so they don't spin between thinks.
local function faceTargets()
	for _, bot in bots do
		if bot.alive and bot.root then
			local point = if bot.target and Soldiers.isAlive(bot.target)
				then bot.target.root.Position
				elseif bot.aimPart then bot.aimPart.Position
				else nil
			if point then
				face(bot, point)
			end
		end
	end
end

-- Team management --------------------------------------------------------------------------

local function newBot(team: string, slot: number): Bot
	local names = (Tuning.names :: any)[team]
	local name = names[(slot - 1) % #names + 1]
	if slot > #names then
		name ..= ` {slot}`
	end
	local class = CLASS_CYCLE[(slot - 1) % #CLASS_CYCLE + 1]
	local bot: Bot = {
		combatant = nil :: any,
		slot = slot,
		alive = false,
		spawning = false,
		respawnAt = 0,
		model = nil,
		humanoid = nil,
		root = nil,
		soldier = nil,
		tracks = {},
		moveTrack = nil,
		weaponId = Classes.ById[class :: any].loadout[1],
		magazine = 0,
		reloadUntil = 0,
		lastShot = 0,
		lastMelee = 0,
		target = nil,
		targetSince = 0,
		aimPart = nil,
		goal = nil,
		goalObjective = nil,
		waypoints = {},
		waypointIndex = 1,
		pathing = false,
		lastRepath = 0,
		lastPosition = Vector3.zero,
		stuckTime = 0,
		lastHealth = Soldier.maxHealth,
		lastHurt = 0,
		strafe = 1,
		nextStrafe = 0,
		nextThink = 0,
	}
	bot.combatant = services.MatchService:CreateCombatant(name, team, class, nil, bot)
	return bot
end

local function removeBot(bot: Bot)
	local index = table.find(bots, bot)
	if index then
		table.remove(bots, index)
	end
	despawnModel(bot)
	services.MatchService:RemoveCombatant(bot.combatant)
end

-- Adds or removes bots so each team has Match.teamSize soldiers.
function BotService:Reconcile()
	if services.MatchService:GetState() ~= "Battle" then
		return
	end
	for _, team in { Match.Attackers, Match.Defenders } do
		local want = if Match.fillWithBots
			then math.max(0, Match.teamSize - services.MatchService:CountHumans(team))
			else 0
		local mine: { Bot } = {}
		local used: { [number]: boolean } = {}
		for _, bot in bots do
			if bot.combatant.team == team then
				table.insert(mine, bot)
				used[bot.slot] = true
			end
		end
		-- Too many: remove dead ones first, then the most recently added.
		table.sort(mine, function(a, b)
			if a.alive ~= b.alive then
				return not a.alive
			end
			return a.slot > b.slot
		end)
		for i = 1, #mine - want do
			removeBot(mine[i])
		end
		-- Too few: add bots in free name slots, spawning a few at a time.
		local slot = 1
		for i = #mine + 1, want do
			while used[slot] do
				slot += 1
			end
			used[slot] = true
			local bot = newBot(team, slot)
			bot.respawnAt = clock() + (i - #mine) * 0.15 -- the Heartbeat loop spawns it
			table.insert(bots, bot)
		end
	end
end

-- Called by MatchService when a bot goes down.
function BotService:OnDown(combatant: Soldiers.Combatant)
	for _, bot in bots do
		if bot.combatant == combatant then
			bot.alive = false
			bot.target = nil
			bot.respawnAt = clock() + Match.respawnSeconds
			for _, track in bot.tracks do
				track:Stop(0.1)
			end
			local model = bot.model
			task.delay(CLEAR_BODY_SECONDS, function()
				if model and bot.model == model and not bot.alive then
					despawnModel(bot)
				end
			end)
			return
		end
	end
end

function BotService:Clear()
	for i = #bots, 1, -1 do
		removeBot(bots[i])
	end
end

function BotService:Init(all: { [string]: any })
	services = all
	folder = Instance.new("Folder")
	folder.Name = "Bots"
	folder.Parent = workspace
end

function BotService:Start()
	RunService.Heartbeat:Connect(function(dt: number)
		if #bots == 0 then
			return
		end
		local now = clock()
		local battle = services.MatchService:GetState() == "Battle"
		for _, bot in bots do
			if bot.alive and bot.humanoid and bot.root then
				if bot.humanoid.Health <= 0 then
					continue
				end
				if battle and now >= bot.nextThink then
					local elapsed = Tuning.thinkSeconds + (now - bot.nextThink)
					bot.nextThink = now + Tuning.thinkSeconds
					think(bot, elapsed)
				end
			elseif battle and not bot.spawning and not bot.alive and now >= bot.respawnAt then
				if bot.model then
					despawnModel(bot)
				end
				task.spawn(spawnBot, bot)
			end
		end
		faceTargets()
	end)
end

return BotService
