--!strict
-- CombatService: sets up soldiers (health, speed, gear), then checks every shot, Blast Pike and
-- sabre strike on the server before applying damage. Clients only ask; the server decides.
-- Teammates can't hurt each other. Every hit on a soldier is logged with the Soldiers registry
-- so MatchService can credit kills and assists. Bots fire through CombatService:BotFire.
--
-- Limit: shots are re-cast against current positions (no lag rewind yet).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local CombatMath = require(ReplicatedStorage.Shared.CombatMath)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Gear = require(script.Parent.Parent.World.Gear)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)

local Weapons: { [string]: any } = Combat.Weapons :: any
local Blade = Combat.Blade
local Pikes = Combat.Weapons.BlastPikes
local MAX_ORIGIN_OFFSET = 30 -- studs a shot's origin (the camera) may sit from the head
local CRATE_CHECK_SECONDS = 0.5

type Ammo = { magazine: number, reserve: number, lastShot: number, reloadUntil: number }

type ShooterState = {
	loadout: { string },
	equipped: string,
	ammo: { [string]: Ammo },
	lastMelee: number,
	downed: boolean, -- Last Bastion last stand: only the Kestrel Pistol works
	downedAmmo: Ammo?, -- the last-stand pistol's own ammo when it isn't in the loadout
}

type Pike = {
	owner: Player,
	part: BasePart,
	velocity: Vector3,
	age: number,
	stuckAt: number?, -- age when it stuck
}

local CombatService = {}

local states: { [Player]: ShooterState } = {}
local pikes: { Pike } = {}
local giants: any
local match: any
local hitConfirmed: RemoteEvent
local shotFired: RemoteEvent
local ammoSync: RemoteEvent
local loadoutSync: RemoteEvent

local function classOf(player: Player): any
	local id = player:GetAttribute("Class")
	return (Classes.ById :: any)[if typeof(id) == "string" then id else Classes.Default]
		or (Classes.ById :: any)[Classes.Default]
end

-- Blast Pike reserve for a class (Grenadiers carry more).
local function pikeReserve(class: any): number
	return class.pikeReserve or Pikes.reserve
end

local function limitedAmmo(): boolean
	return match ~= nil and match:LimitedAmmo()
end

-- Full ammo for one weapon. In Last Bastion guns carry `pveReserve` spare rounds; in PvP
-- the spare ammo is unlimited (Blast Pikes always count).
local function fullAmmo(id: string, class: any): Ammo
	local weapon = Weapons[id]
	local reserve: number
	if weapon.kind == "Pike" then
		reserve = pikeReserve(class)
	elseif weapon.kind == "Gun" and limitedAmmo() then
		reserve = weapon.pveReserve or 60
	else
		reserve = weapon.reserve or math.huge
	end
	return { magazine = weapon.magazine or 0, reserve = reserve, lastShot = 0, reloadUntil = 0 }
end

local function freshState(player: Player): ShooterState
	local class = classOf(player)
	local loadout: { string } = table.clone(class.loadout)
	local custom = match and match:StartingLoadout(player)
	if custom then
		loadout = table.clone(custom)
	end
	local ammo: { [string]: Ammo } = {}
	for _, id in loadout do
		ammo[id] = fullAmmo(id, class)
	end
	return {
		loadout = loadout,
		equipped = loadout[1],
		ammo = ammo,
		lastMelee = 0,
		downed = false,
		downedAmmo = nil,
	}
end

local function stateOf(player: Player): ShooterState
	local state = states[player]
	if not state then
		state = freshState(player)
		states[player] = state
	end
	return state
end

-- The ammo a shot or reload uses: the last-stand pistol has its own when it isn't carried.
local function ammoFor(state: ShooterState, weaponId: string): Ammo?
	if state.downed and weaponId == "KestrelPistol" and not state.ammo.KestrelPistol then
		return state.downedAmmo
	end
	return state.ammo[weaponId]
end

-- Tells the client its loadout and ammo (-1 reserve means unlimited).
local function sendLoadout(player: Player)
	local state = states[player]
	if not state or not loadoutSync then
		return
	end
	local ammo = {}
	for id, entry in state.ammo do
		ammo[id] = { entry.magazine, if entry.reserve == math.huge then -1 else entry.reserve }
	end
	local spare = state.downedAmmo
	if state.downed and spare then
		ammo.KestrelPistol = { spare.magazine, spare.reserve }
	end
	loadoutSync:FireClient(player, state.loadout, ammo, state.equipped)
end

local function regear(player: Player)
	local state = states[player]
	local character = player.Character
	if not state or not character then
		return
	end
	local list = table.clone(state.loadout)
	if state.downed and not table.find(list, "KestrelPistol") then
		table.insert(list, 1, "KestrelPistol")
	end
	Gear.equip(character, list)
	local faction = player:GetAttribute("Faction")
	if typeof(faction) == "string" then
		Gear.uniform(character, faction)
	end
	local loadout = character:FindFirstChild("Loadout")
	if loadout then
		Gear.show(loadout, state.equipped)
	end
end

local function combatantOf(character: Model?): Soldiers.Combatant?
	local soldier = Soldiers.get(character)
	return if soldier then soldier.combatant else nil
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

local function excludeList(character: Model?): { Instance }
	local list: { Instance } = {}
	if character then
		table.insert(list, character)
	end
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(list, effects)
	end
	return list
end

local function excludeParams(character: Model?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList(character)
	return params
end

-- The result of a Colossus hit as a short code for the attacker's hit marker.
local function giantCode(result: any): string?
	if not result then
		return nil
	elseif result.killed then
		return "GiantDown"
	elseif result.coreShiftedTo then
		return `CoreShift:{result.coreShiftedTo}`
	elseif result.crippled then
		return `Crippled:{result.crippled}`
	end
	return result.zone
end

-- Damages a Colossus and lets MatchService credit core breaks and kills. The mode may scale
-- the damage (Last Bastion tonics and power-ups).
local function hitGiant(
	giant: any,
	attacker: Soldiers.Combatant?,
	part: BasePart,
	base: number,
	kind: CombatMath.DamageKind
): any
	if match then
		base = match:GiantDamage(attacker, giant, base, kind)
	end
	local result = giants:Damage(giant, part, base, kind)
	if result and match then
		match:OnGiantHit(attacker, result, giant, kind)
	end
	return result
end

-- Damages a humanoid: soldiers go through the registry (teams, kill credit), anything else
-- (training dummies) just takes the damage. Returns the damage dealt.
local function hurtHumanoid(
	humanoid: Humanoid,
	attacker: Soldiers.Combatant?,
	amount: number,
	weaponId: string
): number
	local victim = Soldiers.get(humanoid.Parent)
	if victim then
		return Soldiers.damage(victim, attacker, amount, weaponId)
	end
	humanoid:TakeDamage(amount)
	return amount
end

-- Damages whatever `part` belongs to. Returns the hit code for the attacker's hit marker.
-- `soldierDamage` and `colossusBase` are the amounts before zone multipliers.
local function applyHit(
	character: Model?,
	part: BasePart,
	kind: CombatMath.DamageKind,
	soldierDamage: number,
	colossusBase: number,
	headMultiplier: number,
	weaponId: string
): (string?, number)
	local attacker = combatantOf(character)
	local giant = giants:FromPart(part)
	if giant then
		local result = hitGiant(giant, attacker, part, colossusBase, kind)
		return giantCode(result), if result then result.dealt else 0
	end
	local humanoid = humanoidOf(part)
	if not humanoid or humanoid.Health <= 0 or (character and humanoid:IsDescendantOf(character)) then
		return nil, 0
	end
	local victim = Soldiers.get(humanoid.Parent)
	if victim and not Soldiers.areEnemies(attacker, victim.combatant) then
		return "Friendly", 0
	end
	local isHead = kind == "Bullet" and (part.Name == "Head" or part:GetAttribute("HitZone") == "Head")
	local damage = if isHead then math.floor(soldierDamage * headMultiplier + 0.5) else soldierDamage
	local dealt = hurtHumanoid(humanoid, attacker, damage, weaponId)
	if dealt <= 0 then
		return nil, 0
	end
	if humanoid.Health <= 0 then
		return "Kill", dealt
	end
	return if isHead then "Head" else "Body", dealt
end

local function confirm(player: Player?, prefix: string, code: string?, amount: number, position: Vector3)
	if code and code ~= "Friendly" and player then
		hitConfirmed:FireClient(player, prefix .. code, amount, position)
	end
end

local function onEquip(player: Player, weaponId: any)
	local state = stateOf(player)
	if typeof(weaponId) ~= "string" then
		return
	end
	if state.downed then
		if weaponId ~= "KestrelPistol" then
			return
		end
	elseif not table.find(state.loadout, weaponId) then
		return
	end
	state.equipped = weaponId
	local character = player.Character
	local loadout = character and character:FindFirstChild("Loadout")
	if loadout then
		Gear.show(loadout, weaponId)
	end
end

local function fireRateOf(player: Player?): number
	local value = if player then player:GetAttribute("FireRateMult") else nil
	return if typeof(value) == "number" then math.clamp(value, 0.3, 1) else 1
end

local function canShoot(state: ShooterState, weaponId: string, weapon: any, player: Player?): Ammo?
	local ammo = ammoFor(state, weaponId)
	local now = os.clock()
	if state.equipped ~= weaponId or not ammo then
		return nil
	end
	if state.downed and weaponId ~= "KestrelPistol" then
		return nil
	end
	-- Allow a little jitter in client timing, but no faster than the weapon can fire.
	local interval = weapon.fireInterval * fireRateOf(player)
	if now < ammo.reloadUntil or now - ammo.lastShot < interval * 0.75 or ammo.magazine <= 0 then
		return nil
	end
	ammo.magazine -= 1
	ammo.lastShot = now
	return ammo
end

-- The ray directions in a shot: one for most guns, up to `pellets` for the trench gun.
local function shotDirections(weapon: any, direction: any): { Vector3 }?
	local list: { Vector3 } = {}
	if typeof(direction) == "table" then
		for i, value in direction do
			if typeof(i) ~= "number" or i > (weapon.pellets or 1) then
				return nil
			end
			if not isVector(value) or value.Magnitude < 0.5 then
				return nil
			end
			table.insert(list, value.Unit)
		end
	elseif isVector(direction) and direction.Magnitude >= 0.5 then
		list[1] = direction.Unit
	end
	return if #list > 0 then list else nil
end

-- Casts every ray of a shot from `origin`, applies damage, draws tracers for everyone but the
-- shooter, and returns the best hit code, the total damage and where it landed.
local function resolveShot(
	character: Model,
	weaponId: string,
	weapon: any,
	origin: Vector3,
	directions: { Vector3 },
	shooter: Player?
): (string?, number, Vector3?)
	local params = excludeParams(character)
	local muzzle = character:FindFirstChild(weaponId, true)
	local muzzleAttachment = muzzle and muzzle:FindFirstChild("Muzzle", true)
	local head = character:FindFirstChild("Head")
	local from = if muzzleAttachment and muzzleAttachment:IsA("Attachment")
		then muzzleAttachment.WorldPosition
		elseif head and head:IsA("BasePart") then head.Position
		else origin
	local bestCode: string? = nil
	local total = 0
	local where: Vector3? = nil
	for i, unit in directions do
		local result = workspace:Raycast(origin, unit * weapon.range, params)
		local endPosition = if result then result.Position else origin + unit * weapon.range
		if i <= 3 then -- a few tracers per shell is plenty
			for _, other in Players:GetPlayers() do
				if other ~= shooter then
					shotFired:FireClient(other, shooter, from, endPosition)
				end
			end
		end
		if result and result.Instance:IsA("BasePart") then
			local damage = CombatMath.bulletDamage(weaponId, (result.Position - origin).Magnitude, false)
			local code, dealt = applyHit(
				character,
				result.Instance,
				"Bullet",
				damage,
				damage,
				weapon.headMultiplier,
				weaponId
			)
			if code then
				total += dealt
				where = result.Position
				if bestCode == nil or code == "Kill" or (code == "Head" and bestCode ~= "Kill") then
					bestCode = code
				end
			end
		end
	end
	return bestCode, total, where
end

local function onFire(player: Player, weaponId: any, origin: any, direction: any)
	local weapon = if typeof(weaponId) == "string" then Weapons[weaponId] else nil
	if not weapon or weapon.kind ~= "Gun" or not isVector(origin) then
		return
	end
	local directions = shotDirections(weapon, direction)
	if not directions then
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
	if not canShoot(stateOf(player), weaponId, weapon, player) then
		return
	end
	local code, total, where = resolveShot(character, weaponId, weapon, origin, directions, player)
	if where then
		confirm(player, "", code, total, where)
	end
end

local function onReload(player: Player, weaponId: any)
	local weapon = if typeof(weaponId) == "string" then Weapons[weaponId] else nil
	local state = stateOf(player)
	local ammo = if weapon then ammoFor(state, weaponId) else nil
	if not weapon or not ammo or not weapon.magazine then
		return
	end
	local now = os.clock()
	if now < ammo.reloadUntil or ammo.magazine >= weapon.magazine or ammo.reserve <= 0 then
		return
	end
	local speed = player:GetAttribute("ReloadMult")
	local multiplier = if typeof(speed) == "number" then math.clamp(speed, 0.3, 1) else 1
	-- The client shows the full reload; the server accepts shots slightly early for latency.
	ammo.reloadUntil = now + weapon.reloadSeconds * multiplier * 0.85
	local take = math.min(weapon.magazine - ammo.magazine, ammo.reserve)
	ammo.magazine += take
	ammo.reserve -= take
end

-- Blast Pikes -----------------------------------------------------------------------------

local function explode(pike: Pike)
	local position = pike.part.Position
	pike.part:Destroy()
	local owner = pike.owner
	local attacker = combatantOf(owner.Character)

	local blast = Instance.new("Explosion")
	blast.Position = position
	blast.BlastPressure = 0
	blast.BlastRadius = Pikes.radius
	blast.DestroyJointRadiusPercent = 0
	blast.Parent = workspace

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = excludeList(owner.Character)
	local parts = workspace:GetPartBoundsInRadius(position, Pikes.radius, overlap)

	local giantHits: { [any]: BasePart } = {}
	local humanoids: { [Humanoid]: BasePart } = {}
	for _, part in parts do
		local giant = giants:FromPart(part)
		if giant then
			local best = giantHits[giant]
			if not best or (part.Position - position).Magnitude < (best.Position - position).Magnitude then
				giantHits[giant] = part
			end
		else
			local humanoid = humanoidOf(part)
			if humanoid and humanoid.Health > 0 and not humanoids[humanoid] then
				humanoids[humanoid] = part
			end
		end
	end

	local bestCode: string? = nil
	local total = 0
	for giant, part in giantHits do
		local core = giant.rig.core
		local target = if (core.Position - position).Magnitude <= Pikes.coreRadius + core.Size.X / 2
			then core
			else part
		local result = hitGiant(giant, attacker, target, Pikes.colossusDamage, "Blast")
		local code = giantCode(result)
		if result then
			total += result.dealt
			if code ~= "Body" and code ~= "Limb" or not bestCode then
				bestCode = code
			end
		end
	end
	for humanoid, part in humanoids do
		local victim = Soldiers.get(humanoid.Parent)
		if victim and not Soldiers.areEnemies(attacker, victim.combatant) then
			continue
		end
		local distance = (part.Position - position).Magnitude
		local scale = 1 - 0.7 * math.clamp(distance / Pikes.radius, 0, 1)
		local damage = math.floor(Pikes.soldierDamage * scale + 0.5)
		local dealt = hurtHumanoid(humanoid, attacker, damage, "BlastPikes")
		if dealt > 0 then
			total += dealt
			bestCode = if humanoid.Health <= 0 then "Kill" else (bestCode or "Body")
		end
	end
	confirm(owner, "Blast", bestCode, total, position)
end

local function makePikePart(origin: Vector3, direction: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = "BlastPike"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = Vector3.new(0.35, 0.35, 2.6)
	part.Color = Palette.Iron
	part.Material = Enum.Material.Metal
	part.CFrame = CFrame.lookAt(origin, origin + direction)
	local band = Instance.new("Part")
	band.Name = "ChargeBand"
	band.CanCollide = false
	band.CanQuery = false
	band.CanTouch = false
	band.Massless = true
	band.Size = Vector3.new(0.5, 0.5, 0.6)
	band.Color = Palette.Glow
	band.Material = Enum.Material.Neon
	band.CFrame = part.CFrame * CFrame.new(0, 0, -0.6)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = band
	weld.Parent = band
	band.Parent = part
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.15, 1.2)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.15, 1.2)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35
	trail.Color = ColorSequence.new(Palette.Steam)
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.Parent = part
	part.Parent = workspace:FindFirstChild("Effects") or workspace
	return part
end

local function onFirePike(player: Player, origin: any, direction: any)
	if not isVector(origin) or not isVector(direction) or direction.Magnitude < 0.5 then
		return
	end
	local character, root, _ = aliveCharacter(player)
	if not character or not root or (origin - root.Position).Magnitude > MAX_ORIGIN_OFFSET then
		return
	end
	if not canShoot(stateOf(player), "BlastPikes", Pikes, player) then
		return
	end
	local unit = (direction :: Vector3).Unit
	-- Launch from the tube, aimed at whatever the crosshair ray hits.
	local aimHit = workspace:Raycast(origin, unit * 600, excludeParams(character))
	local aimPoint = if aimHit then aimHit.Position else origin + unit * 600
	local tubeAttachment = character:FindFirstChild("BlastPikes", true)
	local muzzle = tubeAttachment and tubeAttachment:FindFirstChild("Muzzle", true)
	local start = if muzzle and muzzle:IsA("Attachment")
		then muzzle.WorldPosition
		else root.Position + unit * 2
	local launch = (aimPoint - start)
	launch = if launch.Magnitude > 0.1 then launch.Unit else unit
	table.insert(pikes, {
		owner = player,
		part = makePikePart(start, launch),
		velocity = launch * Pikes.speed + root.AssemblyLinearVelocity * 0.5,
		age = 0,
		stuckAt = nil,
	})
end

local function stepPikes(dt: number)
	for i = #pikes, 1, -1 do
		local pike = pikes[i]
		pike.age += dt
		if not pike.part.Parent then
			table.remove(pikes, i)
			continue
		end
		if pike.stuckAt then
			if pike.age - pike.stuckAt >= Pikes.fuseSeconds then
				table.remove(pikes, i)
				explode(pike)
			end
			continue
		end
		if pike.age >= Pikes.maxFlightSeconds then
			table.remove(pikes, i)
			explode(pike)
			continue
		end
		pike.velocity -= Vector3.new(0, Pikes.gravity * dt, 0)
		local from = pike.part.Position
		local step = pike.velocity * dt
		local params = excludeParams(pike.owner.Character)
		local hit = workspace:Raycast(from, step, params)
		if hit then
			local part = pike.part
			part.CFrame = CFrame.lookAt(hit.Position - step.Unit * 0.9, hit.Position + step.Unit)
			if not hit.Instance.Anchored then
				-- Stuck in something that moves (a Colossus): ride along with it.
				part.Anchored = false
				part.Massless = true
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = hit.Instance
				weld.Part1 = part
				weld.Parent = part
			end
			pike.stuckAt = pike.age
		else
			pike.part.CFrame = CFrame.lookAt(from + step, from + step + pike.velocity)
		end
	end
end

-- Supply crates refill the Blast Pike reserve.
local function refillAtCrates()
	for _, player in Players:GetPlayers() do
		local _, root, _ = aliveCharacter(player)
		local state = states[player]
		local ammo = state and state.ammo.BlastPikes
		local reserve = pikeReserve(classOf(player))
		if root and ammo and ammo.reserve < reserve then
			for _, crate in CollectionService:GetTagged("SupplyCrate") do
				if
					crate:IsA("Model")
					and (crate:GetPivot().Position - root.Position).Magnitude
						<= Combat.Rig.supplyCrateRadius
				then
					ammo.reserve = reserve
					ammoSync:FireClient(player, "BlastPikes", ammo.magazine, ammo.reserve)
					break
				end
			end
		end
	end
end

-- Rig Sabres --------------------------------------------------------------------------------

local function onMelee(player: Player, look: any)
	if not isVector(look) or look.Magnitude < 0.5 then
		return
	end
	local character, root, _ = aliveCharacter(player)
	if not character or not root then
		return
	end
	local state = stateOf(player)
	local now = os.clock()
	if now - state.lastMelee < Blade.cooldownSeconds * 0.8 then
		return
	end
	state.lastMelee = now

	local multiplier = CombatMath.bladeMultiplier(root.AssemblyLinearVelocity.Magnitude)
	local unit = (look :: Vector3).Unit
	local params = excludeParams(character)

	-- A swept sphere first; if we are already pressed against the target, check what is near.
	local hitPart: BasePart? = nil
	local hitPosition = root.Position
	local cast = workspace:Spherecast(root.Position, Blade.radius, unit * Blade.range, params)
	if cast and cast.Instance:IsA("BasePart") then
		hitPart, hitPosition = cast.Instance, cast.Position
	else
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
		for _, part in workspace:GetPartBoundsInRadius(root.Position + unit * 4, 6, overlap) do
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
		local code, dealt = applyHit(
			character,
			hitPart,
			"Blade",
			Blade.soldierDamage,
			Blade.colossusDamage * multiplier,
			1,
			"RigSabres"
		)
		confirm(player, "Blade", code, dealt, hitPosition)
	end
end

-- Soldiers ---------------------------------------------------------------------------------

local function setupCharacter(player: Player, character: Model)
	local state = freshState(player)
	states[player] = state
	sendLoadout(player)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local maxHealth = if match then match:MaxHealthFor(player) else Combat.Soldier.maxHealth
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.WalkSpeed = Combat.Soldier.walkSpeed
	-- Avatar parts can be swapped while the appearance loads, so gear up after it finishes.
	local waited = 0
	while not player:HasAppearanceLoaded() and waited < 5 do
		waited += task.wait(0.1)
	end
	if character.Parent and player.Character == character then
		regear(player)
	end
end

-- Loadout changes (Last Bastion) ---------------------------------------------------------------

function CombatService:Loadout(player: Player): { string }
	return stateOf(player).loadout
end

function CombatService:Equipped(player: Player): string
	return stateOf(player).equipped
end

function CombatService:HasWeapon(player: Player, weaponId: string): boolean
	return table.find(stateOf(player).loadout, weaponId) ~= nil
end

-- Gives a weapon. A gun you already carry just gets full ammo. With the gun slots full, the
-- gun in your hands is swapped out (or the first gun if you hold something else). Returns the
-- id it replaced, if any.
function CombatService:GiveWeapon(player: Player, weaponId: string, maxGuns: number): string?
	local state = stateOf(player)
	local weapon = Weapons[weaponId]
	if not weapon then
		return nil
	end
	local class = classOf(player)
	if table.find(state.loadout, weaponId) then
		state.ammo[weaponId] = fullAmmo(weaponId, class)
		sendLoadout(player)
		return nil
	end
	local replaced: string? = nil
	if weapon.kind == "Gun" then
		local guns = {}
		for _, id in state.loadout do
			if Weapons[id].kind == "Gun" then
				table.insert(guns, id)
			end
		end
		if #guns >= maxGuns then
			replaced = if table.find(guns, state.equipped) then state.equipped else guns[1]
		end
	end
	if replaced then
		local index = table.find(state.loadout, replaced) :: number
		state.loadout[index] = weaponId
		state.ammo[replaced] = nil
	else
		-- Guns go before the Blast Pikes and sabres; pikes go before the sabres.
		local insertAt = #state.loadout + 1
		for i, id in state.loadout do
			local kind: string = Weapons[id].kind
			local newKind: string = weapon.kind
			local goesFirst = if newKind == "Gun" then kind ~= "Gun" else kind == "Blade"
			if goesFirst then
				insertAt = i
				break
			end
		end
		table.insert(state.loadout, insertAt, weaponId)
	end
	state.ammo[weaponId] = fullAmmo(weaponId, class)
	state.equipped = weaponId
	regear(player)
	sendLoadout(player)
	return replaced
end

-- Takes a weapon away (it goes into the Aether Forge). Returns false if you don't carry it.
function CombatService:TakeWeapon(player: Player, weaponId: string): boolean
	local state = stateOf(player)
	local index = table.find(state.loadout, weaponId)
	if not index then
		return false
	end
	table.remove(state.loadout, index)
	state.ammo[weaponId] = nil
	if state.equipped == weaponId then
		state.equipped = state.loadout[1] or "RigSabres"
	end
	regear(player)
	sendLoadout(player)
	return true
end

-- Fills the reserve (and magazine) of every weapon, or just `weaponId`.
function CombatService:RefillAmmo(player: Player, weaponId: string?)
	local state = stateOf(player)
	local class = classOf(player)
	for id in state.ammo do
		if weaponId == nil or id == weaponId then
			state.ammo[id] = fullAmmo(id, class)
		end
	end
	sendLoadout(player)
end

-- True when a weapon is missing ammo (wall buys only sell ammo you can use).
function CombatService:NeedsAmmo(player: Player, weaponId: string): boolean
	local state = stateOf(player)
	local ammo = state.ammo[weaponId]
	local full = fullAmmo(weaponId, classOf(player))
	return ammo ~= nil and (ammo.reserve < full.reserve or ammo.magazine < full.magazine)
end

-- Last stand: the Kestrel Pistol comes out (with its own ammo if you sold it) and nothing
-- else works. Reviving puts your weapon back.
function CombatService:SetDowned(player: Player, downed: boolean)
	local state = stateOf(player)
	if state.downed == downed then
		return
	end
	state.downed = downed
	if downed then
		state.downedAmmo = if state.ammo.KestrelPistol
			then nil
			else fullAmmo("KestrelPistol", classOf(player))
		state.equipped = "KestrelPistol"
	else
		state.downedAmmo = nil
		if not table.find(state.loadout, state.equipped) then
			state.equipped = state.loadout[1] or "RigSabres"
		end
	end
	regear(player)
	sendLoadout(player)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end
end

-- Bots ------------------------------------------------------------------------------------

-- Fires a bot's gun. The bot keeps its own ammo and timing; this casts the rays, applies the
-- damage and draws the tracers. Returns the best hit code.
function CombatService:BotFire(
	character: Model,
	weaponId: string,
	origin: Vector3,
	directions: { Vector3 }
): string?
	local weapon = Weapons[weaponId]
	if not weapon or weapon.kind ~= "Gun" then
		return nil
	end
	local code = resolveShot(character, weaponId, weapon, origin, directions, nil)
	return code
end

-- A bot's sabre strike on whatever is right in front of it. Faster bots hit giants harder,
-- the same as players.
function CombatService:BotMelee(character: Model, root: BasePart, look: Vector3): string?
	if look.Magnitude < 0.1 then
		return nil
	end
	local params = excludeParams(character)
	local unit = look.Unit
	local hitPart: BasePart? = nil
	local cast = workspace:Spherecast(root.Position, Blade.radius, unit * Blade.range, params)
	if cast and cast.Instance:IsA("BasePart") then
		hitPart = cast.Instance
	else
		-- Already pressed against the target: check what is right here, preferring a Boiler Core.
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
		for _, part in workspace:GetPartBoundsInRadius(root.Position + unit * 4, 6, overlap) do
			if part:GetAttribute("Region") == "Core" then
				hitPart = part
				break
			elseif not hitPart and (giants:FromPart(part) or humanoidOf(part)) then
				hitPart = part
			end
		end
	end
	if not hitPart then
		return nil
	end
	local multiplier = CombatMath.bladeMultiplier(root.AssemblyLinearVelocity.Magnitude)
	local code = applyHit(
		character,
		hitPart,
		"Blade",
		Blade.soldierDamage,
		Blade.colossusDamage * multiplier,
		1,
		"RigSabres"
	)
	return code
end

function CombatService:Init(services: { [string]: any })
	giants = services.GiantService
	match = services.MatchService
	hitConfirmed = Net.event("HitConfirmed")
	shotFired = Net.event("ShotFired")
	ammoSync = Net.event("AmmoSync")
	loadoutSync = Net.event("LoadoutSync")
end

function CombatService:Start()
	Net.event("EquipWeapon").OnServerEvent:Connect(onEquip)
	Net.event("FireWeapon").OnServerEvent:Connect(onFire)
	Net.event("FirePike").OnServerEvent:Connect(onFirePike)
	Net.event("Reload").OnServerEvent:Connect(onReload)
	Net.event("Melee").OnServerEvent:Connect(onMelee)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	local sinceCrateCheck = 0
	RunService.Heartbeat:Connect(function(dt: number)
		stepPikes(dt)
		sinceCrateCheck += dt
		if sinceCrateCheck >= CRATE_CHECK_SECONDS then
			sinceCrateCheck = 0
			refillAtCrates()
		end
	end)
end

return CombatService
