--!strict
-- StreakService: tracks each player's Battle Points and sells score streaks.
-- The ledger logic is pure so it can be tested without a running server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BattlePoints = require(ReplicatedStorage.Shared.Config.BattlePoints)

type Ledger = {
	points: { [any]: number },
	active: { [string]: { [string]: number } }, -- team -> streak id -> active count
}

local StreakService = {}

function StreakService.newLedger(): Ledger
	return { points = {}, active = {} }
end

function StreakService.award(ledger: Ledger, player: any, reason: string): number
	local amount = (BattlePoints.Rewards :: any)[reason]
	assert(type(amount) == "number", `Unknown BP reward "{reason}"`)
	ledger.points[player] = (ledger.points[player] or 0) + amount
	return ledger.points[player]
end

function StreakService.onDeath(ledger: Ledger, player: any): number
	local kept = math.floor((ledger.points[player] or 0) * BattlePoints.DeathKeepFraction)
	ledger.points[player] = kept
	return kept
end

-- Returns true and the new balance, or false and a reason.
function StreakService.trySpend(
	ledger: Ledger,
	player: any,
	team: string,
	streakId: string
): (boolean, string | number)
	local streak = (BattlePoints.Streaks :: any)[streakId]
	if not streak then
		return false, "unknown streak"
	end
	local balance = ledger.points[player] or 0
	if balance < streak.cost then
		return false, "not enough Battle Points"
	end
	local teamActive = ledger.active[team] or {}
	ledger.active[team] = teamActive
	if (teamActive[streakId] or 0) >= streak.teamLimit then
		return false, "team limit reached"
	end
	teamActive[streakId] = (teamActive[streakId] or 0) + 1
	ledger.points[player] = balance - streak.cost
	return true, ledger.points[player]
end

function StreakService.release(ledger: Ledger, team: string, streakId: string)
	local teamActive = ledger.active[team]
	if teamActive and (teamActive[streakId] or 0) > 0 then
		teamActive[streakId] -= 1
	end
end

function StreakService:Init(_services: { [string]: any })
	self.ledger = StreakService.newLedger()
	-- TODO(step 3): connect Net.event("BuyStreak"), validate, spawn the streak unit.
end

function StreakService:Start() end

return StreakService
