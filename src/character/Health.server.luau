--!strict
-- Replaces Roblox's default regeneration: soldiers heal only after a few seconds without
-- taking damage. Roblox runs a script named "Health" in StarterCharacterScripts instead of its own.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(ReplicatedStorage.Shared.Config.Combat)

local character = script.Parent :: Model
local humanoid = character:WaitForChild("Humanoid") :: Humanoid
local Soldier = Combat.Soldier

local lastHealth = humanoid.Health
local lastHurt = 0

humanoid.HealthChanged:Connect(function(health: number)
	if health < lastHealth then
		lastHurt = os.clock()
	end
	lastHealth = health
end)

while humanoid.Health > 0 and humanoid.Parent do
	local dt = task.wait(0.25)
	-- No healing while downed in Last Bastion (a revive sets the health back).
	if
		humanoid.Health < humanoid.MaxHealth
		and os.clock() - lastHurt >= Soldier.regenDelaySeconds
		and not character:GetAttribute("Downed")
	then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + Soldier.regenPerSecond * dt)
	end
end
