--!strict
-- WorldService: builds the current map (and its lighting) when a match on it begins, and
-- clears the old one. Maps are built from parts by the modules in src/server/Maps.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Maps = require(script.Parent.Parent.Maps)
local Lighting = require(script.Parent.Parent.World.Lighting)

local WorldService = {}
WorldService.map = nil :: any

local mapFolder: Folder

function WorldService:Init(_services: { [string]: any })
	-- A new Studio place comes with a Baseplate and SpawnLocation; the maps replace both.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local default = workspace:FindFirstChild(name)
		if default then
			default:Destroy()
		end
	end

	local effects = Instance.new("Folder")
	effects.Name = "Effects" -- tracers, shockwaves and other short-lived parts
	effects.Parent = workspace

	mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = workspace

	-- Mantling soldiers pass through the ledge they climb (see MovementController).
	PhysicsService:RegisterCollisionGroup("NexusMantle")
	PhysicsService:CollisionGroupSetCollidable("NexusMantle", "Default", false)

	workspace.Gravity = Combat.Rig.gravity
end

-- Replaces the current map with `mapId`, laid out for `modeId`. Returns its info.
function WorldService:Load(mapId: string, modeId: string): any
	local old = self.map
	if old then
		if old.cleanup then
			old.cleanup()
		end
		old.model:Destroy()
	end
	mapFolder:ClearAllChildren()
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		effects:ClearAllChildren()
	end
	local info: any = Maps.build(mapId, mapFolder, modeId)
	Lighting.apply(info.lighting)
	self.map = info
	return info
end

function WorldService:Start() end

return WorldService
