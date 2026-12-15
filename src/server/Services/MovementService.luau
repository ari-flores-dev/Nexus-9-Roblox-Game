--!strict
-- MovementService: the Skyhook Rig runs on the client for responsiveness, so the server checks
-- it. Hooks must be in range and in line of sight, and nobody may move faster than the Rig's
-- max speed. Accepted hooks are shown to the other players.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)

local Rig = Combat.Rig
local SAMPLE_SECONDS = 0.5
local SPAWN_GRACE_SECONDS = 2

type Sample = { position: Vector3, time: number, strikes: number }

local MovementService = {}

local samples: { [Player]: Sample } = {}
local spawnedAt: { [Player]: number } = {}
local hookState: RemoteEvent

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function broadcast(owner: Player, side: string, part: BasePart?, offset: Vector3?)
	for _, other in Players:GetPlayers() do
		if other ~= owner then
			hookState:FireClient(other, owner, side, part, offset)
		end
	end
end

local function reject(player: Player, side: string)
	hookState:FireClient(player, player, side, nil, nil) -- tells the owner to let go
end

local function onHookRequest(player: Player, side: any, part: any, offset: any)
	if side ~= "Left" and side ~= "Right" then
		return
	end
	if part == nil then
		broadcast(player, side, nil, nil)
		return
	end
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") or typeof(offset) ~= "Vector3" then
		return
	end
	local root = rootOf(player)
	local character = player.Character
	-- Last Bastion: the Rig stays unpowered until the Power is on, and in last stand.
	if player:GetAttribute("RigLocked") == true then
		reject(player, side)
		return
	end
	if not root or not character or not part:IsDescendantOf(workspace) then
		reject(player, side)
		return
	end
	local point = part.CFrame:PointToWorldSpace(offset)
	local class = (Classes.ById :: any)[player:GetAttribute("Class") or Classes.Default]
	local reach = (if class then class.hookRange else Rig.hookRange) + Rig.serverHookSlack
	if (point - root.Position).Magnitude > reach then
		reject(player, side)
		return
	end
	-- Line of sight: nothing solid between the soldier and the hook point.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local toPoint = point - root.Position
	local hit = workspace:Raycast(root.Position, toPoint, params)
	if hit and hit.Instance ~= part and (hit.Position - point).Magnitude > 4 then
		reject(player, side)
		return
	end
	broadcast(player, side, part, offset)
end

-- Every half second, compare how far each soldier moved sideways with the max speed.
-- Two strikes in a row puts them back where they were. Falling is not limited.
local function checkSpeeds()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if not root then
			samples[player] = nil
			continue
		end
		local last = samples[player]
		if not last or now - (spawnedAt[player] or 0) < SPAWN_GRACE_SECONDS then
			samples[player] = { position = root.Position, time = now, strikes = 0 }
			continue
		end
		local elapsed = now - last.time
		if elapsed < SAMPLE_SECONDS then
			continue
		end
		local moved = root.Position - last.position
		local speed = Vector3.new(moved.X, 0, moved.Z).Magnitude / elapsed
		if speed > Rig.maxSpeed * Rig.serverSpeedTolerance then
			last.strikes += 1
			if last.strikes >= 2 then
				warn(`[Nexus9] {player.Name} moved at {math.floor(speed)} studs/s; correcting`)
				root.CFrame = CFrame.new(last.position) * root.CFrame.Rotation
				root.AssemblyLinearVelocity = Vector3.zero
				last.strikes = 0
				last.time = now
				continue
			end
		else
			last.strikes = 0
		end
		last.position = root.Position
		last.time = now
	end
end

function MovementService:Init(_services: { [string]: any })
	hookState = Net.event("HookState")
end

function MovementService:Start()
	Net.event("HookRequest").OnServerEvent:Connect(onHookRequest)
	local function track(player: Player)
		player.CharacterAdded:Connect(function()
			spawnedAt[player] = os.clock()
			samples[player] = nil
		end)
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		samples[player] = nil
		spawnedAt[player] = nil
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator >= SAMPLE_SECONDS / 2 then
			accumulator = 0
			checkSpeeds()
		end
	end)
end

return MovementService
