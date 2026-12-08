--!strict
-- AnimationController: loads the uploaded animations onto your character and plays them.
-- Other controllers ask for animations by name (the keys in Config/Animations). A name whose
-- id is still 0, or any animation on an R6 avatar, is simply not available: Has() returns
-- false and Play() does nothing, so callers can fall back.
--
-- Groups keep looping animations exclusive: "move" holds one locomotion loop at a time
-- (sprint, crouch, slide, prone, Rig flight) and "hold" one weapon hold.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ids = require(ReplicatedStorage.Shared.Config.Animations)

local player = Players.LocalPlayer
local FADE = 0.15

local AnimationController = {
	tracks = {} :: { [string]: AnimationTrack },
	groups = {} :: { [string]: string },
}
type Self = typeof(AnimationController)

function AnimationController.Has(self: Self, name: string?): boolean
	if name == nil then
		return false
	end
	return self.tracks[name] :: AnimationTrack? ~= nil
end

function AnimationController.Play(self: Self, name: string, fade: number?, speed: number?): boolean
	local track = self.tracks[name]
	if not track then
		return false
	end
	track:Play(fade or FADE, 1, speed or 1)
	return true
end

function AnimationController.Stop(self: Self, name: string, fade: number?)
	local track = self.tracks[name]
	if track and track.IsPlaying then
		track:Stop(fade or FADE)
	end
end

function AnimationController.SetSpeed(self: Self, name: string, speed: number)
	local track = self.tracks[name]
	if track and track.IsPlaying then
		track:AdjustSpeed(speed)
	end
end

-- Plays `name` in `group`, stopping whatever that group played before. nil stops the group.
function AnimationController.SetGroup(self: Self, group: string, name: string?)
	local current = self.groups[group]
	if current == name then
		return
	end
	if current then
		self:Stop(current)
	end
	if name and self:Play(name) then
		self.groups[group] = name
	else
		self.groups[group] = nil
	end
end

function AnimationController._load(self: Self, character: Model)
	self.tracks = {}
	self.groups = {}
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid:WaitForChild("Animator", 5)
	if not animator or not animator:IsA("Animator") then
		return
	end
	for name, id in Ids do
		if id ~= 0 then
			local animation = Instance.new("Animation")
			animation.Name = name
			animation.AnimationId = `rbxassetid://{id}`
			local ok, track = pcall(function()
				return animator:LoadAnimation(animation)
			end)
			if ok and track then
				self.tracks[name] = track
			else
				warn(`[Nexus9] Could not load animation {name} ({id}): {track}`)
			end
		end
	end
end

function AnimationController.Init(_self: Self, _controllers: { [string]: any }) end

function AnimationController.Start(self: Self)
	-- Load synchronously for the first character so other controllers see the tracks.
	player.CharacterAdded:Connect(function(character)
		self:_load(character)
	end)
	if player.Character then
		self:_load(player.Character)
	end
end

return AnimationController
