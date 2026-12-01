--!strict
-- Every remote the game uses is declared here. The server creates them; clients wait for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local EVENTS = table.freeze({
	"FireWeapon", -- client -> server: origin, direction, weapon id
	"HookRequest", -- client -> server: hook side, target point
	"HitConfirmed", -- server -> client
	"MatchState", -- server -> all clients
	"BattlePointsChanged", -- server -> client
	"BuyStreak", -- client -> server: streak id
})

local Net = {}

local function folder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing then
			return existing :: Folder
		end
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		for _, name in EVENTS do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = created
		end
		created.Parent = ReplicatedStorage
		return created
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function Net.event(name: string): RemoteEvent
	assert(table.find(EVENTS, name), `Unknown remote "{name}"; add it to Net.luau`)
	return folder():WaitForChild(name) :: RemoteEvent
end

return Net
