--!strict
-- Soldiers: every fighter on the field, players and bots alike, so combat, the Colossus,
-- objectives and bots can treat them the same way.
--
-- A Combatant is one person or bot for the whole match (name, team, stats). Each time they
-- spawn, their character is registered here; when it goes down, the damage log decides who
-- gets the kill and the assists, and the `onDown` callback (set by MatchService) is called.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)

export type Combatant = {
	name: string,
	team: string, -- faction id
	class: string,
	player: Player?,
	bot: any?,
	entry: Configuration, -- replicated scoreboard row (attributes)
	kills: number,
	deaths: number,
	score: number,
}

export type DamageNote = { by: Combatant?, at: number, amount: number, weapon: string }

export type Soldier = {
	combatant: Combatant,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	damage: { DamageNote },
	down: boolean,
	lastStand: boolean, -- Last Bastion: downed but not dead, waiting for a revive
}

export type DownInfo = {
	soldier: Soldier,
	killer: Combatant?,
	weapon: string,
	assists: { Combatant },
	position: Vector3,
}

local Soldiers = {}

local byCharacter: { [Model]: Soldier } = {}
Soldiers.onDown = nil :: ((DownInfo) -> ())?
-- When set (Last Bastion), a hit that would kill a soldier calls this instead. Return true to
-- keep them alive on 1 HP (they go into last stand); false lets the hit kill them.
Soldiers.onLethal = nil :: ((Soldier, Combatant?, string) -> boolean)?

function Soldiers.register(combatant: Combatant, character: Model): Soldier?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return nil
	end
	local soldier: Soldier = {
		combatant = combatant,
		character = character,
		humanoid = humanoid,
		root = root,
		damage = {},
		down = false,
		lastStand = false,
	}
	byCharacter[character] = soldier
	character:SetAttribute("Team", combatant.team)
	character:SetAttribute("Class", combatant.class)
	character:SetAttribute("SoldierName", combatant.name)

	local function goDown()
		if soldier.down then
			return
		end
		soldier.down = true
		local now = os.clock()
		local last = soldier.damage[#soldier.damage]
		local killer: Combatant? = nil
		local weapon = "Unknown"
		if last and now - last.at <= Match.assistWindowSeconds then
			killer = last.by
			weapon = last.weapon
		end
		local assists: { Combatant } = {}
		local seen: { [Combatant]: boolean } = {}
		for _, note in soldier.damage do
			local by = note.by
			if
				by
				and by ~= killer
				and by ~= combatant
				and not seen[by]
				and now - note.at <= Match.assistWindowSeconds
			then
				seen[by] = true
				table.insert(assists, by)
			end
		end
		local callback = Soldiers.onDown
		if callback then
			callback({
				soldier = soldier,
				killer = if killer ~= combatant then killer else nil,
				weapon = weapon,
				assists = assists,
				position = root.Position,
			})
		end
	end
	humanoid.HealthChanged:Connect(function(health: number)
		if health <= 0 then
			goDown()
		end
	end)
	humanoid.Died:Connect(goDown)
	character.Destroying:Connect(function()
		byCharacter[character] = nil
	end)
	character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(workspace) then
			byCharacter[character] = nil
		end
	end)
	return soldier
end

function Soldiers.unregister(character: Model)
	byCharacter[character] = nil
end

function Soldiers.get(character: Instance?): Soldier?
	if not character or not character:IsA("Model") then
		return nil
	end
	return byCharacter[character]
end

-- The soldier `part` belongs to, if any.
function Soldiers.fromPart(part: Instance): Soldier?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local soldier = byCharacter[model]
		if soldier then
			return soldier
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

function Soldiers.ofPlayer(player: Player): Soldier?
	return if player.Character then byCharacter[player.Character] else nil
end

function Soldiers.isAlive(soldier: Soldier): boolean
	return not soldier.down and soldier.humanoid.Health > 0 and soldier.character.Parent ~= nil
end

-- A soldier that giants and bots should go after: alive and not in last stand.
function Soldiers.isTargetable(soldier: Soldier): boolean
	return Soldiers.isAlive(soldier) and not soldier.lastStand
end

-- Every living soldier that can be attacked (not in last stand), optionally one team's.
function Soldiers.targets(team: string?): { Soldier }
	local list = {}
	for _, soldier in byCharacter do
		if Soldiers.isTargetable(soldier) and (team == nil or soldier.combatant.team == team) then
			table.insert(list, soldier)
		end
	end
	return list
end

-- Every living soldier, optionally only one team's.
function Soldiers.alive(team: string?): { Soldier }
	local list = {}
	for _, soldier in byCharacter do
		if Soldiers.isAlive(soldier) and (team == nil or soldier.combatant.team == team) then
			table.insert(list, soldier)
		end
	end
	return list
end

-- True when `a` may hurt `b`: different teams, or either one is not a soldier at all.
function Soldiers.areEnemies(a: Combatant?, b: Combatant?): boolean
	if not a or not b then
		return true
	end
	return a ~= b and a.team ~= b.team
end

-- Records damage so kills and assists can be credited. `by` is nil for the Colossus or falls.
function Soldiers.noteDamage(victim: Soldier, by: Combatant?, amount: number, weapon: string)
	if amount <= 0 then
		return
	end
	table.insert(victim.damage, { by = by, at = os.clock(), amount = amount, weapon = weapon })
	if #victim.damage > 24 then
		table.remove(victim.damage, 1)
	end
end

-- Damages a soldier on behalf of `by`, respecting teams and spawn protection.
-- Returns the damage dealt (0 if it was blocked).
function Soldiers.damage(victim: Soldier, by: Combatant?, amount: number, weapon: string): number
	if not Soldiers.isAlive(victim) or not Soldiers.areEnemies(by, victim.combatant) then
		return 0
	end
	if victim.character:FindFirstChildOfClass("ForceField") or victim.lastStand then
		return 0
	end
	local dealt = math.min(amount, victim.humanoid.Health)
	Soldiers.noteDamage(victim, by, dealt, weapon)
	local lethal = Soldiers.onLethal
	if lethal and amount >= victim.humanoid.Health and lethal(victim, by, weapon) then
		return dealt
	end
	victim.humanoid:TakeDamage(amount)
	return dealt
end

-- Pushes a soldier: players get a Knockback remote (their client owns their physics),
-- bots are pushed directly.
function Soldiers.push(soldier: Soldier, velocity: Vector3, knockbackEvent: RemoteEvent)
	local player = soldier.combatant.player
	if player and Players:GetPlayerFromCharacter(soldier.character) == player then
		knockbackEvent:FireClient(player, velocity)
	else
		soldier.root.AssemblyLinearVelocity = velocity
	end
end

return Soldiers
