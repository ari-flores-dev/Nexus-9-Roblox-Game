--!strict
-- Team Deathmatch: every kill scores for your team. First team to the kill target wins, or the
-- higher score when the clock runs out. Bots roam between the map's hill spots, which move
-- every so often, so the fighting keeps shifting around the map.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)
local Types = require(script.Parent.Types)

local Tuning = Modes.TeamDeathmatch
local HOT_SPOT_SECONDS = 45

return function(host: Types.Host): Types.Mode
	local spots: { Vector3 } = host.map.hills
	local scores: { [string]: number } = { [Match.Attackers] = 0, [Match.Defenders] = 0 }
	local spot = 1
	local spotMovesAt = 0

	local function sync()
		for team, score in scores do
			host.state:SetAttribute(`Score_{team}`, score)
		end
		host.state:SetAttribute("Headline", `TEAM DEATHMATCH  ·  FIRST TO {Tuning.killsToWin}`)
	end

	local mode: Types.Mode = {
		setup = function()
			host.state:SetAttribute("ScoreTarget", Tuning.killsToWin)
			sync()
		end,

		begin = function()
			host.setClock(Tuning.matchSeconds)
			spotMovesAt = host.now() + HOT_SPOT_SECONDS
			sync()
			host.event("Phase", "Team Deathmatch", `First team to {Tuning.killsToWin} eliminations wins`)
		end,

		tick = function(_dt: number)
			if host.now() >= spotMovesAt then
				spot = spot % #spots + 1
				spotMovesAt = host.now() + HOT_SPOT_SECONDS
			end
			if host.clockLeft() <= 0 then
				local a, d = scores[Match.Attackers], scores[Match.Defenders]
				if a == d then
					host.endMatch("", "Draw", `{a} to {d}`)
				else
					local winner = if a > d then Match.Attackers else Match.Defenders
					local faction = (Match.Factions :: any)[winner]
					host.endMatch(winner, `{faction.displayName} win`, `{math.max(a, d)} to {math.min(a, d)}`)
				end
			end
		end,

		onKill = function(killer: any?, victim: any, _info: any)
			if not killer or killer.team == victim.team then
				return
			end
			scores[killer.team] = (scores[killer.team] or 0) + 1
			sync()
			if scores[killer.team] >= Tuning.killsToWin then
				local faction = (Match.Factions :: any)[killer.team]
				local other = if killer.team == Match.Attackers then Match.Defenders else Match.Attackers
				host.endMatch(
					killer.team,
					`{faction.displayName} win`,
					`{scores[killer.team]} to {scores[other]}`
				)
			end
		end,

		spawnArea = function(team: string)
			return host.map.spawns[team]
		end,

		isAttacking = function(_team: string): boolean
			return true
		end,

		activeObjectives = function()
			return { { id = `T{spot}`, position = spots[spot], progress = 0 } }
		end,
	}
	return mode
end
