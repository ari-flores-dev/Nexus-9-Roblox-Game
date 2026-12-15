--!strict
-- Every remote the game uses is declared here. The server creates them; clients wait for them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local EVENTS = table.freeze({
	"EquipWeapon", -- client -> server: weapon id
	"FireWeapon", -- client -> server: weapon id, ray origin, ray direction
	"FirePike", -- client -> server: origin, direction (Blast Pikes)
	"Reload", -- client -> server: weapon id
	"Melee", -- client -> server: look direction (Rig Sabres)
	"HookRequest", -- client -> server: side, hit part (nil to release), offset in part space
	"HookState", -- server -> clients: owner, side, part (nil = released), offset
	"ShotFired", -- server -> other clients: shooter, muzzle position, end position (tracers)
	"HitConfirmed", -- server -> shooter: hit kind, damage, position
	"AmmoSync", -- server -> client: weapon id, magazine, reserve (pike refills)
	"Knockback", -- server -> client: velocity to apply to your character
	"BattlePointsChanged", -- server -> client: amount gained, reason, new balance
	"BuyStreak", -- client -> server: streak id
	"ChooseClass", -- client -> server: class id (used on your next deploy)
	"Deploy", -- client -> server: spawn now, if your respawn timer is done
	"KillFeed", -- server -> all: killer name, killer team, victim name, victim team, weapon name
	"MatchEvent", -- server -> all: kind, title, subtitle (phase changes, overtime, results)
	"CastVote", -- client -> server: choice index for the next mode and map
	"LoadoutSync", -- server -> client: loadout (slot order), ammo { id -> { magazine, reserve } }, equipped
	"BastionEvent", -- server -> client(s): kind, ... (Last Bastion points, rounds, power-ups, downs)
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
