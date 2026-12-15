--!strict
-- Rail Yards: the freight yards of Nexus 9 (see World/Arena for the buildings and
-- World/Frontline for the Breakthrough objectives). The Iron Dominion come from the south
-- trenches, the Brass Concord hold the north by the clock tower.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Arena = require(script.Parent.Parent.World.Arena)
local Frontline = require(script.Parent.Parent.World.Frontline)

local function area(
	x: number,
	z: number,
	faceNorth: boolean,
	halfX: number,
	halfZ: number
): Frontline.SpawnArea
	local yaw = if faceNorth then 0 else math.pi
	return { center = CFrame.new(x, 3, z) * CFrame.Angles(0, yaw, 0), halfSize = Vector2.new(halfX, halfZ) }
end

return function(parent: Instance, modeId: string): any
	local arena = Arena.build(parent)
	local layout = Frontline.build(arena.model, modeId == "Breakthrough")
	if modeId ~= "Breakthrough" then
		Frontline.hideRings(layout)
	end
	local south, north = Match.Attackers, Match.Defenders -- Dominion south, Concord north
	return {
		id = "RailYards",
		model = arena.model,
		lighting = "GoldenHour",
		overview = { center = Vector3.new(0, 0, 0), radius = 280, height = 150 },
		spawns = {
			[south] = area(0, 300, true, 45, 12),
			[north] = area(0, -325, false, 50, 12),
		},
		hills = {
			Vector3.new(0, 0, 60),
			Vector3.new(-60, 0, 150),
			Vector3.new(72, 0, -75),
			Vector3.new(-72, 0, -75),
			Vector3.new(0, 0, -170),
		},
		-- The Boiler Wagon rolls up the freight lot from the south trench to the Grand Boiler,
		-- swinging east around the Aether Well.
		payload = {
			path = {
				Vector3.new(0, 0, 262),
				Vector3.new(0, 0, 190),
				Vector3.new(32, 0, 130),
				Vector3.new(42, 0, 40),
				Vector3.new(42, 0, 0),
				Vector3.new(30, 0, -70),
				Vector3.new(0, 0, -120),
				Vector3.new(0, 0, -172),
			},
			checkpoints = { 3, 6, 8 },
			spawns = {
				{ [south] = area(0, 300, true, 45, 12), [north] = area(0, 10, false, 50, 10) },
				{ [south] = area(0, 190, true, 50, 10), [north] = area(0, -175, false, 55, 10) },
				{ [south] = area(-20, 40, true, 40, 10), [north] = area(0, -325, false, 50, 12) },
			},
		},
		breakthrough = layout,
		wild = {
			giantSpawn = arena.giantSpawn,
			roamMin = arena.roamMin,
			roamMax = arena.roamMax,
			wholeMin = Vector3.new(-260, 0.4, -330),
			wholeMax = Vector3.new(260, 0.4, 320),
			wardenEntry = CFrame.new(330, 0.4, -120) * CFrame.Angles(0, math.pi / 2, 0),
		},
	}
end
