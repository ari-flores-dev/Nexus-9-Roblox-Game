--!strict
-- Horde: the brain each Last Bastion giant runs every step.
--
--   Approach  walk from the wilds to the outside of a breach in the town wall
--   Tear      step into the opening and rip the barricade's planks off one at a time (soldiers
--             right behind the planks are in reach)
--   Enter     climb through the opening
--   Hunt      follow the flow field toward the nearest soldier; charge straight at one in
--             sight; leap at soldiers up on roofs or walls, or out of a spot where it's stuck
--
-- Ravagers (bosses) skip the barricade and vault the town wall. The Warden is too big for the
-- streets: it walks straight at the nearest soldier, stepping over everything.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Colossus = require(script.Parent.Parent.Parent.Giants.Colossus)
local Soldiers = require(script.Parent.Parent.Parent.Match.Soldiers)
local Nav = require(script.Parent.Nav)

local Horde = {}

export type Role = "Horde" | "Leaper" | "Warden"
type Phase = "Approach" | "Tear" | "Enter" | "Hunt"

export type Ctx = {
	grid: Nav.Grid,
	groundParams: RaycastParams, -- Include: the map; for ground and sight checks
	sightParams: RaycastParams, -- the same, respecting CanCollide
	planksUp: (breach: any) -> number,
	tearPlank: (breach: any) -> (),
	now: () -> number,
	wallHeight: number,
	breaches: { any },
	unlocked: { [string]: boolean }, -- open districts
}

type Brain = {
	role: Role,
	phase: Phase,
	breach: any,
	tearAt: Vector3?, -- where it stands to tear (in the opening, just outside the planks)
	tearing: boolean,
	nextTearAt: number,
	checkAt: number, -- next stuck check
	checkFrom: Vector3,
	stuckCount: number,
	elevatedSince: number?,
	leapReadyAt: number,
	rethinkAt: number, -- next time it looks for a breach closer to the soldiers
}

local INF = math.huge
local DIRECT_RANGE = 22 -- charge straight at a soldier this close with a clear line
local STUCK_SECONDS = 2.5
local LEAP_COOLDOWN = 5

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function nearestTarget(position: Vector3): Soldiers.Soldier?
	local best: Soldiers.Soldier? = nil
	local bestDistance = INF
	for _, soldier in Soldiers.targets() do
		local distance = flat(soldier.root.Position - position).Magnitude
		if distance < bestDistance then
			best, bestDistance = soldier, distance
		end
	end
	return best
end

-- Solid ground under a point (a roof, a wall walk, the street).
local function groundUnder(ctx: Ctx, at: Vector3): Vector3
	local y = Nav.groundY(at + Vector3.new(0, 2, 0), 120, ctx.groundParams)
	return Vector3.new(at.X, y or 0, at.Z)
end

local function clearLine(ctx: Ctx, from: Vector3, to: Vector3): boolean
	local a = from + Vector3.new(0, 3, 0)
	local b = to + Vector3.new(0, 0.5, 0)
	return workspace:Raycast(a, b - a, ctx.sightParams) == nil
end

-- The next spot on the flow field, two nodes ahead so the walk stays smooth. nil when there's
-- no route (no soldier reachable from here).
local function flowGoal(ctx: Ctx, position: Vector3): Vector3?
	local grid = ctx.grid
	local node = Nav.nearestOpen(grid, position, 2)
	if not node or grid.distance[node] == INF then
		return nil
	end
	local nextNode = Nav.downhill(grid, node)
	if not nextNode then
		return nil -- standing on a soldier's node: chase them directly
	end
	local further = Nav.downhill(grid, nextNode) or nextNode
	return Nav.position(grid, further)
end

local function hunt(giant: Colossus.Colossus, brain: Brain, ctx: Ctx)
	local now = ctx.now()
	local target = nearestTarget(giant.position)
	if not target then
		giant.goal = nil
		giant.goalIsTarget = false
		return
	end
	local targetPos = target.root.Position
	local offset = flat(targetPos - giant.position)
	local distance = offset.Magnitude
	local reach = giant.hip * 2.2
	local elevated = targetPos.Y - giant.position.Y > math.max(7, reach)

	-- Soldiers up high and close (a roof, a wall, hanging off a hook): jump up after them.
	if elevated and distance < 30 then
		brain.elevatedSince = brain.elevatedSince or now
	else
		brain.elevatedSince = nil
	end
	local patience = if brain.role == "Leaper" then 0.6 else 2.2
	local since = brain.elevatedSince
	if since and now - since > patience and now >= brain.leapReadyAt then
		local landing = groundUnder(ctx, targetPos)
		if landing.Y - giant.position.Y < 60 then
			Colossus.leapTo(giant, landing)
			brain.leapReadyAt = now + LEAP_COOLDOWN
			brain.elevatedSince = nil
			return
		end
	end
	-- Ravagers pounce on anyone in the open within range.
	if
		brain.role == "Leaper"
		and distance > 14
		and distance < 45
		and now >= brain.leapReadyAt
		and clearLine(ctx, giant.position, targetPos)
	then
		Colossus.leapTo(giant, groundUnder(ctx, targetPos - offset.Unit * 4))
		brain.leapReadyAt = now + LEAP_COOLDOWN
		return
	end

	if distance < DIRECT_RANGE and clearLine(ctx, giant.position, targetPos) then
		giant.goal = targetPos
		giant.goalIsTarget = true
		return
	end
	local goal = flowGoal(ctx, giant.position)
	giant.goal = goal or targetPos
	giant.goalIsTarget = goal == nil
end

-- Every few seconds: if it barely moved while it should be walking, leap toward where it's
-- going (over a cart, out of a corner). Several in a row: leap to the nearest open street.
local function unstick(giant: Colossus.Colossus, brain: Brain, ctx: Ctx)
	local now = ctx.now()
	if now < brain.checkAt then
		return
	end
	local moved = flat(giant.position - brain.checkFrom).Magnitude
	brain.checkAt = now + STUCK_SECONDS
	brain.checkFrom = giant.position
	local goal = giant.goal
	local walking = goal ~= nil
		and not giant.holdStill
		and not Colossus.isBusy(giant)
		and flat(goal - giant.position).Magnitude > giant.hip * 1.5
	if not walking or moved > 2 then
		brain.stuckCount = 0
		return
	end
	brain.stuckCount += 1
	if brain.stuckCount >= 3 then
		local node = Nav.nearestOpen(ctx.grid, giant.position, 8)
		if node then
			Colossus.leapTo(giant, Nav.position(ctx.grid, node))
		end
		brain.stuckCount = 0
		return
	end
	local to = giant.position + flat((goal :: Vector3) - giant.position).Unit * 12
	Colossus.leapTo(giant, groundUnder(ctx, to))
end

-- While still outside the walls, follow the soldiers: switch to another open breach on the
-- same side of town if it's clearly a shorter way to the nearest one. (Only the same side, so
-- the walk between them stays outside the wall.)
local function closerBreach(giant: Colossus.Colossus, current: any, ctx: Ctx): any
	local target = nearestTarget(giant.position)
	if not target then
		return current
	end
	local goal = target.root.Position
	local function cost(breach: any): number
		return flat(breach.outside - giant.position).Magnitude + flat(goal - breach.inside).Magnitude
	end
	local side = flat(current.outside - current.inside).Unit
	local best, bestCost = current, cost(current) - 25
	for _, breach in ctx.breaches do
		if
			breach ~= current
			and ctx.unlocked[breach.zone]
			and flat(breach.outside - breach.inside).Unit:Dot(side) > 0.9
		then
			local c = cost(breach)
			if c < bestCost then
				best, bestCost = breach, c
			end
		end
	end
	return best
end

local function think(giant: Colossus.Colossus, brain: Brain, ctx: Ctx)
	if giant.dead or giant.leap then
		return
	end
	if brain.role == "Warden" then
		local target = nearestTarget(giant.position)
		giant.goal = if target then target.root.Position else nil
		giant.goalIsTarget = true
		return
	end

	if brain.phase == "Approach" and ctx.now() >= brain.rethinkAt then
		brain.rethinkAt = ctx.now() + 1
		brain.breach = closerBreach(giant, brain.breach, ctx)
	end
	local breach = brain.breach
	if brain.phase == "Approach" then
		giant.goal = breach.outside
		giant.goalIsTarget = false
		if flat(breach.outside - giant.position).Magnitude < 3 then
			if brain.role == "Leaper" then
				-- Vault the town wall and land well inside.
				local inward = flat(breach.inside - breach.outside).Unit
				local landing = groundUnder(ctx, breach.inside + inward * 12)
				Colossus.leapTo(giant, landing, 1.5, ctx.wallHeight + 14)
				brain.phase = "Hunt"
			else
				brain.phase = "Tear"
				brain.tearing = false
				local inward = flat(breach.inside - breach.outside).Unit
				brain.tearAt = breach.outside + inward * 22
			end
		end
	elseif brain.phase == "Tear" then
		local tearAt = brain.tearAt :: Vector3
		if ctx.planksUp(breach) <= 0 then
			brain.phase = "Enter"
			giant.holdStill = false
		elseif not brain.tearing then
			giant.goal = tearAt
			giant.goalIsTarget = false
			if flat(tearAt - giant.position).Magnitude < 1.5 then
				brain.tearing = true
				giant.holdStill = true
				brain.nextTearAt = ctx.now() + Bastion.plankTearSeconds * 0.5
			end
		elseif ctx.now() >= brain.nextTearAt and not Colossus.isBusy(giant) then
			ctx.tearPlank(breach)
			Colossus.attack(giant, "Swipe")
			brain.nextTearAt = ctx.now() + Bastion.plankTearSeconds
		end
	elseif brain.phase == "Enter" then
		giant.goal = breach.inside
		giant.goalIsTarget = false
		if flat(breach.inside - giant.position).Magnitude < 3 then
			brain.phase = "Hunt"
		end
	else
		hunt(giant, brain, ctx)
	end
	unstick(giant, brain, ctx)
end

-- Gives a freshly spawned giant its brain. `breach` is where it comes in (nil for the Warden).
function Horde.attach(giant: Colossus.Colossus, role: Role, breach: any?, ctx: Ctx)
	local brain: Brain = {
		role = role,
		phase = if breach then "Approach" else "Hunt",
		breach = breach,
		tearAt = nil,
		tearing = false,
		nextTearAt = 0,
		checkAt = ctx.now() + STUCK_SECONDS,
		checkFrom = giant.position,
		stuckCount = 0,
		elevatedSince = nil,
		leapReadyAt = 0,
		rethinkAt = 0,
	}
	-- Thinks ten times a second (sight rays and flow lookups for a whole horde add up); the
	-- giant keeps walking toward its last goal in between.
	local wait = 0
	giant.brain = function(self: Colossus.Colossus, dt: number)
		wait -= dt
		if wait <= 0 then
			wait = 0.1
			think(self, brain, ctx)
		end
	end
end

return Horde
