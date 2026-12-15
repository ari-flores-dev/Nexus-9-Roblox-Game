--!strict
-- WeaponController: your loadout. In the PvP modes it's your class kit (1 primary, 2 Kestrel
-- Pistol, 3 Blast Pikes, 4 Rig Sabres); in Last Bastion it's whatever you've bought. The server
-- sends the loadout and ammo (LoadoutSync) on every spawn and change. 1-4 pick a slot, the
-- mouse wheel or gamepad Y cycles, F slashes with the sabres from any weapon. Shots are drawn
-- right away on this client and sent to CombatService, which decides what they hit.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Effects = require(script.Parent.Parent.Effects)

local Weapons: { [string]: any } = Combat.Weapons :: any
-- The current class loadout (slot order). Replaced on every spawn.
local Loadout: { string } = Combat.Loadout :: any
local Blade = Combat.Blade
local player = Players.LocalPlayer
local rng = Random.new()

type Ammo = { magazine: number, reserve: number }

local WeaponController = {
	equipped = Combat.DefaultWeapon,
	ammo = {} :: { [string]: Ammo },
	reloading = false,
	triggerHeld = false,
	firedThisPress = false, -- semi-automatic weapons fire once per click
	lastShot = 0,
	lastMelee = 0,
	slashFlip = false,
	reloadToken = 0,
}
type Self = typeof(WeaponController)

-- The looping upper-body hold for a weapon.
local function holdOf(weaponId: string): string?
	local weapon = Weapons[weaponId]
	return weapon and weapon.hold
end

-- Tonic multipliers (Last Bastion) the server puts on the player.
local function multiplier(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then math.clamp(value, 0.3, 1) else 1
end

local function downed(): boolean
	return player:GetAttribute("Downed") == true
end

local lastSync = 0 -- when the server last sent the loadout

local controllers: { [string]: any }
local remotes: { [string]: RemoteEvent } = {}

local function spread(direction: Vector3, degrees: number): Vector3
	local angle = math.rad(degrees) * math.sqrt(rng:NextNumber())
	local roll = rng:NextNumber() * math.pi * 2
	local frame = CFrame.lookAt(Vector3.zero, direction)
	return (frame * CFrame.Angles(0, 0, roll) * CFrame.Angles(angle, 0, 0)).LookVector
end

local function character(): (Model?, BasePart?)
	local model = player.Character
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if model and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return model, root
	end
	return nil, nil
end

local function muzzleOf(model: Model, weaponId: string): Vector3?
	local weapon = model:FindFirstChild(weaponId, true)
	local muzzle = weapon and weapon:FindFirstChild("Muzzle", true)
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	return nil
end

local function classLoadout(): ({ string }, any)
	local class = (Classes.ById :: any)[player:GetAttribute("Class") or Classes.Default]
		or (Classes.ById :: any)[Classes.Default]
	return class.loadout, class
end

local function freshAmmo(): { [string]: Ammo }
	local class
	Loadout, class = classLoadout()
	local ammo = {}
	for _, id in Loadout do
		local weapon = Weapons[id]
		local reserve = if id == "BlastPikes" then class.pikeReserve or weapon.reserve else weapon.reserve
		ammo[id] = { magazine = weapon.magazine or 0, reserve = reserve or math.huge }
	end
	return ammo
end

function WeaponController.Loadout(_self: Self): { string }
	return Loadout
end

function WeaponController.Current(self: Self): any
	return Weapons[self.equipped]
end

function WeaponController.CurrentSpread(self: Self): number
	local weapon = self:Current()
	if weapon.kind ~= "Gun" then
		return 0.6
	end
	local degrees = if controllers.CameraController:IsAiming()
		then weapon.aimSpreadDegrees
		else weapon.hipSpreadDegrees
	if controllers.RigController:IsFlying() then
		degrees *= Combat.Rig.airborneSpreadMultiplier
	end
	return degrees
end

function WeaponController._refreshHud(self: Self)
	local weapon = self:Current()
	local ui = controllers.UIController
	local ammo = self.ammo[self.equipped]
	if weapon.kind == "Blade" or not ammo then
		ui:SetAmmo("", false)
	elseif ammo.reserve ~= math.huge then
		ui:SetAmmo(`{ammo.magazine} / {ammo.reserve}`, ammo.magazine == 0)
	else
		ui:SetAmmo(`{ammo.magazine} / {weapon.magazine}`, ammo.magazine <= math.max(1, weapon.magazine // 4))
	end
	ui:SetWeapon(table.find(Loadout, self.equipped) or 1, weapon.displayName)
end

function WeaponController.Equip(self: Self, weaponId: string)
	if weaponId == self.equipped or not Weapons[weaponId] or not self.ammo[weaponId] then
		return
	end
	if downed() and weaponId ~= "KestrelPistol" then
		return
	end
	self.equipped = weaponId
	self.reloadToken += 1 -- switching cancels a reload
	self.reloading = false
	self.firedThisPress = true -- don't fire on the click that might still be held
	controllers.UIController:SetReloading(false)
	controllers.CameraController.aimFov = self:Current().aimFov or Combat.Camera.aimFov
	remotes.EquipWeapon:FireServer(weaponId)
	controllers.AnimationController:Stop("Reload")
	controllers.AnimationController:SetGroup("hold", holdOf(weaponId))
	self:_refreshHud()
end

function WeaponController.Cycle(self: Self, step: number)
	if #Loadout == 0 then
		return
	end
	local index = table.find(Loadout, self.equipped) or 1
	self:Equip(Loadout[(index - 1 + step) % #Loadout + 1])
end

function WeaponController.Reload(self: Self)
	local weapon = self:Current()
	local ammo = self.ammo[self.equipped]
	if
		self.reloading
		or not ammo
		or not weapon.magazine
		or ammo.magazine >= weapon.magazine
		or ammo.reserve <= 0
	then
		return
	end
	local seconds = weapon.reloadSeconds * multiplier("ReloadMult")
	self.reloading = true
	self.reloadToken += 1
	local token = self.reloadToken
	local weaponId = self.equipped
	remotes.Reload:FireServer(weaponId)
	controllers.AnimationController:Play("Reload", 0.1, 1 / seconds)
	controllers.UIController:SetReloading(true)
	task.delay(seconds, function()
		if self.reloadToken == token then
			local take = math.min(weapon.magazine - ammo.magazine, ammo.reserve)
			ammo.magazine += take
			ammo.reserve -= take
			self.reloading = false
			controllers.UIController:SetReloading(false)
			self:_refreshHud()
		end
	end)
end

-- Spends one round. Returns false when the weapon can't fire right now.
function WeaponController._spend(self: Self, weapon: any): boolean
	if self.reloading then
		return false
	end
	local now = os.clock()
	if now - self.lastShot < weapon.fireInterval * multiplier("FireRateMult") then
		return false
	end
	local ammo = self.ammo[self.equipped]
	if not ammo then
		return false
	end
	if ammo.magazine <= 0 then
		self:Reload()
		return false
	end
	self.lastShot = now
	ammo.magazine -= 1
	return true
end

function WeaponController._afterShot(self: Self, weapon: any)
	controllers.CameraController:AddRecoil(weapon.recoilDegrees)
	controllers.UIController:KickCrosshair()
	self:_refreshHud()
	local ammo = self.ammo[self.equipped]
	if ammo and ammo.magazine <= 0 then
		self:Reload()
	end
end

function WeaponController._fireGun(self: Self, model: Model, weapon: any)
	if not self:_spend(weapon) then
		return
	end
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local pellets = weapon.pellets or 1
	local directions: { Vector3 } = {}
	for _ = 1, pellets do
		table.insert(directions, spread(camera.CFrame.LookVector, self:CurrentSpread()))
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { model }
	local effects = workspace:FindFirstChild("Effects")
	if effects then
		table.insert(exclude, effects)
	end
	params.FilterDescendantsInstances = exclude
	local from = muzzleOf(model, self.equipped) or origin
	for i, direction in directions do
		local hit = workspace:Raycast(origin, direction * weapon.range, params)
		local endPosition = if hit then hit.Position else origin + direction * weapon.range
		if i <= 3 then
			Effects.tracer(from, endPosition)
		end
		if hit then
			Effects.impact(hit.Position, Palette.Steam)
		end
	end
	Effects.muzzleFlash(from)
	remotes.FireWeapon:FireServer(self.equipped, origin, if pellets > 1 then directions else directions[1])
	self:_afterShot(weapon)
end

function WeaponController._firePike(self: Self, model: Model, weapon: any)
	if not self:_spend(weapon) then
		return
	end
	local camera = workspace.CurrentCamera
	local from = muzzleOf(model, self.equipped)
	if from then
		Effects.muzzleFlash(from)
	end
	remotes.FirePike:FireServer(camera.CFrame.Position, camera.CFrame.LookVector)
	self:_afterShot(weapon)
end

function WeaponController.Slash(self: Self)
	local _, root = character()
	if not root or downed() then
		return
	end
	local now = os.clock()
	if now - self.lastMelee < Blade.cooldownSeconds then
		return
	end
	self.lastMelee = now
	self.slashFlip = not self.slashFlip
	local look = workspace.CurrentCamera.CFrame.LookVector
	Effects.slash(root, look, self.slashFlip)
	controllers.AnimationController:Play(if self.slashFlip then "SabreSlashB" else "SabreSlashA", 0.05)
	remotes.Melee:FireServer(look)
end

function WeaponController._step(self: Self)
	-- Keep the weapon hold playing (it restarts after respawns and once animations load).
	local anims = controllers.AnimationController
	local hold = holdOf(self.equipped)
	if hold and anims.groups.hold ~= hold and anims:Has(hold) then
		anims:SetGroup("hold", hold)
	end
	if not self.triggerHeld then
		return
	end
	local model = character()
	if not model then
		return
	end
	local weapon = self:Current()
	if weapon.kind == "Blade" then
		self:Slash() -- hold to keep slashing
		return
	end
	if not weapon.automatic and self.firedThisPress then
		return
	end
	local before = self.lastShot
	if weapon.kind == "Pike" then
		self:_firePike(model, weapon)
	else
		self:_fireGun(model, weapon)
	end
	if self.lastShot ~= before then
		self.firedThisPress = true
	end
end

function WeaponController.Init(_self: Self, all: { [string]: any })
	controllers = all
	for _, name in { "EquipWeapon", "FireWeapon", "FirePike", "Reload", "Melee" } do
		remotes[name] = Net.event(name)
	end
end

function WeaponController.Start(self: Self)
	self.ammo = freshAmmo()

	ContextActionService:BindAction("Fire", function(_, state)
		self.triggerHeld = state == Enum.UserInputState.Begin
		if self.triggerHeld then
			self.firedThisPress = false
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)

	ContextActionService:BindAction("Aim", function(_, state)
		controllers.CameraController:SetAiming(state == Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2)

	ContextActionService:BindAction("Reload", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:Reload()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.R, Enum.KeyCode.ButtonX)

	ContextActionService:BindAction("QuickSlash", function(_, state)
		if state == Enum.UserInputState.Begin then
			self:Slash()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonR3)

	local slotKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }
	ContextActionService:BindAction(
		"SelectWeapon",
		function(_, state, input: InputObject)
			if state == Enum.UserInputState.Begin then
				if input.KeyCode == Enum.KeyCode.ButtonY then
					self:Cycle(1)
				else
					local slot = table.find(slotKeys, input.KeyCode)
					if slot and Loadout[slot] then
						self:Equip(Loadout[slot])
					end
				end
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.ButtonY
	)

	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			self:Cycle(if input.Position.Z > 0 then -1 else 1)
		end
	end)

	Net.event("HitConfirmed").OnClientEvent:Connect(function(kind: string, amount: number, position: Vector3)
		controllers.UIController:ShowHit(kind, amount)
		local color = if string.find(kind, "Core") then Palette.Glow else Palette.Parchment
		Effects.impact(position, color)
	end)

	Net.event("ShotFired").OnClientEvent:Connect(function(_shooter: Player, from: Vector3, to: Vector3)
		Effects.tracer(from, to)
		Effects.muzzleFlash(from)
	end)

	Net.event("AmmoSync").OnClientEvent:Connect(function(weaponId: string, magazine: number, reserve: number)
		local ammo = self.ammo[weaponId]
		if ammo then
			local refilled = reserve > ammo.reserve
			ammo.reserve = reserve
			ammo.magazine = math.max(ammo.magazine, magazine)
			if refilled then
				controllers.UIController:Notice("Blast Pikes restocked")
			end
			self:_refreshHud()
		end
	end)

	-- The server's word on the loadout: slot order, ammo (-1 reserve: unlimited) and the weapon
	-- in hand. Sent on every spawn, purchase, refill, forge and down.
	Net.event("LoadoutSync").OnClientEvent
		:Connect(function(list: { string }, ammoList: { [string]: { number } }, equipped: string)
			lastSync = os.clock()
			local ammo: { [string]: Ammo } = {}
			for id, entry in ammoList do
				ammo[id] = { magazine = entry[1], reserve = if entry[2] < 0 then math.huge else entry[2] }
			end
			if self.reloading then
				-- The server already finished this reload when it started; take its numbers.
				self.reloadToken += 1
				self.reloading = false
				controllers.UIController:SetReloading(false)
			end
			Loadout = if downed() then { "KestrelPistol" } else table.clone(list)
			self.ammo = ammo
			local wanted = if downed() then "KestrelPistol" else equipped
			if wanted ~= self.equipped then
				self.equipped = ""
				self:Equip(wanted)
			end
			controllers.UIController:SetSlots(Loadout)
			self:_refreshHud()
		end)

	player.CharacterAdded:Connect(function()
		self.reloadToken += 1
		self.reloading = false
		self.triggerHeld = false
		controllers.UIController:SetReloading(false)
		if os.clock() - lastSync < 2 then
			return -- the server's loadout for this spawn already arrived
		end
		self.ammo = freshAmmo()
		self.equipped = "" -- forces Equip to run
		self:Equip(Loadout[1])
		controllers.UIController:SetSlots(Loadout)
	end)
	controllers.CameraController.aimFov = self:Current().aimFov
	self:_refreshHud()

	RunService.Heartbeat:Connect(function()
		self:_step()
	end)
end

return WeaponController
