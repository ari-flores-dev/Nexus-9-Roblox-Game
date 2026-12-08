--!strict
-- WorldService: builds the Rail Yards map, its lighting and the Breakthrough objectives when
-- the server starts.
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Arena = require(script.Parent.Parent.World.Arena)
local Frontline = require(script.Parent.Parent.World.Frontline)

local WorldService = {}
WorldService.arena = (nil :: any) :: Arena.Info
WorldService.frontline = (nil :: any) :: Frontline.Layout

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
	self.frontline = Frontline.build(self.arena.model)
end

function WorldService:Start() end

return WorldService
