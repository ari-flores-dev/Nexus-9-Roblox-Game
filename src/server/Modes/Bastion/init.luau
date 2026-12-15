--!strict
-- Last Bastion: co-op survival. Everyone holds a walled town against endless rounds of giants.
--
--   Rounds   Each round sends more giants, tougher and faster. They come out of the wilds,
--            tear the plank barricades off the breaches in the town wall and hunt the soldiers
--            through the streets (Horde). A Ravager (boss) joins every 8th round, the 50 m
--            Warden every 30th.
--   Points   Hits, kills and rebuilding planks earn points; spend them on gates into new
--            districts, wall-buy guns and ammo, tonics, the Fortune Crate and the Aether Forge
--            (Stations). Everyone starts with the Kestrel Pistol and the Rig Sabres; the
--            Skyhook Rig stays unpowered until someone lights the Boiler in the Old Keep.
--   Downs    A lethal hit puts you in last stand with your pistol. A teammate revives you, or
--            you bleed out and return next round with nothing but your points. Solo, a Second
--            Wind tonic gets you back up. When nobody is standing, the bastion falls.
--
-- Replicated: MatchState.Bastion attributes Round, Phase (Pre | Round | Break | Over),
-- PhaseEndsAt, GiantsLeft, Power, BossRound, DeathblowUntil, DoublePayUntil; per player the
-- attributes Points, Tonics, Downed, RigLocked and the tonic multipliers. One-off moments go
-- through the BastionEvent remote (see `remote` below).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(script.Parent.Types)
local Colossus = require(script.Parent.Parent.Giants.Colossus)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local Horde = require(script.Horde)
local Nav = require(script.Nav)
local Stations = require(script.Stations)

type Record = Stations.Record
type Giant = Colossus.Colossus

type Down = {
	player: Player,
	soldier: Soldiers.Soldier,
	rec: Record,
	bleedAt: number,
	selfAt: number?, -- solo Second Wind: gets up by themselves at this time
	prompt: ProximityPrompt?,
	holds: { [Player]: number },
}

type Drop = { id: string, part: BasePart, expiresAt: number }

type HordeInfo = { boss: boolean, warden: boolean }

local Rounds = Bastion.Rounds
local Points = Bastion.Points
local PowerUps: { [string]: any } = Bastion.PowerUps :: any
local NAV_SPACING = 4
local FLOW_SECONDS = 0.4
local GRACE_SECONDS = 10 -- after (re)spawning everyone, before "nobody is standing" ends the game

return function(host: Types.Host): Types.Mode
	local services = host.services
	local combat = services.CombatService
	local giants = services.GiantService
	local matchService = services.MatchService
	local layout = host.map.bastion
	local remote = Net.event("BastionEvent")
	local rng = Random.new()

	local folder = Instance.new("Folder")
	folder.Name = "Bastion"
	folder.Parent = host.state

	local records: { [Player]: Record } = {}
	local downs: { [Player]: Down } = {}
	local horde: { [Giant]: HordeInfo } = {}
	local drops: { Drop } = {}
	local aliveCount = 0
	local round = 0
	local phase = "Pre"
	local phaseEndsAt = 0
	local toSpawn = 0
	local spawned = 0
	local nextSpawnAt = 0
	local spawnInterval = Rounds.spawnInterval
	local bossPending = false
	local bossAfter = 0
	local dropsThisRound = 0
	local deathblowUntil = 0
	local doublePayUntil = 0
	local graceUntil = 0
	local flowAt = 0
	local roundHealth = Rounds.baseHealth
	local stopped = false

	-- Rays against the town only (never soldiers, giants or effects).
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Include
	groundParams.FilterDescendantsInstances = { host.map.model }
	groundParams.IgnoreWater = true
	local sightParams = RaycastParams.new()
	sightParams.FilterType = Enum.RaycastFilterType.Include
	sightParams.FilterDescendantsInstances = { host.map.model }
	sightParams.IgnoreWater = true
	sightParams.RespectCanCollide = true

	local grid: Nav.Grid
	local stations: Stations.Stations
	local hordeCtx: Horde.Ctx

	-- Helpers ------------------------------------------------------------------------------------

	local function setAttr(name: string, value: any)
		folder:SetAttribute(name, value)
	end

	local function standing(rec: Record): Soldiers.Soldier?
		local soldier = Soldiers.ofPlayer(rec.player)
		if soldier and Soldiers.isTargetable(soldier) then
			return soldier
		end
		return nil
	end

	local function solo(): boolean
		local n = 0
		for _ in records do
			n += 1
		end
		return n <= 1
	end

	local function playerCount(): number
		local n = 0
		for _ in records do
			n += 1
		end
		return math.max(1, n)
	end

	local function earn(rec: Record, amount: number, reason: string)
		if amount <= 0 then
			return
		end
		if host.now() < doublePayUntil then
			amount *= Points.doublePayMultiplier
		end
		rec.points += amount
		rec.player:SetAttribute("Points", rec.points)
		rec.combatant.score = rec.points
		matchService:SyncEntry(rec.combatant)
		remote:FireClient(rec.player, "Points", amount, reason)
	end

	local function spend(rec: Record, cost: number): boolean
		if rec.points < cost then
			return false
		end
		rec.points -= cost
		rec.player:SetAttribute("Points", rec.points)
		rec.combatant.score = rec.points
		matchService:SyncEntry(rec.combatant)
		remote:FireClient(rec.player, "Points", -cost, "Spent")
		return true
	end

	local function notify(player: Player, title: string, subtitle: string?)
		remote:FireClient(player, "Notice", title, subtitle or "")
	end

	local function announce(title: string, subtitle: string)
		remote:FireAllClients("Announce", title, subtitle)
	end

	local function zoneOf(position: Vector3): string?
		for id, zone in layout.zones do
			if
				position.X >= zone.min.X
				and position.X <= zone.max.X
				and position.Z >= zone.min.Y
				and position.Z <= zone.max.Y
			then
				return id
			end
		end
		return nil
	end

	local function updateLeft()
		setAttr("GiantsLeft", toSpawn + (if bossPending then 1 else 0) + aliveCount)
	end

	local function setPhase(name: string, seconds: number?)
		phase = name
		setAttr("Phase", name)
		phaseEndsAt = if seconds then host.now() + seconds else 0
		setAttr("PhaseEndsAt", phaseEndsAt)
	end

	local function newRecord(player: Player, c: any): Record
		local rec: Record = {
			player = player,
			combatant = c,
			points = Bastion.startingPoints,
			tonics = {},
			kills = 0,
			downs = 0,
			revives = 0,
			selfRevives = Bastion.soloSelfRevives,
			repairEarned = 0,
			hitAt = {},
		}
		records[player] = rec
		c.kills, c.deaths, c.score = 0, 0, rec.points
		matchService:SyncEntry(c)
		player:SetAttribute("Points", rec.points)
		player:SetAttribute("Downed", false)
		player:SetAttribute("RigLocked", not (stations and stations.powered()))
		return rec
	end

	local function clearPlayer(player: Player)
		for _, name in
			{
				"Points",
				"Tonics",
				"Downed",
				"RigLocked",
				"ReloadMult",
				"FireRateMult",
				"SprintMult",
				"SteamMult",
			}
		do
			player:SetAttribute(name, nil)
		end
	end

	-- Spawns (or respawns) a soldier who isn't on the field, near the others.
	local function deploy(rec: Record)
		local player = rec.player
		if downs[player] or standing(rec) or stopped then
			return
		end
		player:SetAttribute("Downed", false)
		player:SetAttribute("RigLocked", not stations.powered())
		task.spawn(function()
			local character = matchService:SpawnPlayer(player)
			if character and records[player] == rec then
				stations.applyTonics(rec)
			end
		end)
	end

	-- Giants ---------------------------------------------------------------------------------------

	local function healthFor(r: number): number
		if r <= 9 then
			return Rounds.baseHealth + Rounds.healthPerRound * (r - 1)
		end
		return (Rounds.baseHealth + Rounds.healthPerRound * 8) * Rounds.healthGrowth ^ (r - 9)
	end

	-- How fast this giant moves (studs per second) and how hard it runs (0 walk, 1 sprint).
	-- Speedwalkers phase in over rounds 3-5, sprinters over rounds 6-8.
	local function pickGait(r: number): (number, number)
		local function share(from: number, all: number): number
			return math.clamp((r - from + 1) / (all - from + 1), 0, 1)
		end
		if rng:NextNumber() < share(Rounds.sprintFrom, Rounds.sprintAll) then
			return Rounds.sprintSpeed, 1
		elseif
			rng:NextNumber() < share(Rounds.speedwalkFrom, Rounds.speedwalkAll) or r >= Rounds.sprintFrom
		then
			return Rounds.speedwalkSpeed, 0.5
		end
		return Rounds.walkSpeed, 0
	end

	local function groundFn(position: Vector3, _hip: number): number
		return Nav.groundY(position + Vector3.new(0, 5, 0), 80, groundParams) or 0
	end

	-- A breach in an open district, favoring districts where soldiers are.
	-- A breach in an open district, strongly favoring the ones closest to a soldier, so the
	-- horde comes in where the players are.
	local function pickBreach(): any?
		local positions: { Vector3 } = {}
		for _, soldier in Soldiers.targets() do
			table.insert(positions, soldier.root.Position)
		end
		local total = 0
		local weights: { number } = {}
		for i, breach in layout.breaches do
			local w = 0
			if stations.unlocked[breach.zone] then
				local nearest = 400
				for _, position in positions do
					nearest = math.min(nearest, (position - breach.inside).Magnitude)
				end
				w = 1 / (1 + nearest / 30) ^ 3
			end
			weights[i] = w
			total += w
		end
		if total <= 0 then
			return nil
		end
		local roll = rng:NextNumber() * total
		for i, breach in layout.breaches do
			roll -= weights[i]
			if roll <= 0 then
				return breach
			end
		end
		return layout.breaches[1]
	end

	local function spawnGiant(kindId: string, role: Horde.Role, breach: any?, health: number, info: HordeInfo)
		local at: CFrame
		if breach then
			local outside = breach.outside :: Vector3
			at = CFrame.lookAt(breach.spawn, Vector3.new(outside.X, breach.spawn.Y, outside.Z))
		else
			at = layout.wardenEntry
		end
		local hitDamage = if info.warden
			then Rounds.wardenHitDamage
			elseif info.boss then Rounds.bossHitDamage
			else Rounds.hitDamage
		local kind = (Combat.ColossusKinds :: any)[kindId]
		local speed, gait = pickGait(round)
		if info.boss or info.warden then
			speed, gait = kind.walkSpeed, if info.boss then 1 else 0
		end
		local giant: Giant = giants:Spawn(kindId, at, layout.bounds.min, layout.bounds.max, {
			health = math.floor(health),
			speedScale = speed / kind.walkSpeed,
			gait = gait,
			hitDamage = hitDamage,
			groundFn = if info.warden then nil else groundFn,
			unclamped = true,
			poseInterval = if info.warden or info.boss then 0 else 1 / 20,
			boss = info.boss or info.warden,
		})
		horde[giant] = info
		aliveCount += 1
		Horde.attach(giant, role, breach, hordeCtx)
		updateLeft()
	end

	local function spawnHordeGiant()
		local breach = pickBreach()
		if not breach then
			return
		end
		local lurcher = round >= Rounds.lurcherFromRound and rng:NextNumber() < Rounds.lurcherShare
		if lurcher then
			spawnGiant(
				"Lurcher",
				"Horde",
				breach,
				roundHealth * Rounds.lurcherHealthMultiplier,
				{ boss = false, warden = false }
			)
		else
			spawnGiant("Gnasher", "Horde", breach, roundHealth, { boss = false, warden = false })
		end
	end

	-- Power-ups -------------------------------------------------------------------------------------

	local function spawnDrop(position: Vector3)
		local order = Bastion.PowerUpOrder
		local id = order[rng:NextInteger(1, #order)]
		local def = PowerUps[id]
		local part: BasePart = Instance.new("Part")
		part.Name = `PowerUp_{id}`;
		(part :: Part).Shape = Enum.PartType.Ball
		part.Size = Vector3.new(2.6, 2.6, 2.6)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Material = Enum.Material.Neon
		part.Color = def.color
		local ground = groundFn(position, 0)
		part.CFrame = CFrame.new(position.X, ground + 3, position.Z)
		local light = Instance.new("PointLight")
		light.Color = def.color
		light.Range = 14
		light.Brightness = 2
		light.Parent = part
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(200, 40)
		gui.StudsOffset = Vector3.new(0, 2.6, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 160
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Antique
		label.TextScaled = true
		label.TextColor3 = def.color
		label.TextStrokeTransparency = 0.3
		label.Text = def.displayName
		label.Parent = gui
		gui.Parent = part
		part.Parent = workspace:FindFirstChild("Effects") or workspace
		TweenService:Create(
			part,
			TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ CFrame = part.CFrame + Vector3.new(0, 1.2, 0) }
		):Play()
		table.insert(drops, { id = id, part = part, expiresAt = host.now() + Bastion.dropLifetime })
	end

	local onKilled: (giant: Giant, rec: Record?, kind: string, zone: string?) -> ()

	local function applyPowerUp(id: string, by: Record)
		local def = PowerUps[id]
		local now = host.now()
		if id == "FullMunitions" then
			for player in records do
				combat:RefillAmmo(player)
			end
		elseif id == "Deathblow" then
			deathblowUntil = now + def.seconds
			setAttr("DeathblowUntil", deathblowUntil)
		elseif id == "DoublePay" then
			doublePayUntil = now + def.seconds
			setAttr("DoublePayUntil", doublePayUntil)
		elseif id == "Firestorm" then
			for giant, info in horde do
				if not info.boss and not info.warden and not giant.dead then
					local result = Colossus.damage(giant, giant.rig.core, 1e7, "Blast")
					if result and result.killed then
						onKilled(giant, nil, "Blast", nil)
					end
				end
			end
			for _, rec in records do
				earn(rec, def.points, "Firestorm")
			end
		elseif id == "MasonsMark" then
			stations.rebuildAll()
			for _, rec in records do
				earn(rec, def.points, "Mason's Mark")
			end
		end
		remote:FireAllClients("PowerUp", id, by.player.DisplayName)
	end

	local function tickDrops()
		local now = host.now()
		for i = #drops, 1, -1 do
			local drop = drops[i]
			local taker: Record? = nil
			for _, rec in records do
				local soldier = standing(rec)
				if soldier and (soldier.root.Position - drop.part.Position).Magnitude < 6 then
					taker = rec
					break
				end
			end
			if taker then
				drop.part:Destroy()
				table.remove(drops, i)
				applyPowerUp(drop.id, taker)
			elseif now >= drop.expiresAt then
				drop.part:Destroy()
				table.remove(drops, i)
			elseif drop.expiresAt - now < 6 then
				-- Blinks before it fades away.
				drop.part.Transparency = if math.floor(now * 6) % 2 == 0 then 0.75 else 0
			end
		end
	end

	-- Kills ------------------------------------------------------------------------------------------

	onKilled = function(giant: Giant, rec: Record?, kind: string, zone: string?)
		local info = horde[giant]
		if not info then
			return
		end
		horde[giant] = nil
		aliveCount -= 1
		if info.warden then
			for _, r in records do
				earn(r, Points.wardenKill, "Warden down")
			end
			announce("The Warden has fallen", if rec then `{rec.player.DisplayName} brought it down` else "")
		elseif info.boss then
			for _, r in records do
				earn(r, Points.bossKill, "Ravager down")
			end
			announce("Ravager down", if rec then `{rec.player.DisplayName} brought it down` else "")
		end
		if rec then
			rec.kills += 1
			rec.combatant.kills += 1
			local amount = if zone == "Core"
				then Points.coreKill
				elseif kind == "Blade" then Points.meleeKill
				else Points.kill
			earn(
				rec,
				amount,
				if zone == "Core" then "Core kill" elseif kind == "Blade" then "Blade kill" else "Kill"
			)
			if
				not info.boss
				and not info.warden
				and dropsThisRound < Rounds.maxDropsPerRound
				and rng:NextNumber() < Rounds.dropChance
			then
				dropsThisRound += 1
				spawnDrop(giant.position)
			end
		end
		updateLeft()
	end

	-- Downs ------------------------------------------------------------------------------------------

	local function removeDown(down: Down)
		downs[down.player] = nil
		if down.prompt then
			down.prompt:Destroy()
		end
	end

	local function revive(down: Down, by: Record?)
		removeDown(down)
		local soldier = down.soldier
		local player = down.player
		if not Soldiers.isAlive(soldier) then
			return
		end
		soldier.lastStand = false
		soldier.character:SetAttribute("Downed", nil)
		player:SetAttribute("Downed", false)
		player:SetAttribute("RigLocked", not stations.powered())
		combat:SetDowned(player, false)
		local humanoid = soldier.humanoid
		humanoid.Health = math.max(humanoid.Health, humanoid.MaxHealth * Bastion.reviveHealthFraction)
		matchService:Protect(soldier.character)
		if by then
			by.revives += 1
			remote:FireAllClients("Revived", player.DisplayName, by.player.DisplayName)
		else
			remote:FireAllClients("Revived", player.DisplayName, "")
		end
	end

	local function bleedOut(down: Down)
		removeDown(down)
		local soldier = down.soldier
		down.player:SetAttribute("Downed", false)
		remote:FireAllClients("BledOut", down.player.DisplayName)
		combat:SetDowned(down.player, false)
		soldier.lastStand = false
		if Soldiers.isAlive(soldier) then
			soldier.humanoid.Health = 0
		end
	end

	local function goDown(soldier: Soldiers.Soldier, rec: Record)
		local player = rec.player
		local now = host.now()
		soldier.lastStand = true
		soldier.humanoid.Health = math.min(soldier.humanoid.Health, Bastion.downedHealth)
		soldier.character:SetAttribute("Downed", true)
		player:SetAttribute("Downed", true)
		player:SetAttribute("RigLocked", true)
		rec.downs += 1
		local hadSecondWind = table.find(rec.tonics, "SecondWind") ~= nil
		table.clear(rec.tonics)
		stations.applyTonics(rec)
		combat:SetDowned(player, true)
		local down: Down = {
			player = player,
			soldier = soldier,
			rec = rec,
			bleedAt = now + Bastion.bleedOutSeconds,
			selfAt = nil,
			prompt = nil,
			holds = {},
		}
		downs[player] = down
		if solo() then
			if hadSecondWind and rec.selfRevives > 0 then
				rec.selfRevives -= 1
				down.selfAt = now + Bastion.soloSelfReviveSeconds
			end
		else
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Revive"
			prompt.ObjectText = player.DisplayName
			prompt.HoldDuration = Bastion.reviveSeconds
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.G
			prompt.GamepadKeyCode = Enum.KeyCode.DPadUp
			prompt:SetAttribute("Revive", true)
			prompt:SetAttribute("Owner", player.UserId)
			prompt.PromptButtonHoldBegan:Connect(function(by: Player)
				down.holds[by] = os.clock()
			end)
			prompt.Triggered:Connect(function(by: Player)
				local reviver = records[by]
				local began = down.holds[by]
				down.holds[by] = nil
				if
					not reviver
					or by == player
					or downs[player] ~= down
					or not standing(reviver)
					or not began
				then
					return
				end
				-- The hold is timed on the client (Second Wind shortens it); check it roughly here.
				local needed = if table.find(reviver.tonics, "SecondWind")
					then Bastion.TonicEffects.secondWindReviveSeconds
					else Bastion.reviveSeconds
				if os.clock() - began < needed - 0.5 then
					return
				end
				revive(down, reviver)
			end)
			prompt.Parent = soldier.root
			down.prompt = prompt
		end
		remote:FireAllClients("Downed", player.DisplayName, down.bleedAt)
	end

	-- A hit that would kill a soldier: last stand instead (players only).
	local function onLethal(soldier: Soldiers.Soldier, _by: any, _weapon: string): boolean
		local player = soldier.combatant.player
		local rec = player and records[player]
		if not rec or phase == "Over" or stopped then
			return false
		end
		if soldier.lastStand then
			return true
		end
		goDown(soldier, rec)
		return true
	end

	local function tickDowns()
		local now = host.now()
		for _, down in downs do
			if not Soldiers.isAlive(down.soldier) then
				removeDown(down)
			elseif down.selfAt and now >= down.selfAt then
				revive(down, nil)
			elseif now >= down.bleedAt then
				bleedOut(down)
			end
		end
	end

	-- Rounds -----------------------------------------------------------------------------------------

	local function gameOver()
		setPhase("Over")
		for giant in horde do
			giant.goal = nil
		end
		remote:FireAllClients("GameOver", round)
		local word = if round == 1 then "round" else "rounds"
		host.endMatch("", "The bastion has fallen", `You held out for {round} {word}`)
	end

	local function startRound()
		round += 1
		local players = playerCount()
		local r = round
		local count = (Rounds.baseCount + Rounds.countPerRound * r + Rounds.countSquared * r * r)
			* (1 + Rounds.extraPlayerCount * (players - 1))
		toSpawn = math.floor(math.min(Rounds.maxCount, count))
		spawned = 0
		roundHealth = healthFor(r)
		spawnInterval = math.max(Rounds.minSpawnInterval, Rounds.spawnInterval * 0.93 ^ (r - 1))
		nextSpawnAt = host.now() + 1
		dropsThisRound = 0
		bossPending = r % Rounds.bossEvery == 0
		bossAfter = math.floor(toSpawn * 0.3)
		local warden = r % Rounds.wardenEvery == 0
		setAttr("Round", r)
		setAttr("BossRound", bossPending or warden)
		host.state:SetAttribute("Headline", `LAST BASTION  ·  ROUND {r}`)
		setPhase("Round")
		for _, rec in records do
			rec.repairEarned = 0
			table.clear(rec.hitAt)
			deploy(rec) -- the fallen come back
		end
		graceUntil = host.now() + GRACE_SECONDS
		if warden then
			local health = Rounds.wardenHealth * (1 + Rounds.wardenHealthPerPlayer * (players - 1))
			spawnGiant("Warden", "Warden", nil, health, { boss = false, warden = true })
		end
		updateLeft()
		remote:FireAllClients("Round", r, bossPending, warden)
	end

	local function endRound()
		setPhase("Break", Bastion.betweenRoundsSeconds)
		remote:FireAllClients("RoundOver", round)
	end

	local function tickSpawns()
		local now = host.now()
		local limit = math.min(
			Rounds.maxAliveCap,
			Rounds.maxAlive + Rounds.maxAlivePerExtraPlayer * (playerCount() - 1)
		)
		if bossPending and spawned >= bossAfter then
			local breach = pickBreach()
			if breach then
				bossPending = false
				local health = roundHealth
					* Rounds.bossHealthMultiplier
					* (1 + Rounds.bossHealthPerPlayer * (playerCount() - 1))
				spawnGiant("Ravager", "Leaper", breach, health, { boss = true, warden = false })
				announce("A Ravager is coming", "It leaps the walls. Stay together!")
			end
		end
		if toSpawn > 0 and aliveCount < limit and now >= nextSpawnAt then
			toSpawn -= 1
			spawned += 1
			nextSpawnAt = now + spawnInterval * rng:NextNumber(0.7, 1.3)
			spawnHordeGiant()
			updateLeft()
		end
		if toSpawn <= 0 and not bossPending and aliveCount <= 0 then
			endRound()
		end
	end

	local function refreshFlow()
		local sources: { number } = {}
		for _, soldier in Soldiers.targets() do
			local node = Nav.nearestOpen(grid, soldier.root.Position, 3)
			if node then
				table.insert(sources, node)
			end
		end
		Nav.flow(grid, sources)
	end

	-- Someone is up, or about to get up on their own (solo Second Wind).
	local function anyoneStanding(): boolean
		for _, rec in records do
			if standing(rec) then
				return true
			end
		end
		for _, down in downs do
			if down.selfAt then
				return true
			end
		end
		return false
	end

	-- The mode -----------------------------------------------------------------------------------------

	local mode: Types.Mode = {
		pve = true,

		setup = function()
			stations = Stations({
				layout = layout,
				combat = combat,
				record = function(player: Player): Record?
					return records[player]
				end,
				canUse = function(player: Player): boolean
					local rec = records[player]
					return rec ~= nil and phase ~= "Over" and host.inBattle() and standing(rec) ~= nil
				end,
				earn = earn,
				spend = spend,
				notify = notify,
				announce = announce,
				solo = solo,
				onUnlocked = function(zone: string)
					remote:FireAllClients("Unlocked", zone, layout.zones[zone].name)
				end,
				onGateOpened = function(gateId: string)
					Nav.openGate(grid, gateId)
					flowAt = 0
				end,
				onPower = function()
					setAttr("Power", true)
					for player, rec in records do
						player:SetAttribute("RigLocked", downs[player] ~= nil or standing(rec) == nil)
					end
				end,
				now = host.now,
			})
			local gateParts: { [string]: { BasePart } } = {}
			for _, gate in layout.gates do
				gateParts[gate.id] = gate.leaves
			end
			grid = Nav.build(layout.navMin, layout.navMax, NAV_SPACING, gateParts, { host.map.model })
			hordeCtx = {
				grid = grid,
				groundParams = groundParams,
				sightParams = sightParams,
				planksUp = stations.planksUp,
				tearPlank = stations.tearPlank,
				now = host.now,
				wallHeight = layout.wallHeight or 46,
				breaches = layout.breaches,
				unlocked = stations.unlocked,
			}
			Soldiers.onLethal = onLethal
			giants.onRemoved = function(giant: Giant)
				if horde[giant] then
					horde[giant] = nil
					aliveCount -= 1
					updateLeft()
				end
			end
			setAttr("Round", 0)
			setAttr("Power", false)
			setAttr("GiantsLeft", 0)
			setAttr("BossRound", false)
			setAttr("DeathblowUntil", 0)
			setAttr("DoublePayUntil", 0)
			setPhase("Pre")
			host.state:SetAttribute("Headline", "LAST BASTION")
		end,

		begin = function()
			for player, c in matchService:Humans() do
				if not records[player] then
					newRecord(player, c)
				end
			end
			for _, rec in records do
				deploy(rec)
			end
			graceUntil = host.now() + GRACE_SECONDS
			setPhase("Pre", Bastion.preRoundSeconds)
			host.event(
				"Phase",
				"Last Bastion",
				"Hold the town. Light the Boiler in the Old Keep to power your Rig."
			)
		end,

		tick = function(_dt: number)
			if phase == "Over" or stopped then
				return
			end
			local now = host.now()
			tickDowns()
			tickDrops()
			if now >= flowAt then
				flowAt = now + FLOW_SECONDS
				refreshFlow()
			end
			if phase == "Pre" or phase == "Break" then
				if now >= phaseEndsAt then
					startRound()
				end
			elseif phase == "Round" then
				tickSpawns()
			end
			if now >= graceUntil and not anyoneStanding() then
				gameOver()
			end
		end,

		stop = function()
			stopped = true
			if Soldiers.onLethal == onLethal then
				Soldiers.onLethal = nil
			end
			giants.onRemoved = nil
			if stations then
				stations.stop()
			end
			for _, down in downs do
				removeDown(down)
			end
			for _, drop in drops do
				drop.part:Destroy()
			end
			table.clear(drops)
			for player in records do
				clearPlayer(player)
			end
			for _, player in Players:GetPlayers() do
				clearPlayer(player)
			end
			folder:Destroy()
		end,

		spawnArea = function(_team: string): Types.SpawnArea?
			-- Next to whoever is still standing, or in the starting square.
			for _, rec in records do
				local soldier = standing(rec)
				if soldier then
					local zone = zoneOf(soldier.root.Position)
					if zone then
						return layout.zones[zone].spawn
					end
				end
			end
			return layout.zones[layout.startZone].spawn
		end,

		activeObjectives = function()
			return {}
		end,

		startingLoadout = function(_player: Player): { string }?
			return table.clone(Bastion.startingLoadout) :: { string }
		end,

		maxHealth = function(player: Player): number
			return stations.maxHealth(player)
		end,

		giantDamage = function(attacker: any?, giant: any, base: number, kind: string): number
			local info = horde[giant]
			if not info then
				return base
			end
			if kind == "Bullet" then
				base *= Bastion.bulletScale
			end
			local rec = attacker and attacker.player and records[attacker.player]
			if rec and table.find(rec.tonics, "Hammerfall") then
				base *= Bastion.TonicEffects.hammerfallDamage
			end
			if host.now() < deathblowUntil and not info.boss and not info.warden then
				return 1e7
			end
			return base
		end,

		onGiantHit = function(attacker: any?, result: any, giant: any, kind: string)
			if not horde[giant] then
				return
			end
			local rec = attacker and attacker.player and records[attacker.player]
			if result.killed then
				onKilled(giant, rec, kind, result.zone)
			elseif rec then
				local now = os.clock()
				if now - (rec.hitAt[giant] or 0) >= 0.12 then
					rec.hitAt[giant] = now
					earn(rec, Points.hit, "Hit")
				end
			end
		end,

		playerAdded = function(player: Player, c: any)
			local rec = newRecord(player, c)
			if host.inBattle() and phase ~= "Over" then
				deploy(rec)
			end
		end,

		playerRemoving = function(player: Player)
			local down = downs[player]
			if down then
				removeDown(down)
			end
			records[player] = nil
		end,
	}
	return mode
end
