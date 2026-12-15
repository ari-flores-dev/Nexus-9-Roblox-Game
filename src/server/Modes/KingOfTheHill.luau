--!strict
-- King of the Hill: one hill is live at a time. A team with soldiers on it and no enemies
-- scores every second; with both teams on it, nobody scores. The hill moves to the next spot
-- on the map every so often (with a warning first). First team to the target score wins, or
-- the higher score when the clock runs out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local Types = require(script.Parent.Types)

local Tuning = Modes.KingOfTheHill
local M = Enum.Material

return function(host: Types.Host): Types.Mode
	local hills: { Vector3 } = host.map.hills
	local index = 1
	local movesAt = 0
	local warned = false
	local scores: { [string]: number } = { [Match.Attackers] = 0, [Match.Defenders] = 0 }
	local bank: { [string]: number } = { [Match.Attackers] = 0, [Match.Defenders] = 0 }
	local holder = ""
	local entry: Configuration? = nil
	local ring: BasePart? = nil
	local beam: BasePart? = nil

	local function factionColor(team: string): Color3
		return if team == Match.Attackers
			then Palette.Dominion
			elseif team == Match.Defenders then Palette.Concord
			else Palette.Parchment
	end

	local function placeHill()
		local position = hills[index]
		local r, b = ring, beam
		if r then
			r.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		end
		if b then
			b.CFrame = CFrame.new(position + Vector3.new(0, 60, 0))
		end
		local e = entry
		if e then
			e:SetAttribute("Position", position)
			e:SetAttribute("Name", `Hill {index}`)
		end
	end

	local function sync()
		for team, score in scores do
			host.state:SetAttribute(`Score_{team}`, score)
		end
		local left = math.max(0, math.ceil(movesAt - host.now()))
		host.state:SetAttribute(
			"Headline",
			`KING OF THE HILL  ·  FIRST TO {Tuning.scoreToWin}  ·  HILL MOVES IN {left}s`
		)
	end

	local function nextHill()
		index = index % #hills + 1
		movesAt = host.now() + Tuning.hillSeconds
		warned = false
		placeHill()
		host.event("Objective", "The hill has moved", "Get to the new hill")
	end

	local function finish()
		local a, d = scores[Match.Attackers], scores[Match.Defenders]
		if a == d then
			host.endMatch("", "Draw", `{a} to {d}`)
		else
			local winner = if a > d then Match.Attackers else Match.Defenders
			local faction = (Match.Factions :: any)[winner]
			host.endMatch(winner, `{faction.displayName} win`, `{math.max(a, d)} to {math.min(a, d)}`)
		end
	end

	local mode: Types.Mode = {
		setup = function()
			ring = Build.cylinder(
				host.map.model,
				0.3,
				Tuning.hillRadius * 2,
				CFrame.new(),
				Palette.Parchment,
				M.Neon,
				{
					Name = "HillRing",
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					Transparency = 0.7,
				}
			)
			beam =
				Build.part(host.map.model, Vector3.new(2, 120, 2), CFrame.new(), Palette.Parchment, M.Neon, {
					Name = "HillBeam",
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					Transparency = 0.75,
				})
			local e = Instance.new("Configuration")
			e.Name = "H"
			e:SetAttribute("Letter", "H")
			e:SetAttribute("Kind", "Hill")
			e:SetAttribute("Shown", true)
			e:SetAttribute("Active", true)
			e:SetAttribute("Progress", 0)
			e:SetAttribute("Status", "Held")
			e.Parent = host.objectives
			entry = e
			host.state:SetAttribute("ScoreTarget", Tuning.scoreToWin)
			index = 1
			placeHill()
			sync()
		end,

		begin = function()
			index = 1
			movesAt = host.now() + Tuning.hillSeconds
			placeHill()
			host.setClock(Tuning.matchSeconds)
			sync()
			host.event(
				"Phase",
				"King of the Hill",
				`Hold the hill alone to score. First to {Tuning.scoreToWin}`
			)
		end,

		tick = function(dt: number)
			local position = hills[index]
			local counts: { [string]: number } = {}
			for _, soldier in Soldiers.alive() do
				local offset = soldier.root.Position - position
				if
					Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.hillRadius
					and math.abs(offset.Y) <= Tuning.hillHeight
				then
					local team = soldier.combatant.team
					counts[team] = (counts[team] or 0) + 1
				end
			end
			local a, d = counts[Match.Attackers] or 0, counts[Match.Defenders] or 0
			local status: string
			if a > 0 and d > 0 then
				status = "Contested"
				holder = ""
			elseif a > 0 or d > 0 then
				holder = if a > 0 then Match.Attackers else Match.Defenders
				status = `Held:{holder}`
				bank[holder] += dt * Tuning.pointsPerSecond
				while bank[holder] >= 1 do
					bank[holder] -= 1
					scores[holder] += 1
				end
			else
				status = "Neutral"
				holder = ""
			end
			local e = entry
			if e then
				e:SetAttribute("Status", status)
				e:SetAttribute("AttackersIn", a)
				e:SetAttribute("DefendersIn", d)
				e:SetAttribute("Progress", 1 - math.clamp((movesAt - host.now()) / Tuning.hillSeconds, 0, 1))
			end
			local r = ring
			if r then
				r.Color = if status == "Contested" then Palette.Parchment else factionColor(holder)
			end
			local b = beam
			if b then
				b.Color = if status == "Contested" then Palette.Parchment else factionColor(holder)
			end
			for team, score in scores do
				if score >= Tuning.scoreToWin then
					sync()
					local faction = (Match.Factions :: any)[team]
					local other = if team == Match.Attackers then Match.Defenders else Match.Attackers
					host.endMatch(team, `{faction.displayName} win`, `{score} to {scores[other]}`)
					return
				end
			end
			if not warned and movesAt - host.now() <= Tuning.hillWarningSeconds then
				warned = true
				host.event("Objective", "The hill moves soon", `{Tuning.hillWarningSeconds} seconds`)
			end
			if host.now() >= movesAt then
				nextHill()
			end
			sync()
			if host.clockLeft() <= 0 then
				finish()
			end
		end,

		spawnArea = function(team: string)
			return host.map.spawns[team]
		end,

		isAttacking = function(_team: string): boolean
			return true
		end,

		activeObjectives = function()
			return { { id = `H{index}`, position = hills[index], progress = 0 } }
		end,

		defendBonus = function(killer: any, _victim: any, position: Vector3): boolean
			local offset = position - hills[index]
			return holder == killer.team
				and Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.hillRadius * 2
		end,
	}
	return mode
end
