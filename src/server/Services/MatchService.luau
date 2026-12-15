--!strict
-- MatchService: the match host. It runs the loop every mode shares and hands the rules to the
-- current mode (src/server/Modes):
--   Vote -> Intermission -> Battle -> Ended -> Vote ...
--   Vote: players pick the next mode and map from a few choices (closes early once everyone
--     has voted). Then the map is built and teams are set.
--   Intermission: a short countdown on the deploy screen (pick a class).
--   Battle: the mode runs (objectives, scores, waves). Kills, assists, Battle Points, the kill
--     feed, deploying and respawning are handled here for every PvP mode.
--   Ended: the result, then the next vote.
--
-- Clients read the match from attributes on ReplicatedStorage.MatchState (layout at the bottom
-- of this file) and get one-off moments through the KillFeed, MatchEvent and
-- BattlePointsChanged remotes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Teams = game:GetService("Teams")

local BattlePoints = require(ReplicatedStorage.Shared.Config.BattlePoints)
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Match = require(ReplicatedStorage.Shared.Config.Match)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)
local Net = require(ReplicatedStorage.Shared.Net)
local Frontline = require(script.Parent.Parent.World.Frontline)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local ModeTypes = require(script.Parent.Parent.Modes.Types)

type Combatant = Soldiers.Combatant
type MatchStateName = "Vote" | "Intermission" | "Battle" | "Ended"
type Mode = ModeTypes.Mode

local TICK = 0.1
local ENDED_SECONDS = 7 -- the result on its own before the vote opens

local MatchService = {}

local services: { [string]: any }
local stateFolder: Folder
local rosterFolder: Folder
local objectivesFolder: Folder
local voteFolder: Folder
local teamObjects: { [string]: Team } = {}
local combatants: { [Player]: Combatant } = {}
local allCombatants: { [Combatant]: boolean } = {}
local rng = Random.new()

local state: MatchStateName = "Vote"
local mode: Mode? = nil
local modeId = ""
local mapId = ""
local endsAt = 0 -- server time (workspace:GetServerTimeNow) when the clock runs out
local healBank: { [Combatant]: number } = {} -- HP healed toward the next HealPer50 award
local votes: { [Player]: number } = {}
local voteChoices: { { mode: string, map: string } } = {}
local lastChoice: { mode: string, map: string }? = nil
local matchToken = 0 -- bumps every match, so delayed callbacks from an old match do nothing
local freshLoad = false -- the loaded map hasn't been played yet (the vote can reuse it)

local remotes: { [string]: RemoteEvent } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function ledger(): any
	return services.StreakService.ledger
end

local function modeDef(id: string): any
	return (Modes.Modes :: any)[id]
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

function MatchService:SyncEntry(c: Combatant)
	syncEntry(c)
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

function MatchService:Combatant(player: Player): Combatant?
	return combatants[player]
end

function MatchService:Humans(): { [Player]: Combatant }
	return combatants
end

-- True when bots should fight for this mode (PvP modes only).
function MatchService:WantsBots(): boolean
	return mode ~= nil and not mode.pve and state == "Battle"
end

-- Whether `team` plays the attacker's role (bots push objectives instead of holding them).
-- Symmetric modes attack with both teams.
function MatchService:IsAttacking(team: string): boolean
	local m = mode
	if m and m.isAttacking then
		return m.isAttacking(team)
	end
	return team == Match.Attackers
end

-- The objectives bots should go for right now.
function MatchService:ActiveObjectives(): { { id: string, position: Vector3, progress: number } }
	local m = mode
	if m and state == "Battle" then
		return m.activeObjectives()
	end
	return {}
end

-- Hooks CombatService asks about (Last Bastion overrides them) ---------------------------------

function MatchService:StartingLoadout(player: Player): { string }?
	local m = mode
	return if m and m.startingLoadout then m.startingLoadout(player) else nil
end

function MatchService:MaxHealthFor(player: Player): number
	local m = mode
	return if m and m.maxHealth then m.maxHealth(player) else Combat.Soldier.maxHealth
end

function MatchService:LimitedAmmo(): boolean
	local m = mode
	return m ~= nil and m.pve == true
end

function MatchService:GiantDamage(attacker: Combatant?, giant: any, base: number, kind: string): number
	local m = mode
	return if m and m.giantDamage then m.giantDamage(attacker, giant, base, kind) else base
end

-- Battle Points ----------------------------------------------------------------------------

local function award(c: Combatant?, reason: string)
	if not c or not allCombatants[c] or (mode and mode.pve) then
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
function MatchService:OnGiantHit(attacker: Combatant?, result: any, giant: any, kind: string)
	if state ~= "Battle" then
		return
	end
	local m = mode
	if m and m.onGiantHit then
		m.onGiantHit(attacker, result, giant, kind)
		return
	end
	if not attacker then
		return
	end
	if result.coreShiftedTo then
		award(attacker, "BoilerCoreBreak")
	end
	if result.killed then
		award(attacker, "BigTargetKill")
		remotes.KillFeed:FireAllClients(attacker.name, attacker.team, `a {result.name or "Colossus"}`, "", "")
	end
end

-- Spawning ---------------------------------------------------------------------------------

function MatchService:SpawnPoint(team: string): CFrame
	local m = mode
	local spawnArea = if m then m.spawnArea(team) else nil
	if not spawnArea then
		return CFrame.new(0, 10, 0)
	end
	return Frontline.spawnPoint(spawnArea, rng)
end

function MatchService:Protect(character: Model)
	local field = Instance.new("ForceField")
	field.Visible = true
	field.Parent = character
	task.delay(Match.spawnProtectionSeconds, function()
		field:Destroy()
	end)
end

-- Spawns a player's soldier at `at` (or a spawn point for their team). Returns the character.
function MatchService:SpawnPlayer(player: Player, at: CFrame?): Model?
	local c = combatants[player]
	if not c or state ~= "Battle" then
		return nil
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
		return nil
	end
	local character = player.Character
	if not character or not combatants[player] then
		return nil
	end
	character:PivotTo(at or self:SpawnPoint(c.team))
	self:Protect(character)
	Soldiers.register(c, character)
	return character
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
	if state ~= "Battle" or player:GetAttribute("Deployed") or (mode and mode.pve) then
		return
	end
	local readyAt = (player:GetAttribute("DeployReadyAt") :: number?) or 0
	if now() + 0.25 < readyAt then
		return
	end
	MatchService:SpawnPlayer(player)
end

-- Kills ------------------------------------------------------------------------------------

local function onDown(info: Soldiers.DownInfo)
	local victim = info.soldier.combatant
	if not allCombatants[victim] then
		return
	end
	victim.deaths += 1
	syncEntry(victim)
	setBalance(victim, services.StreakService.onDeath(ledger(), victim))

	local killer = info.killer
	local m = mode
	if state == "Battle" then
		if killer and allCombatants[killer] then
			killer.kills += 1
			award(killer, "Elimination")
			if m and m.defendBonus and m.defendBonus(killer, victim, info.position) then
				award(killer, "ObjectiveDefend")
			end
		end
		for _, helper in info.assists do
			if helper.team ~= victim.team then
				award(helper, "Assist")
			end
		end
		if m and m.onKill then
			m.onKill(killer, victim, info)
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

-- The host each mode gets -----------------------------------------------------------------

local function setState(newState: MatchStateName)
	state = newState
	stateFolder:SetAttribute("State", newState)
end

local function setClock(seconds: number)
	endsAt = now() + seconds
	stateFolder:SetAttribute("EndsAt", endsAt)
end

local endMatch: (winner: string, title: string?, subtitle: string?) -> ()

local host: ModeTypes.Host = {
	services = (nil :: any) :: { [string]: any },
	state = (nil :: any) :: Folder,
	objectives = (nil :: any) :: Folder,
	map = nil :: any,
	award = function(c: Combatant?, reason: string)
		award(c, reason)
	end,
	setClock = setClock,
	clockLeft = function(): number
		return endsAt - now()
	end,
	endMatch = function(winner: string, title: string?, subtitle: string?)
		endMatch(winner, title, subtitle)
	end,
	event = function(kind: string, title: string, subtitle: string)
		remotes.MatchEvent:FireAllClients(kind, title, subtitle)
	end,
	inBattle = function(): boolean
		return state == "Battle"
	end,
	now = now,
}

-- Match flow -------------------------------------------------------------------------------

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
	services.GiantService:ClearAll()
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

local beginVote: () -> ()

endMatch = function(winner: string, title: string?, subtitle: string?)
	if state ~= "Battle" then
		return
	end
	setState("Ended")
	stateFolder:SetAttribute("Overtime", false)
	stateFolder:SetAttribute("Winner", winner)
	stateFolder:SetAttribute("ResultTitle", title or "")
	stateFolder:SetAttribute("ResultSubtitle", subtitle or "")
	stateFolder:SetAttribute("EndsAt", now() + ENDED_SECONDS)
	local faction = (Match.Factions :: any)[winner]
	remotes.MatchEvent:FireAllClients(
		"End",
		title or (if faction then `{faction.displayName} win` else "Draw"),
		subtitle or ""
	)
	services.GiantService:SetWild(false)
	local m = mode
	if m and m.stop then
		m.stop()
	end
	local token = matchToken
	task.delay(ENDED_SECONDS, function()
		if matchToken == token then
			beginVote()
		end
	end)
end

-- Puts every player on a team for the new mode: everyone together for Last Bastion,
-- otherwise alternating to keep the teams even.
local function assignTeams()
	local pve = mode ~= nil and mode.pve == true
	local list = {}
	for player in combatants do
		table.insert(list, player)
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	local flip = rng:NextNumber() < 0.5
	for i, player in list do
		local c = combatants[player]
		local team = if pve
			then Match.Defenders
			elseif (i % 2 == 0) ~= flip then Match.Attackers
			else Match.Defenders
		c.team = team
		player.Team = teamObjects[team]
		player:SetAttribute("Faction", team)
		syncEntry(c)
	end
end

local function loadMatch(newMode: string, newMap: string)
	matchToken += 1
	clearField()
	local m = mode
	if m and m.stop then
		m.stop()
	end
	mode = nil
	objectivesFolder:ClearAllChildren()
	for _, name in
		{
			"Phase",
			"PhaseName",
			"PhaseVerb",
			"PhaseCount",
			"Headline",
			"ScoreTarget",
			"Winner",
			"ResultTitle",
			"ResultSubtitle",
		}
	do
		stateFolder:SetAttribute(name, nil)
	end
	for faction in Match.Factions do
		stateFolder:SetAttribute(`Score_{faction}`, nil)
	end
	stateFolder:SetAttribute("Overtime", false)

	modeId, mapId = newMode, newMap
	local map = services.WorldService:Load(newMap, newMode)
	host.map = map
	local def = modeDef(newMode)
	local mapDef = (Modes.Maps :: any)[newMap]
	stateFolder:SetAttribute("Mode", newMode)
	stateFolder:SetAttribute("ModeName", def.displayName)
	stateFolder:SetAttribute("MapName", if mapDef then mapDef.displayName else newMap)
	stateFolder:SetAttribute("Symmetric", def.symmetric == true)
	stateFolder:SetAttribute("Pve", def.pve == true)
	stateFolder:SetAttribute("OverviewCenter", map.overview.center)
	stateFolder:SetAttribute("OverviewRadius", map.overview.radius)
	stateFolder:SetAttribute("OverviewHeight", map.overview.height)

	local factory = require(script.Parent.Parent.Modes:FindFirstChild(newMode) :: ModuleScript) :: any
	mode = factory(host)
	assignTeams()
	resetStats()
	local current = mode :: Mode
	if current.setup then
		current.setup()
	end
	freshLoad = true
end

function MatchService:BeginIntermission()
	setState("Intermission")
	stateFolder:SetAttribute("Winner", "")
	stateFolder:SetAttribute("EndsAt", now() + Match.preMatchSeconds)
	local token = matchToken
	task.delay(Match.preMatchSeconds, function()
		if matchToken == token then
			MatchService:BeginBattle()
		end
	end)
end

function MatchService:BeginBattle()
	local m = mode
	if state ~= "Intermission" or not m then
		return
	end
	setState("Battle")
	freshLoad = false
	m.begin()
	if not m.pve then
		services.GiantService:SetWild(true, 0)
		services.BotService:Reconcile()
		for player in combatants do
			task.spawn(function()
				MatchService:SpawnPlayer(player)
			end)
		end
	end
end

-- The vote -----------------------------------------------------------------------------------

local function pickChoices(): { { mode: string, map: string } }
	local pvp: { { mode: string, map: string } } = {}
	local pve: { { mode: string, map: string } } = {}
	for _, id in Modes.Order do
		local def = modeDef(id)
		for _, map in def.maps do
			local choice = { mode = id, map = map }
			table.insert(if def.pve then pve else pvp, choice)
		end
	end
	-- Shuffle, then take PvP choices that differ from the last match, plus one Last Bastion.
	for i = #pvp, 2, -1 do
		local j = rng:NextInteger(1, i)
		pvp[i], pvp[j] = pvp[j], pvp[i]
	end
	local list = {}
	local seenModes: { [string]: boolean } = {}
	local wanted = Modes.voteChoices - (if #pve > 0 then 1 else 0)
	for pass = 1, 2 do
		for _, choice in pvp do
			if #list >= wanted then
				break
			end
			local repeatOfLast = lastChoice ~= nil
				and lastChoice.mode == choice.mode
				and lastChoice.map == choice.map
			if table.find(list, choice) or repeatOfLast then
				continue
			end
			-- First pass: one choice per mode, so the vote offers variety.
			if pass == 1 and seenModes[choice.mode] then
				continue
			end
			seenModes[choice.mode] = true
			table.insert(list, choice)
		end
	end
	if #pve > 0 then
		table.insert(list, pve[rng:NextInteger(1, #pve)])
	end
	return list
end

local function tally(): { number }
	local counts = {}
	for i = 1, #voteChoices do
		counts[i] = 0
	end
	for _, index in votes do
		if counts[index] then
			counts[index] += 1
		end
	end
	for i, option in voteFolder:GetChildren() do
		local index = option:GetAttribute("Index") :: number
		option:SetAttribute("Votes", counts[index] or 0)
		local _ = i
	end
	return counts
end

local function closeVote()
	if state ~= "Vote" then
		return
	end
	local counts = tally()
	local best = 0
	local winners: { number } = {}
	for i, count in counts do
		if count > best then
			best = count
			winners = { i }
		elseif count == best then
			table.insert(winners, i)
		end
	end
	local choice: { mode: string, map: string }
	if best == 0 and lastChoice == nil then
		choice = { mode = Modes.First.mode, map = Modes.First.map }
	else
		choice = voteChoices[winners[rng:NextInteger(1, #winners)]]
	end
	lastChoice = choice
	voteFolder:ClearAllChildren()
	table.clear(votes)
	if not (freshLoad and choice.mode == modeId and choice.map == mapId) then
		loadMatch(choice.mode, choice.map)
	end
	MatchService:BeginIntermission()
end

beginVote = function()
	clearField()
	matchToken += 1
	setState("Vote")
	voteChoices = pickChoices()
	table.clear(votes)
	voteFolder:ClearAllChildren()
	for i, choice in voteChoices do
		local def = modeDef(choice.mode)
		local mapDef = (Modes.Maps :: any)[choice.map]
		local option = Instance.new("Configuration")
		option.Name = `Option{i}`
		option:SetAttribute("Index", i)
		option:SetAttribute("Mode", choice.mode)
		option:SetAttribute("Map", choice.map)
		option:SetAttribute("ModeName", def.displayName)
		option:SetAttribute("MapName", if mapDef then mapDef.displayName else choice.map)
		option:SetAttribute("Blurb", def.blurb)
		option:SetAttribute("Pve", def.pve == true)
		option:SetAttribute("Votes", 0)
		option.Parent = voteFolder
	end
	setClock(Modes.voteSeconds)
	local token = matchToken
	task.delay(Modes.voteSeconds, function()
		if matchToken == token then
			closeVote()
		end
	end)
end

local function onCastVote(player: Player, index: any)
	if state ~= "Vote" or typeof(index) ~= "number" or not voteChoices[index] then
		return
	end
	votes[player] = index
	player:SetAttribute("VotedFor", index)
	tally()
	-- Everyone has voted: close it now.
	local everyone = true
	for other in combatants do
		if not votes[other] then
			everyone = false
		end
	end
	if everyone then
		local token = matchToken
		task.delay(1, function()
			if matchToken == token then
				closeVote()
			end
		end)
	end
end

-- Players ----------------------------------------------------------------------------------

local function pickTeam(): string
	if mode and mode.pve then
		return Match.Defenders
	end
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
	local m = mode
	if m and m.playerAdded then
		m.playerAdded(player, c)
	end
	if state == "Battle" and m and not m.pve then
		services.BotService:Reconcile()
	end
end

local function onPlayerRemoving(player: Player)
	local c = combatants[player]
	combatants[player] = nil
	votes[player] = nil
	local m = mode
	if m and m.playerRemoving then
		m.playerRemoving(player)
	end
	if c then
		MatchService:RemoveCombatant(c)
	end
	if state == "Battle" and m and not m.pve then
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
	--   attributes: State (Vote | Intermission | Battle | Ended), EndsAt, Mode, ModeName, MapName,
	--     Symmetric, Pve, Attackers, Defenders, Overtime, Winner, ResultTitle, ResultSubtitle,
	--     Headline (the mode's status line), Score_<faction>, ScoreTarget,
	--     Phase, PhaseName, PhaseVerb, PhaseCount (Breakthrough),
	--     OverviewCenter, OverviewRadius, OverviewHeight (deploy screen camera)
	--   Objectives/<id>: Name, Letter, Kind, Position, Progress, Status, Shown (badge), Active
	--     (world marker), AttackersIn, DefendersIn
	--   Roster/<entry>: Name, Team, Class, Kills, Deaths, Score, IsBot, UserId
	--   Vote/<option>: Index, Mode, Map, ModeName, MapName, Blurb, Pve, Votes
	--   Bastion (Last Bastion only, see Modes/Bastion)
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "MatchState"
	stateFolder:SetAttribute("Attackers", Match.Attackers)
	stateFolder:SetAttribute("Defenders", Match.Defenders)
	stateFolder:SetAttribute("State", "Vote")
	rosterFolder = Instance.new("Folder")
	rosterFolder.Name = "Roster"
	rosterFolder.Parent = stateFolder
	objectivesFolder = Instance.new("Folder")
	objectivesFolder.Name = "Objectives"
	objectivesFolder.Parent = stateFolder
	voteFolder = Instance.new("Folder")
	voteFolder.Name = "Vote"
	voteFolder.Parent = stateFolder
	stateFolder.Parent = ReplicatedStorage

	for _, name in { "BattlePointsChanged", "KillFeed", "MatchEvent" } do
		remotes[name] = Net.event(name)
	end
	Soldiers.onDown = onDown

	host.services = services
	host.state = stateFolder
	host.objectives = objectivesFolder
end

function MatchService:Start()
	Net.event("ChooseClass").OnServerEvent:Connect(onChooseClass)
	Net.event("Deploy").OnServerEvent:Connect(onDeploy)
	Net.event("CastVote").OnServerEvent:Connect(onCastVote)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		if player.Character then
			player.Character:Destroy()
		end
		onPlayerAdded(player)
	end

	-- Build the first match's map right away so the vote has something behind it, then vote.
	loadMatch(Modes.First.mode, Modes.First.map)
	beginVote()

	local acc = 0
	local officerAcc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		local m = mode
		if state ~= "Battle" or not m then
			return
		end
		if m.step then
			m.step(dt)
		end
		acc += dt
		officerAcc += dt
		if acc >= TICK then
			m.tick(acc)
			acc = 0
		end
		if officerAcc >= 0.5 and not m.pve then
			tickOfficers(officerAcc)
			officerAcc = 0
		end
	end)
end

return MatchService
