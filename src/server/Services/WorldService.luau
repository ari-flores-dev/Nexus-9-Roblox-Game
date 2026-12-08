--!strict
-- WorldService: builds the greybox arena, lighting and training dummies when the server starts.
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Arena = require(script.Parent.Parent.World.Arena)
local Dummies = require(script.Parent.Parent.World.Dummies)

local WorldService = {}
WorldService.arena = (nil :: any) :: Arena.Info

function WorldService:Init(_services: { [string]: any })
	-- A new Studio place comes with a Baseplate and SpawnLocation; the arena replaces both.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local default = workspace:FindFirstChild(name)
		if default then
			default:Destroy()
		end
	end

	local effects = Instance.new("Folder")
	effects.Name = "Effects" -- tracers, shockwaves and other short-lived parts
	effects.Parent = workspace

	-- Mantling soldiers pass through the ledge they climb (see MovementController).
	PhysicsService:RegisterCollisionGroup("NexusMantle")
	PhysicsService:CollisionGroupSetCollidable("NexusMantle", "Default", false)

	workspace.Gravity = Combat.Rig.gravity
	Arena.light(Lighting)
	self.arena = Arena.build(workspace)
end

function WorldService:Start()
	Dummies.spawnAll(workspace, self.arena.dummySpots)
end

return WorldService
