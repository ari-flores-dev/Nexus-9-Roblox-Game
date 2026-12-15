--!strict
-- Breakthrough: the Iron Dominion attack, the Brass Concord defend. Three phases of objectives
-- (see World/Frontline): attackers stand on the rings to take them, defenders stand on them to
-- stop or undo progress. Each phase adds time to the clock and moves both teams' spawns
-- forward. If the clock runs out the defenders win, unless attackers are still on a point,
-- which starts overtime.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Frontline = require(script.Parent.Parent.World.Frontline)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local Types = require(script.Parent.Types)

local Tuning = Match.Breakthrough

type ObjectiveState = {
	def: Frontline.Objective,
	phase: number,
	progress: number, -- 0 to 1, the attackers' progress
	done: boolean,
	entry: Configuration,
}

return function(host: Types.Host): Types.Mode
	local layout: Frontline.Layout = host.map.breakthrough
	local objectives: { ObjectiveState } = {}
	local phase = 1
	local overtime = false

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
		local active = o.phase == phase and not o.done and host.inBattle()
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
		o.entry:SetAttribute("Shown", o.phase == phase)
		o.entry:SetAttribute("Active", active)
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

	local function startPhase(index: number)
		phase = index
		local def = layout.phases[index]
		host.state:SetAttribute("Phase", index)
		host.state:SetAttribute("PhaseName", def.name)
		host.state:SetAttribute("PhaseVerb", def.verb)
		host.state:SetAttribute("Headline", `PHASE {index}/{#layout.phases}  ·  {string.upper(def.name)}`)
		for _, o in objectives do
			paint(o, 0, 0)
		end
	end

	local function completeObjective(o: ObjectiveState, inside: { Soldiers.Soldier })
		o.done = true
		o.progress = 1
		for _, soldier in inside do
			if soldier.combatant.team == Match.Attackers then
				host.award(soldier.combatant, "ObjectiveCapture")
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
			host.event("Objective", `{o.def.name} has fallen`, `{remaining} left in this phase`)
			return
		end
		if phase >= #layout.phases then
			host.endMatch(Match.Attackers, nil, "The Dominion broke through to the Grand Boiler")
			return
		end
		overtime = false
		host.state:SetAttribute("Overtime", false)
		local bonus = Tuning.bonusSecondsPerPhase
		host.setClock(math.max(0, host.clockLeft()) + bonus)
		startPhase(phase + 1)
		local nextDef = layout.phases[phase]
		host.event(
			"Phase",
			`Phase {phase}: {nextDef.name}`,
			`+{bonus // 60}:{string.format("%02d", bonus % 60)} on the clock. Spawns move up`
		)
	end

	local mode: Types.Mode = {
		setup = function()
			host.state:SetAttribute("PhaseCount", #layout.phases)
			for index, phaseDef in layout.phases do
				for _, def in phaseDef.objectives do
					local entry = Instance.new("Configuration")
					entry.Name = def.id
					entry:SetAttribute("Name", def.name)
					entry:SetAttribute("Letter", def.id)
					entry:SetAttribute("Kind", "Capture")
					entry:SetAttribute("Phase", index)
					entry:SetAttribute("Position", def.position)
					entry.Parent = host.objectives
					table.insert(
						objectives,
						{ def = def, phase = index, progress = 0, done = false, entry = entry }
					)
				end
			end
			startPhase(1)
		end,

		begin = function()
			startPhase(1)
			host.setClock(Tuning.startSeconds)
			host.event(
				"Phase",
				`Phase 1: {layout.phases[1].name}`,
				"Breakthrough. The Dominion attack, the Concord defend"
			)
		end,

		tick = function(dt: number)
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
					local speed =
						math.min(1 + (attackers - 1) * Tuning.extraAttackerSpeed, Tuning.maxSpeedMultiplier)
					o.progress = math.min(1, o.progress + dt / captureSeconds * speed)
				elseif attackers == 0 and defenders > 0 then
					o.progress =
						math.max(0, o.progress - dt / captureSeconds * Tuning.defenderDrainMultiplier)
				end
				if attackers > 0 and o.progress > 0 then
					anyAttackerProgress = true
				end
				paint(o, attackers, defenders)
				if o.progress >= 1 then
					completeObjective(o, inside)
					if not host.inBattle() then
						return
					end
				end
			end
			if host.clockLeft() <= 0 then
				if anyAttackerProgress then
					if not overtime then
						overtime = true
						host.state:SetAttribute("Overtime", true)
						host.event("Overtime", "Overtime", "Clear the attackers off the objective!")
					end
				else
					host.endMatch(Match.Defenders, nil, "The Concord held Nexus 9")
				end
			end
		end,

		stop = function()
			for _, o in objectives do
				o.def.ring.Transparency = 1
			end
		end,

		spawnArea = function(team: string)
			return layout.phases[phase].spawns[team]
		end,

		activeObjectives = function()
			local list = {}
			for _, o in objectives do
				if o.phase == phase and not o.done then
					table.insert(list, { id = o.def.id, position = o.def.position, progress = o.progress })
				end
			end
			return list
		end,

		-- A defender's kill near an active objective earns ObjectiveDefend.
		defendBonus = function(killer: any, victim: any, position: Vector3): boolean
			if killer.team ~= Match.Defenders or victim.team ~= Match.Attackers then
				return false
			end
			for _, o in objectives do
				if o.phase == phase and not o.done then
					local offset = position - o.def.position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.defendRadius then
						return true
					end
				end
			end
			return false
		end,
	}
	return mode
end
