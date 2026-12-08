--!strict
-- MatchService: runs Breakthrough matches. Two teams (the Iron Dominion attack, the Brass
-- Concord defend), class choice, deploying and respawning, the three objective phases and the
-- clock, Battle Points for kills, assists, objectives and Colossus hits, the kill feed, and
-- the results screen before the next match.
--
-- Clients read the match from attributes on ReplicatedStorage.MatchState (see the bottom of
-- this file for the layout) and get one-off moments through the KillFeed, MatchEvent and
-- BattlePointsChanged remotes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")

local BattlePoints = require(ReplicatedStorage.Shared.Config.BattlePoints)
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Frontline = require(script.Parent.Parent.World.Frontline)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)

type Combatant = Soldiers.Combatant
type MatchStateName = "Intermission" | "Battle" | "Ended"

type ObjectiveState = {
	def: Frontline.Objective,
	phase: number,
	progress: number, -- 0 to 1, the attackers' progress
	done: boolean,
	entry: Configuration,
}

local Tuning = Match.Breakthrough
local TICK = 0.1

local MatchService = {}

local services: { [string]: any }
local layout: Frontline.Layout
local stateFolder: Folder
local rosterFolder: Folder
local objectivesFolder: Folder
local teamObjects: { [string]: Team } = {}
local combatants: { [Player]: Combatant } = {}
local allCombatants: { [Combatant]: boolean } = {}
local objectives: { ObjectiveState } = {}
local rng = Random.new()

local state: MatchStateName = "Intermission"
local phase = 1
local endsAt = 0 -- server time (workspace:GetServerTimeNow) when the attackers' clock runs out
local overtime = false
local healBank: { [Combatant]: number } = {} -- HP healed toward the next HealPer50 award

local remotes: { [string]: RemoteEvent } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function ledger(): any
	return services.StreakService.ledger
end

local function weaponName(id: string): string
	local weapon = (Combat.Weapons :: any)[id]
	if weapon then
		return weapon.displayName
	end
	return if id == "Colossus" then "Colossus" else ""
end

-- Combatants -------------------------------------------------------------------------------

local function syncEntry(c: Combatant)
	c.entry:SetAttribute("Name", c.name)
	c.entry:SetAttribute("Team", c.team)
	c.entry:SetAttribute("Class", c.class)
	c.entry:SetAttribute("Kills", c.kills)
	c.entry:SetAttribute("Deaths", c.deaths)
	c.entry:SetAttribute("Score", c.score)
end

function MatchService:CreateCombatant(
	name: string,
	team: string,
	class: string,
	player: Player?,
	bot: any?
): Combatant
	local entry = Instance.new("Configuration")
	entry.Name = if player then `Player_{player.UserId}` else `Bot_{name}`
	entry:SetAttribute("IsBot", player == nil)
	entry:SetAttribute("UserId", if player then player.UserId else 0)
	local c: Combatant = {
		name = name,
		team = team,
		class = class,
		player = player,
		bot = bot,
		entry = entry,
		kills = 0,
		deaths = 0,
		score = 0,
	}
	syncEntry(c)
	entry.Parent = rosterFolder
	allCombatants[c] = true
	return c
end

function MatchService:RemoveCombatant(c: Combatant)
	allCombatants[c] = nil
	healBank[c] = nil
	ledger().points[c] = nil
	c.entry:Destroy()
end

function MatchService:CountHumans(team: string): number
	local count = 0
	for _, c in combatants do
		if c.team == team then
			count += 1
		end
	end
	return count
end

function MatchService:GetState(): MatchStateName
	return state
end

-- The objectives the attackers are working on right now (for bots).
function MatchService:ActiveObjectives(): { { id: string, position: Vector3, progress: number } }
	local list = {}
	for _, o in objectives do
		if o.phase == phase and not o.done then
			table.insert(list, { id = o.def.id, position = o.def.position, progress = o.progress })
		end
	end
	return list
end

-- Battle Points ----------------------------------------------------------------------------

local function award(c: Combatant?, reason: string)
	if not c or not allCombatants[c] then
		return
	end
	local balance = services.StreakService.award(ledger(), c, reason)
	local amount = (BattlePoints.Rewards :: any)[reason] :: number
	c.score += amount
	syncEntry(c)
	local player = c.player
	if player then
		player:SetAttribute("BattlePoints", balance)
		remotes.BattlePointsChanged:FireClient(player, amount, reason, balance)
	end
end

local function setBalance(c: Combatant, balance: number)
	local player = c.player
	if player then
		player:SetAttribute("BattlePoints", balance)
	end
end

-- Called by CombatService after any hit on a Colossus.
function MatchService:OnGiantHit(attacker: Combatant?, result: any)
	if state ~= "Battle" or not attacker then
		return
	end
	if result.coreShiftedTo then
		award(attacker, "BoilerCoreBreak")
	end
	if result.killed then
		award(attacker, "BigTargetKill")
		remotes.KillFeed:FireAllClients(attacker.name, attacker.team, "the Colossus", "", "")
	end
end

-- Spawning ---------------------------------------------------------------------------------

function MatchService:SpawnPoint(team: string): CFrame
	local spawns = layout.phases[phase].spawns
	return Frontline.spawnPoint(spawns[team], rng)
end

function MatchService:Protect(character: Model)
	local field = Instance.new("ForceField")
	field.Visible = true
	field.Parent = character
	task.delay(Match.spawnProtectionSeconds, function()
		field:Destroy()
	end)
end

local function spawnPlayer(player: Player)
	local c = combatants[player]
	if not c or state ~= "Battle" then
		return
	end
	player:SetAttribute("Class", c.class)
	player:SetAttribute("Faction", c.team)
	player:SetAttribute("Deployed", true)
	local ok, err = pcall(function()
		local loader = player :: any
		if loader.LoadCharacterAsync then
			loader:LoadCharacterAsync()
		else
			loader:LoadCharacter()
		end
	end)
	if not ok then
		warn(`[Nexus9] Could not spawn {player.Name}: {err}`)
		player:SetAttribute("Deployed", false)
		return
	end
	local character = player.Character
	if not character or not combatants[player] then
		return
	end
	character:PivotTo(MatchService:SpawnPoint(c.team))
	MatchService:Protect(character)
	Soldiers.register(c, character)
end

local function onChooseClass(player: Player, classId: any)
	local c = combatants[player]
	if not c or typeof(classId) ~= "string" or not (Classes.ById :: any)[classId] then
		return
	end
	c.class = classId
	player:SetAttribute("ChosenClass", classId)
	syncEntry(c)
end

local function onDeploy(player: Player)
	if state ~= "Battle" or player:GetAttribute("Deployed") then
		return
	end
	local readyAt = (player:GetAttribute("DeployReadyAt") :: number?) or 0
	if now() + 0.25 < readyAt then
		return
	end
	spawnPlayer(player)
end

-- Kills ------------------------------------------------------------------------------------

local function nearActiveObjective(position: Vector3): boolean
	for _, o in objectives do
		if o.phase == phase and not o.done then
			local offset = position - o.def.position
			if Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.defendRadius then
				return true
			end
		end
	end
	return false
end

local function onDown(info: Soldiers.DownInfo)
	local victim = info.soldier.combatant
	if not allCombatants[victim] then
		return
	end
	victim.deaths += 1
	syncEntry(victim)
	setBalance(victim, services.StreakService.onDeath(ledger(), victim))

	local killer = info.killer
	if state == "Battle" then
		if killer and allCombatants[killer] then
			killer.kills += 1
			award(killer, "Elimination")
			if
				killer.team == Match.Defenders
				and victim.team == Match.Attackers
				and nearActiveObjective(info.position)
			then
				award(killer, "ObjectiveDefend")
			end
		end
		for _, helper in info.assists do
			if helper.team ~= victim.team then
				award(helper, "Assist")
			end
		end
	end
	remotes.KillFeed:FireAllClients(
		if killer then killer.name else "",
		if killer then killer.team else "",
		victim.name,
		victim.team,
		weaponName(info.weapon)
	)

	local player = victim.player
	if player then
		player:SetAttribute("Deployed", false)
		player:SetAttribute("DeployReadyAt", now() + Match.respawnSeconds)
		player:SetAttribute("KilledBy", if killer then killer.name else "")
		-- Clear the fallen body after a moment, unless they already redeployed.
		local body = info.soldier.character
		task.delay(4, function()
			if player.Character == body and not player:GetAttribute("Deployed") then
				body:Destroy()
			end
		end)
	elseif victim.bot then
		services.BotService:OnDown(victim)
	end
end

-- Objectives -------------------------------------------------------------------------------

local function phaseObjectives(index: number): { ObjectiveState }
	local list = {}
	for _, o in objectives do
		if o.phase == index then
			table.insert(list, o)
		end
	end
	return list
end

local function paint(o: ObjectiveState, attackers: number, defenders: number)
	local ring = o.def.ring
	local pennant = o.def.pennant
	local active = o.phase == phase and not o.done and state == "Battle"
	local status = if o.done
		then "Done"
		elseif not active then "Locked"
		elseif attackers > 0 and defenders > 0 then "Contested"
		elseif attackers > 0 then "Attacking"
		elseif o.progress > 0 and defenders > 0 then "Recovering"
		else "Held"
	o.entry:SetAttribute("Status", status)
	o.entry:SetAttribute("Progress", o.progress)
	o.entry:SetAttribute("AttackersIn", attackers)
	o.entry:SetAttribute("DefendersIn", defenders)
	ring.Transparency = if active then 0.78 else 1
	ring.Color = if status == "Contested"
		then Palette.Parchment
		elseif status == "Attacking" then Palette.Dominion
		else Palette.Concord
	pennant.Color = Palette.Concord:Lerp(Palette.Dominion, o.progress)
end

local function inZone(o: ObjectiveState, soldier: Soldiers.Soldier): boolean
	local offset = soldier.root.Position - o.def.position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.captureRadius
		and math.abs(offset.Y) <= Tuning.captureHeight
end

local function setClock(seconds: number)
	endsAt = now() + seconds
	stateFolder:SetAttribute("EndsAt", endsAt)
end

local endMatch: (winner: string) -> ()

local function startPhase(index: number)
	phase = index
	local def = layout.phases[index]
	stateFolder:SetAttribute("Phase", index)
	stateFolder:SetAttribute("PhaseName", def.name)
	stateFolder:SetAttribute("PhaseVerb", def.verb)
	for _, o in objectives do
		paint(o, 0, 0)
	end
end

local function completeObjective(o: ObjectiveState, inside: { Soldiers.Soldier })
	o.done = true
	o.progress = 1
	for _, soldier in inside do
		if soldier.combatant.team == Match.Attackers then
			award(soldier.combatant, "ObjectiveCapture")
		end
	end
	paint(o, 0, 0)
	local remaining = 0
	for _, other in phaseObjectives(phase) do
		if not other.done then
			remaining += 1
		end
	end
	if remaining > 0 then
		remotes.MatchEvent:FireAllClients(
			"Objective",
			`{o.def.name} has fallen`,
			`{remaining} left in this phase`
		)
		return
	end
	if phase >= #layout.phases then
		endMatch(Match.Attackers)
		return
	end
	overtime = false
	stateFolder:SetAttribute("Overtime", false)
	local bonus = Tuning.bonusSecondsPerPhase
	setClock(math.max(0, endsAt - now()) + bonus)
	startPhase(phase + 1)
	local nextDef = layout.phases[phase]
	remotes.MatchEvent:FireAllClients(
		"Phase",
		`Phase {phase}: {nextDef.name}`,
		`+{bonus // 60}:{string.format("%02d", bonus % 60)} on the clock. Spawns move up`
	)
end

local function tickObjectives(dt: number)
	local captureSeconds = Tuning.phaseCaptureSeconds[phase] or 25
	local anyAttackerProgress = false
	for _, o in phaseObjectives(phase) do
		if o.done then
			continue
		end
		local inside: { Soldiers.Soldier } = {}
		local attackers, defenders = 0, 0
		for _, soldier in Soldiers.alive() do
			if inZone(o, soldier) then
				table.insert(inside, soldier)
				if soldier.combatant.team == Match.Attackers then
					attackers += 1
				else
					defenders += 1
				end
			end
		end
		if attackers > 0 and defenders == 0 then
			local speed = math.min(1 + (attackers - 1) * Tuning.extraAttackerSpeed, Tuning.maxSpeedMultiplier)
			o.progress = math.min(1, o.progress + dt / captureSeconds * speed)
		elseif attackers == 0 and defenders > 0 then
			o.progress = math.max(0, o.progress - dt / captureSeconds * Tuning.defenderDrainMultiplier)
		end
		if attackers > 0 and o.progress > 0 then
			anyAttackerProgress = true
		end
		paint(o, attackers, defenders)
		if o.progress >= 1 then
			completeObjective(o, inside)
			if state ~= "Battle" then
				return
			end
		end
	end

	-- The clock: when it runs out the defenders win, unless attackers are still on a point
	-- they have started, which gives overtime until they are cleared off it.
	if now() >= endsAt then
		if anyAttackerProgress then
			if not overtime then
				overtime = true
				stateFolder:SetAttribute("Overtime", true)
				remotes.MatchEvent:FireAllClients(
					"Overtime",
					"Overtime",
					"Clear the attackers off the objective!"
				)
			end
		else
			endMatch(Match.Defenders)
		end
	end
end

-- Field Officers heal teammates around them; every 50 HP healed is worth Battle Points.
local function tickOfficers(dt: number)
	local aura = Match.officerAura
	for _, officer in Soldiers.alive() do
		if officer.combatant.class ~= "FieldOfficer" then
			continue
		end
		for _, ally in Soldiers.alive(officer.combatant.team) do
			if ally == officer then
				continue
			end
			local humanoid = ally.humanoid
			if
				humanoid.Health < humanoid.MaxHealth
				and (ally.root.Position - officer.root.Position).Magnitude <= aura.radius
			then
				local amount = math.min(aura.healPerSecond * dt, humanoid.MaxHealth - humanoid.Health)
				humanoid.Health += amount
				local banked = (healBank[officer.combatant] or 0) + amount
				while banked >= 50 do
					banked -= 50
					award(officer.combatant, "HealPer50")
				end
				healBank[officer.combatant] = banked
			end
		end
	end
end

-- Match flow -------------------------------------------------------------------------------

local function setState(newState: MatchStateName)
	state = newState
	stateFolder:SetAttribute("State", newState)
end

local function clearField()
	for player in combatants do
		player:SetAttribute("Deployed", false)
		player:SetAttribute("DeployReadyAt", 0)
		if player.Character then
			player.Character:Destroy()
			player.Character = nil
		end
	end
	services.BotService:Clear()
	services.GiantService:SetWild(false)
end

local function resetObjectives()
	for _, o in objectives do
		o.progress = 0
		o.done = false
	end
end

local function resetStats()
	services.StreakService.ledger = services.StreakService.newLedger()
	table.clear(healBank)
	for c in allCombatants do
		c.kills, c.deaths, c.score = 0, 0, 0
		syncEntry(c)
		setBalance(c, 0)
	end
end

endMatch = function(winner: string)
	if state ~= "Battle" then
		return
	end
	setState("Ended")
	overtime = false
	stateFolder:SetAttribute("Overtime", false)
	stateFolder:SetAttribute("Winner", winner)
	stateFolder:SetAttribute("EndsAt", now() + Match.postMatchSeconds)
	local faction = (Match.Factions :: any)[winner]
	local how = if winner == Match.Attackers then "broke through to the Grand Boiler" else "held Nexus 9"
	remotes.MatchEvent:FireAllClients("End", `{faction.displayName} win`, `The {faction.shortName} {how}`)
	services.GiantService:SetWild(false)
	task.delay(Match.postMatchSeconds, function()
		clearField()
		MatchService:BeginIntermission()
	end)
end

function MatchService:BeginIntermission()
	resetObjectives()
	resetStats()
	startPhase(1)
	setState("Intermission")
	stateFolder:SetAttribute("Winner", "")
	stateFolder:SetAttribute("EndsAt", now() + Match.preMatchSeconds)
	task.delay(Match.preMatchSeconds, function()
		MatchService:BeginBattle()
	end)
end

function MatchService:BeginBattle()
	if state ~= "Intermission" then
		return
	end
	setState("Battle")
	startPhase(1)
	setClock(Tuning.startSeconds)
	services.GiantService:SetWild(true, Match.WildColossus.firstAfterSeconds)
	services.BotService:Reconcile()
	local def = layout.phases[1]
	remotes.MatchEvent:FireAllClients(
		"Phase",
		`Phase 1: {def.name}`,
		"Breakthrough. The Dominion attack, the Concord defend"
	)
	for player in combatants do
		task.spawn(spawnPlayer, player)
	end
end

-- Players ----------------------------------------------------------------------------------

local function pickTeam(): string
	local attackers = MatchService:CountHumans(Match.Attackers)
	local defenders = MatchService:CountHumans(Match.Defenders)
	if attackers == defenders then
		return if rng:NextNumber() < 0.5 then Match.Attackers else Match.Defenders
	end
	return if attackers < defenders then Match.Attackers else Match.Defenders
end

local function onPlayerAdded(player: Player)
	local team = pickTeam()
	local c = MatchService:CreateCombatant(player.DisplayName, team, Classes.Default, player, nil)
	combatants[player] = c
	player.Team = teamObjects[team]
	player:SetAttribute("Faction", team)
	player:SetAttribute("Class", c.class)
	player:SetAttribute("ChosenClass", c.class)
	player:SetAttribute("BattlePoints", 0)
	player:SetAttribute("Deployed", false)
	player:SetAttribute("DeployReadyAt", 0)
	if state == "Battle" then
		services.BotService:Reconcile()
	end
end

local function onPlayerRemoving(player: Player)
	local c = combatants[player]
	combatants[player] = nil
	if c then
		MatchService:RemoveCombatant(c)
	end
	if state == "Battle" then
		task.defer(function()
			services.BotService:Reconcile()
		end)
	end
end

-- Setup ------------------------------------------------------------------------------------

function MatchService:Init(all: { [string]: any })
	services = all
	Players.CharacterAutoLoads = false

	for _, id in { Match.Defenders, Match.Attackers } do
		local faction = (Match.Factions :: any)[id]
		local team = Instance.new("Team")
		team.Name = faction.displayName
		team.TeamColor = BrickColor.new(faction.teamColor :: any)
		team.AutoAssignable = false
		team:SetAttribute("Faction", id)
		team.Parent = Teams
		teamObjects[id] = team
	end

	-- ReplicatedStorage.MatchState
	--   attributes: State, Phase, PhaseName, PhaseVerb, EndsAt, Overtime, Winner,
	--               Attackers, Defenders, PhaseCount
	--   Objectives/<id>: Name, Phase, Position, Progress, Status, AttackersIn, DefendersIn
	--   Roster/<entry>: Name, Team, Class, Kills, Deaths, Score, IsBot, UserId
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "MatchState"
	stateFolder:SetAttribute("Attackers", Match.Attackers)
	stateFolder:SetAttribute("Defenders", Match.Defenders)
	rosterFolder = Instance.new("Folder")
	rosterFolder.Name = "Roster"
	rosterFolder.Parent = stateFolder
	objectivesFolder = Instance.new("Folder")
	objectivesFolder.Name = "Objectives"
	objectivesFolder.Parent = stateFolder
	stateFolder.Parent = ReplicatedStorage

	for _, name in { "BattlePointsChanged", "KillFeed", "MatchEvent" } do
		remotes[name] = Net.event(name)
	end
	Soldiers.onDown = onDown
end

function MatchService:Start()
	layout = services.WorldService.frontline
	stateFolder:SetAttribute("PhaseCount", #layout.phases)
	for index, phaseDef in layout.phases do
		for _, def in phaseDef.objectives do
			local entry = Instance.new("Configuration")
			entry.Name = def.id
			entry:SetAttribute("Name", def.name)
			entry:SetAttribute("Phase", index)
			entry:SetAttribute("Position", def.position)
			entry.Parent = objectivesFolder
			table.insert(objectives, { def = def, phase = index, progress = 0, done = false, entry = entry })
		end
	end

	Net.event("ChooseClass").OnServerEvent:Connect(onChooseClass)
	Net.event("Deploy").OnServerEvent:Connect(onDeploy)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		if player.Character then
			player.Character:Destroy()
		end
		onPlayerAdded(player)
	end

	self:BeginIntermission()

	local acc = 0
	local officerAcc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if state ~= "Battle" then
			return
		end
		acc += dt
		officerAcc += dt
		if acc >= TICK then
			tickObjectives(acc)
			acc = 0
		end
		if officerAcc >= 0.5 then
			tickOfficers(officerAcc)
			officerAcc = 0
		end
	end)
end

return MatchService
