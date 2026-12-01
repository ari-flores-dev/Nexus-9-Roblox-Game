--!strict
-- CombatService: sets up soldiers (health, speed, gear), then checks every shot and Rivet Lance
-- strike on the server before applying damage. Clients only ask; the server decides.
--
-- Prototype limits: shots are re-cast against current positions (no lag rewind yet) and
-- there are no teams, so every humanoid except the shooter can be hit. Both land in step 3.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Net = require(ReplicatedStorage.Shared.Net)
local Gear = require(script.Parent.Parent.World.Gear)

local WEAPON_ID = "LeverCarbine"
local Weapon = Combat.Weapons.LeverCarbine
local Lance = Combat.Lance
local MAX_ORIGIN_OFFSET = 30 -- studs a shot's origin (the camera) may sit from the head

type ShooterState = {
	ammo: number,
	lastShot: number,
	reloadUntil: number,
	lastMelee: number,
}

local CombatService = {}

local states: { [Player]: ShooterState } = {}
local giants: any
local hitConfirmed: RemoteEvent
local shotFired: RemoteEvent

local function freshState(): ShooterState
	return { ammo = Weapon.magazine, lastShot = 0, reloadUntil = 0, lastMelee = 0 }
end

local function aliveCharacter(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, root, humanoid
	end
	return nil, nil, nil
end

local function humanoidOf(part: Instance): Humanoid?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			return humanoid
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function isVector(value: any): boolean
	return typeof(value) == "Vector3" and value == value and value.Magnitude < 1e6 -- rejects NaN
end

local function excludeParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = { character }
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(list, effects)
	end
	params.FilterDescendantsInstances = list
	return params
end

-- Damages whatever `part` belongs to. Returns the hit kind for the shooter's hit marker.
local function applyHit(
	attacker: Player,
	part: BasePart,
	kind: CombatMath.DamageKind,
	bulletDamage: number,
	lanceMultiplier: number
): (string?, number)
	local giant = giants:FromPart(part)
	if giant then
		local base = if kind == "Lance" then Lance.colossusDamage * lanceMultiplier else bulletDamage
		local result = giants:Damage(giant, part, base, kind)
		if not result then
			return nil, 0
		end
		if result.killed then
			return "GiantDown", result.dealt
		elseif result.coreShiftedTo then
			return `CoreShift:{result.coreShiftedTo}`, result.dealt
		elseif result.crippled then
			return `Crippled:{result.crippled}`, result.dealt
		end
		return result.zone, result.dealt
	end

	local humanoid = humanoidOf(part)
	local character = attacker.Character
	if not humanoid or humanoid.Health <= 0 or (character and humanoid:IsDescendantOf(character)) then
		return nil, 0
	end
	local isHead = part.Name == "Head" or part:GetAttribute("HitZone") == "Head"
	local damage = if kind == "Lance" then Lance.soldierDamage else bulletDamage
	if kind == "Bullet" and isHead then
		damage = math.floor(damage * Weapon.headMultiplier + 0.5)
	end
	humanoid:TakeDamage(damage)
	if humanoid.Health <= 0 then
		return "Kill", damage
	end
	return if isHead and kind == "Bullet" then "Head" else "Body", damage
end

local function onFire(player: Player, origin: any, direction: any)
	if not isVector(origin) or not isVector(direction) or direction.Magnitude < 0.5 then
		return
	end
	local character, _, _ = aliveCharacter(player)
	local head = character and character:FindFirstChild("Head")
	if not character or not head or not head:IsA("BasePart") then
		return
	end
	if (origin - head.Position).Magnitude > MAX_ORIGIN_OFFSET then
		return
	end
	local state = states[player] or freshState()
	states[player] = state
	local now = os.clock()
	-- Allow a little jitter in client timing, but no faster than the gun can fire.
	if now < state.reloadUntil or now - state.lastShot < Weapon.fireInterval * 0.75 or state.ammo <= 0 then
		return
	end
	state.ammo -= 1
	state.lastShot = now

	local unit = (direction :: Vector3).Unit
	local result = workspace:Raycast(origin, unit * Weapon.range, excludeParams(character))
	local endPosition = if result then result.Position else origin + unit * Weapon.range

	local muzzle = character:FindFirstChild("Muzzle", true)
	local from = if muzzle and muzzle:IsA("Attachment") then muzzle.WorldPosition else head.Position
	for _, other in Players:GetPlayers() do
		if other ~= player then
			shotFired:FireClient(other, player, from, endPosition)
		end
	end

	if result and result.Instance:IsA("BasePart") then
		local distance = (result.Position - origin).Magnitude
		local damage = CombatMath.bulletDamage(WEAPON_ID, distance, false)
		local hitKind, dealt = applyHit(player, result.Instance, "Bullet", damage, 1)
		if hitKind then
			hitConfirmed:FireClient(player, hitKind, dealt, result.Position)
		end
	end
end

local function onReload(player: Player)
	local state = states[player] or freshState()
	states[player] = state
	local now = os.clock()
	if now < state.reloadUntil then
		return
	end
	-- The client shows the full reload; the server accepts shots slightly early for latency.
	state.reloadUntil = now + Weapon.reloadSeconds * 0.85
	state.ammo = Weapon.magazine
end

local function onMelee(player: Player, look: any)
	if not isVector(look) or look.Magnitude < 0.5 then
		return
	end
	local character, root, _ = aliveCharacter(player)
	if not character or not root then
		return
	end
	local state = states[player] or freshState()
	states[player] = state
	local now = os.clock()
	if now - state.lastMelee < Lance.cooldownSeconds * 0.8 then
		return
	end
	state.lastMelee = now

	local speed = root.AssemblyLinearVelocity.Magnitude
	local multiplier = CombatMath.lanceMultiplier(speed)
	local unit = (look :: Vector3).Unit
	local params = excludeParams(character)

	-- A swept sphere first; if we are already pressed against the target, check what is near.
	local hitPart: BasePart? = nil
	local hitPosition = root.Position
	local cast = workspace:Spherecast(root.Position, Lance.radius, unit * Lance.range, params)
	if cast and cast.Instance:IsA("BasePart") then
		hitPart, hitPosition = cast.Instance, cast.Position
	else
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
		local nearby = workspace:GetPartBoundsInRadius(root.Position + unit * 4, 6, overlap)
		for _, part in nearby do
			-- Prefer the Boiler Core, then anything that can take damage.
			if part:GetAttribute("Region") == "Core" then
				hitPart = part
				break
			elseif not hitPart and (giants:FromPart(part) or humanoidOf(part)) then
				hitPart = part
			end
		end
		if hitPart then
			hitPosition = hitPart.Position
		end
	end
	if hitPart then
		local hitKind, dealt = applyHit(player, hitPart, "Lance", 0, multiplier)
		if hitKind then
			hitConfirmed:FireClient(player, `Lance{hitKind}`, dealt, hitPosition)
		end
	end
end

local function setupCharacter(player: Player, character: Model)
	states[player] = freshState()
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	humanoid.MaxHealth = Combat.Soldier.maxHealth
	humanoid.Health = Combat.Soldier.maxHealth
	humanoid.WalkSpeed = Combat.Soldier.walkSpeed
	-- Avatar parts can be swapped while the appearance loads, so gear up after it finishes.
	local waited = 0
	while not player:HasAppearanceLoaded() and waited < 5 do
		waited += task.wait(0.1)
	end
	if character.Parent then
		Gear.equip(character)
	end
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end
end

function CombatService:Init(services: { [string]: any })
	giants = services.GiantService
	hitConfirmed = Net.event("HitConfirmed")
	shotFired = Net.event("ShotFired")
end

function CombatService:Start()
	Net.event("FireWeapon").OnServerEvent:Connect(onFire)
	Net.event("Reload").OnServerEvent:Connect(onReload)
	Net.event("Melee").OnServerEvent:Connect(onMelee)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return CombatService
