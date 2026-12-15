--!strict
-- Stations: everything in a Last Bastion town that soldiers spend points on or work with.
--   Gates between districts (opening one unlocks the district, its breaches and its wards)
--   Barricades in the town wall (giants tear planks off; soldiers rebuild them for points)
--   Wall-buys (a gun, or ammo for it), tonic dispensers, the Boiler Power lever, the Aether
--   Forge (upgrades the gun in your hands) and the Fortune Crate (a random gun)
-- Every station is a ProximityPrompt; the server checks points and state on each use.
-- Clients rewrite the prompt text for their own soldier (Buy or Ammo, Forge or Collect).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Bastion = require(ReplicatedStorage.Shared.Config.Bastion)
local Combat = require(ReplicatedStorage.Shared.Config.Combat)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.Parent.World.Build)
local Gear = require(script.Parent.Parent.Parent.World.Gear)
local Props = require(script.Parent.Parent.Parent.World.Props)

local Weapons: { [string]: any } = Combat.Weapons :: any
local Tonics: { [string]: any } = Bastion.Tonics :: any
local Effects = Bastion.TonicEffects

export type Record = {
	player: Player,
	combatant: any,
	points: number,
	tonics: { string },
	kills: number,
	downs: number,
	revives: number,
	selfRevives: number, -- Second Wind self-revives left this game (solo)
	repairEarned: number, -- points from rebuilding this round (capped)
	hitAt: { [any]: number }, -- giant -> last time a hit paid points
}

export type Ctx = {
	layout: any, -- the map's `bastion` section
	combat: any, -- CombatService
	record: (player: Player) -> Record?,
	canUse: (player: Player) -> boolean, -- alive, standing, battle on
	earn: (rec: Record, amount: number, reason: string) -> (),
	spend: (rec: Record, cost: number) -> boolean,
	notify: (player: Player, title: string, subtitle: string?) -> (),
	announce: (title: string, subtitle: string) -> (),
	solo: () -> boolean,
	onUnlocked: (zone: string) -> (),
	onGateOpened: (gateId: string) -> (),
	onPower: () -> (),
	now: () -> number,
}

export type Stations = {
	unlocked: { [string]: boolean },
	powered: () -> boolean,
	planksUp: (breach: any) -> number,
	tearPlank: (breach: any) -> (),
	rebuildAll: () -> (),
	applyTonics: (rec: Record) -> (),
	maxHealth: (player: Player) -> number,
	stop: () -> (),
}

local PROMPT_KEY = Enum.KeyCode.G
local PROMPT_PAD = Enum.KeyCode.DPadUp

local function makePrompt(
	part: BasePart,
	action: string,
	object: string,
	hold: number?,
	distance: number?
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold or 0
	prompt.MaxActivationDistance = distance or 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = PROMPT_KEY
	prompt.GamepadKeyCode = PROMPT_PAD
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = part
	return prompt
end

local function tween(instance: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	local t = TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), goal)
	t:Play()
	return t
end

local function pick(pool: { any }, rng: Random, skip: (string) -> boolean): string?
	local total = 0
	for _, entry in pool do
		if not skip(entry.id) then
			total += entry.weight
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	for _, entry in pool do
		if not skip(entry.id) then
			roll -= entry.weight
			if roll <= 0 then
				return entry.id
			end
		end
	end
	return nil
end

-- An invisible anchored part to hang a floating weapon display off.
local function displayAnchor(parent: Instance, cframe: CFrame): Part
	local anchor =
		Build.part(parent, Vector3.new(0.4, 0.4, 0.4), cframe, Palette.Soot, Enum.Material.SmoothPlastic)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	return anchor
end

return function(ctx: Ctx): Stations
	local layout = ctx.layout
	local rng = Random.new()
	local connections: { RBXScriptConnection } = {}
	local cleanup: { Instance } = {}
	local alive = true -- false once the match stops (delayed callbacks bail out)
	local unlocked: { [string]: boolean } = { [layout.startZone] = true }
	local power = false
	local planks: { [any]: number } = {}

	local function on(prompt: ProximityPrompt, handler: (Player, Record) -> ())
		table.insert(
			connections,
			prompt.Triggered:Connect(function(player: Player)
				local rec = ctx.record(player)
				if alive and rec and ctx.canUse(player) then
					handler(player, rec)
				end
			end)
		)
	end

	-- Wards lift once both districts on either side are open.
	local function refreshWards()
		for _, ward in layout.wards do
			local open = unlocked[ward.zones[1]] and unlocked[ward.zones[2]]
			for _, part in ward.parts do
				part.CanCollide = not open
			end
		end
	end

	local function unlock(zone: string)
		if unlocked[zone] then
			return
		end
		unlocked[zone] = true
		refreshWards()
		ctx.onUnlocked(zone)
	end

	-- Gates ---------------------------------------------------------------------------------
	for _, gate in layout.gates do
		local prompt = makePrompt(gate.prompt, `Open · {gate.price}`, gate.label, 0, 12)
		on(prompt, function(player, rec)
			if not prompt.Enabled then
				return
			end
			if not ctx.spend(rec, gate.price) then
				ctx.notify(player, "Not enough points", `{gate.label} costs {gate.price}`)
				return
			end
			prompt.Enabled = false
			for i, leaf in gate.leaves do
				tween(leaf, 1.4, { CFrame = gate.hinges[i] }, Enum.EasingStyle.Back)
			end
			ctx.onGateOpened(gate.id)
			for _, zone in gate.zones do
				unlock(zone)
			end
			ctx.announce(`{gate.label} opened`, `by {player.DisplayName}`)
		end)
	end
	refreshWards()
	-- Iron bands ride on the gate leaves; only the leaves themselves should block.
	for _, part in layout.town:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "GateBand" then
			part.CanCollide = false
		end
	end

	-- Barricades -----------------------------------------------------------------------------
	local function setPlank(breach: any, index: number, up: boolean)
		local plank: BasePart = breach.planks[index]
		local home: CFrame = breach.plankHome[index]
		if up then
			plank.CFrame = home * CFrame.new(0, 0, 3) -- swings in from just inside
			plank.Transparency = 0
			tween(plank, 0.25, { CFrame = home }, Enum.EasingStyle.Back)
		else
			local away = (breach.outside - breach.inside).Unit
			tween(plank, 0.45, {
				CFrame = CFrame.new(home.Position + away * 9 + Vector3.new(0, -2, 0))
					* CFrame.Angles(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)),
				Transparency = 1,
			})
		end
	end

	for _, breach in layout.breaches do
		planks[breach] = #breach.planks
		for _, plank in breach.planks do
			plank.CanQuery = false -- decoration only: never in the way of rays
		end
		local prompt = makePrompt(breach.prompt, "Rebuild", "Barricade", Bastion.plankRepairSeconds, 10)
		prompt.Enabled = false
		breach.repairPrompt = prompt
		on(prompt, function(_player, rec)
			local count = planks[breach]
			if count >= #breach.planks then
				return
			end
			count += 1
			planks[breach] = count
			setPlank(breach, count, true)
			prompt.Enabled = count < #breach.planks
			if rec.repairEarned < Bastion.Points.repairCapPerRound then
				local amount =
					math.min(Bastion.Points.repairPlank, Bastion.Points.repairCapPerRound - rec.repairEarned)
				rec.repairEarned += amount
				ctx.earn(rec, amount, "Rebuild")
			end
		end)
	end

	local function planksUp(breach: any): number
		return planks[breach] or 0
	end

	local function tearPlank(breach: any)
		local count = planks[breach] or 0
		if count <= 0 then
			return
		end
		setPlank(breach, count, false)
		planks[breach] = count - 1
		breach.repairPrompt.Enabled = unlocked[breach.zone] == true
	end

	local function rebuildAll()
		for _, breach in layout.breaches do
			for i = (planks[breach] or 0) + 1, #breach.planks do
				setPlank(breach, i, true)
			end
			planks[breach] = #breach.planks
			breach.repairPrompt.Enabled = false
		end
	end

	-- Tonics -----------------------------------------------------------------------------------
	local function has(rec: Record, tonic: string): boolean
		return table.find(rec.tonics, tonic) ~= nil
	end

	local function maxHealth(player: Player): number
		local rec = ctx.record(player)
		local base = Combat.Soldier.maxHealth
		return if rec and has(rec, "Ironhide") then Effects.ironhideHealth else base
	end

	-- Puts a soldier's tonics into effect: attributes the client and CombatService read, and
	-- their health pool.
	local function applyTonics(rec: Record)
		local player = rec.player
		player:SetAttribute("Tonics", table.concat(rec.tonics, ","))
		player:SetAttribute("ReloadMult", if has(rec, "Quickhand") then Effects.quickhandReload else nil)
		player:SetAttribute(
			"FireRateMult",
			if has(rec, "Hammerfall") then Effects.hammerfallFireRate else nil
		)
		player:SetAttribute("SprintMult", if has(rec, "Fleetfoot") then Effects.fleetfootSpeed else nil)
		player:SetAttribute("SteamMult", if has(rec, "Bellows") then Effects.bellowsSteam else nil)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			local max = maxHealth(player)
			-- Gaining Ironhide tops you up; losing it trims the excess.
			local gained = max > humanoid.MaxHealth
			humanoid.MaxHealth = max
			if gained or humanoid.Health > max then
				humanoid.Health = max
			end
		end
	end

	for _, station in layout.tonics do
		local tonic = Tonics[station.tonic]
		local light = station.glass:FindFirstChildOfClass("PointLight")
		local function lit(glowing: boolean)
			station.glass.Material = if glowing then Enum.Material.Neon else Enum.Material.Glass
			station.glass.Transparency = if glowing then 0.35 else 0.2
			if light then
				light.Brightness = if glowing then 1.6 else 0
			end
		end
		lit(not tonic.needsPower)
		station.lit = lit
		local prompt = makePrompt(station.part, `Drink · {tonic.price}`, tonic.displayName, 0.3)
		on(prompt, function(player, rec)
			if tonic.needsPower and not power then
				ctx.notify(player, "No power", "Light the Boiler in the Old Keep first")
				return
			end
			if has(rec, station.tonic) then
				ctx.notify(player, `You already have {tonic.displayName}`)
				return
			end
			if #rec.tonics >= Bastion.maxTonics then
				ctx.notify(player, "You can't hold more tonics", `{Bastion.maxTonics} at most`)
				return
			end
			if station.tonic == "SecondWind" and ctx.solo() and rec.selfRevives <= 0 then
				ctx.notify(
					player,
					"No Second Wind left",
					`Alone, it works {Bastion.soloSelfRevives} times a game`
				)
				return
			end
			local price = if tonic.soloPrice and ctx.solo() then tonic.soloPrice else tonic.price
			if not ctx.spend(rec, price) then
				ctx.notify(player, "Not enough points", `{tonic.displayName} costs {price}`)
				return
			end
			table.insert(rec.tonics, station.tonic)
			applyTonics(rec)
			ctx.notify(player, tonic.displayName, tonic.blurb)
		end)
	end

	-- Wall-buys ----------------------------------------------------------------------------------
	for _, buy in layout.wallBuys do
		local weapon = Weapons[buy.weaponId]
		local ammoPrice = math.floor(buy.price / 2)
		local prompt = makePrompt(buy.part, `Buy · {buy.price}`, weapon.displayName, 0.25)
		prompt:SetAttribute("WeaponId", buy.weaponId)
		prompt:SetAttribute("Price", buy.price)
		prompt:SetAttribute("AmmoPrice", ammoPrice)
		prompt:SetAttribute("ForgedAmmoPrice", Bastion.forgedAmmoPrice)
		on(prompt, function(player, rec)
			local combat = ctx.combat
			local forgedId = `{buy.weaponId}Forged`
			local owned = if combat:HasWeapon(player, buy.weaponId)
				then buy.weaponId
				elseif combat:HasWeapon(player, forgedId) then forgedId
				else nil
			if owned then
				if weapon.kind ~= "Gun" then
					ctx.notify(player, `You already carry the {weapon.displayName}`)
					return
				end
				if not combat:NeedsAmmo(player, owned) then
					ctx.notify(player, "Your ammo is full")
					return
				end
				local price = if owned == forgedId then Bastion.forgedAmmoPrice else ammoPrice
				if not ctx.spend(rec, price) then
					ctx.notify(player, "Not enough points", `Ammo costs {price}`)
					return
				end
				combat:RefillAmmo(player, owned)
				return
			end
			if not ctx.spend(rec, buy.price) then
				ctx.notify(player, "Not enough points", `{weapon.displayName} costs {buy.price}`)
				return
			end
			combat:GiveWeapon(player, buy.weaponId, Bastion.maxGuns)
		end)
	end

	-- Boiler Power -------------------------------------------------------------------------------
	local station = layout.power
	local powerPrompt = makePrompt(station.part, "Light the Boiler", "Boiler Power", 1, 10)
	on(powerPrompt, function(player, _rec)
		if power then
			return
		end
		power = true
		powerPrompt.Enabled = false
		tween(
			station.lever,
			0.6,
			{ CFrame = station.lever.CFrame * CFrame.Angles(math.rad(70), 0, 0) },
			Enum.EasingStyle.Back
		)
		station.firebox.Material = Enum.Material.Neon
		station.firebox.Color = Palette.Glow
		Build.light(station.firebox, Palette.Glow, 24, 2)
		local steam = Build.smoke(station.boiler, Palette.Steam, 12, 6)
		table.insert(cleanup, steam)
		Props.setLamps(layout.town, true)
		for _, tonic in layout.tonics do
			tonic.lit(true)
		end
		ctx.onPower()
		ctx.announce("The Boiler is lit", `{player.DisplayName} brought the power on. Skyhook Rigs are live!`)
	end)

	-- Aether Forge -------------------------------------------------------------------------------
	local forge = layout.forge
	local forgeAnchor = displayAnchor(layout.town, forge.display)
	table.insert(cleanup, forgeAnchor)
	local forgePrompt = makePrompt(forge.part, `Forge · {Bastion.forgePrice}`, "Aether Forge", 0.4)
	forgePrompt:SetAttribute("Price", Bastion.forgePrice)
	local forgeState: { busy: boolean, owner: Player?, weaponId: string?, display: Model?, token: number } =
		{ busy = false, owner = nil, weaponId = nil, display = nil, token = 0 }

	local function forgeReset()
		forgeState.busy = false
		forgeState.owner = nil
		forgeState.weaponId = nil
		if forgeState.display then
			forgeState.display:Destroy()
			forgeState.display = nil
		end
		forgePrompt.ActionText = `Forge · {Bastion.forgePrice}`
		forgePrompt:SetAttribute("Owner", nil)
		forgePrompt:SetAttribute("Ready", false)
	end

	on(forgePrompt, function(player, rec)
		local combat = ctx.combat
		if forgeState.busy then
			if forgeState.owner == player and forgeState.weaponId and forgePrompt:GetAttribute("Ready") then
				local id = forgeState.weaponId :: string
				forgeReset()
				combat:GiveWeapon(player, id, Bastion.maxGuns)
				ctx.notify(player, Weapons[id].displayName, "Forged in Aether")
			else
				ctx.notify(player, "The Forge is busy")
			end
			return
		end
		if not power then
			ctx.notify(player, "No power", "Light the Boiler first")
			return
		end
		local held: string = combat:Equipped(player)
		local weapon = Weapons[held]
		local forgedId = `{held}Forged`
		if not weapon or weapon.kind ~= "Gun" or weapon.forged or not Weapons[forgedId] then
			ctx.notify(
				player,
				"Hold a gun to forge it",
				if weapon and weapon.forged then "It's already forged" else nil
			)
			return
		end
		if not ctx.spend(rec, Bastion.forgePrice) then
			ctx.notify(player, "Not enough points", `Forging costs {Bastion.forgePrice}`)
			return
		end
		combat:TakeWeapon(player, held)
		forgeState.busy = true
		forgeState.owner = player
		forgeState.weaponId = forgedId
		forgeState.token += 1
		local token = forgeState.token
		forgePrompt.ActionText = "Forging..."
		forgePrompt:SetAttribute("Owner", player.UserId)
		forgeState.display = Gear.display(held, forgeAnchor, forge.display, layout.town)
		task.delay(Bastion.forgeSeconds, function()
			if not alive or forgeState.token ~= token then
				return
			end
			if forgeState.display then
				forgeState.display:Destroy()
			end
			forgeState.display = Gear.display(
				forgedId,
				forgeAnchor,
				forge.display * CFrame.Angles(0, math.pi / 2, 0),
				layout.town
			)
			forgePrompt.ActionText = "Collect"
			forgePrompt:SetAttribute("Ready", true)
			task.delay(Bastion.forgeCollectSeconds, function()
				if alive and forgeState.token == token and forgeState.busy then
					forgeReset()
				end
			end)
		end)
	end)

	-- Fortune Crate ------------------------------------------------------------------------------
	local crate = layout.crate
	local crateAnchor = displayAnchor(layout.town, crate.display)
	table.insert(cleanup, crateAnchor)
	local cratePrompt = makePrompt(crate.part, `Open · {Bastion.fortuneCratePrice}`, "Fortune Crate", 0.3)
	cratePrompt:SetAttribute("Price", Bastion.fortuneCratePrice)
	local lidHome: CFrame = crate.lid.CFrame
	local crateState: { busy: boolean, owner: Player?, weaponId: string?, display: Model?, token: number } =
		{ busy = false, owner = nil, weaponId = nil, display = nil, token = 0 }

	local function crateShow(id: string?)
		if crateState.display then
			crateState.display:Destroy()
			crateState.display = nil
		end
		if id then
			crateState.display = Gear.display(id, crateAnchor, crate.display, layout.town)
		end
	end

	local function crateReset()
		crateState.busy = false
		crateState.owner = nil
		crateState.weaponId = nil
		crateShow(nil)
		tween(crate.lid, 0.4, { CFrame = lidHome })
		cratePrompt.ActionText = `Open · {Bastion.fortuneCratePrice}`
		cratePrompt:SetAttribute("Owner", nil)
		cratePrompt:SetAttribute("Ready", false)
	end

	on(cratePrompt, function(player, rec)
		local combat = ctx.combat
		if crateState.busy then
			if crateState.owner == player and crateState.weaponId and cratePrompt:GetAttribute("Ready") then
				local id = crateState.weaponId :: string
				crateReset()
				combat:GiveWeapon(player, id, Bastion.maxGuns)
			else
				ctx.notify(player, "The crate is in use")
			end
			return
		end
		local function carried(id: string): boolean
			return combat:HasWeapon(player, id) or combat:HasWeapon(player, `{id}Forged`)
		end
		local final = pick(Bastion.FortunePool :: any, rng, carried)
		if not final then
			ctx.notify(player, "Nothing left in the crate for you")
			return
		end
		if not ctx.spend(rec, Bastion.fortuneCratePrice) then
			ctx.notify(player, "Not enough points", `The crate costs {Bastion.fortuneCratePrice}`)
			return
		end
		crateState.busy = true
		crateState.owner = player
		crateState.token += 1
		local token = crateState.token
		cratePrompt.ActionText = "..."
		cratePrompt:SetAttribute("Owner", player.UserId)
		tween(
			crate.lid,
			0.5,
			{ CFrame = lidHome * CFrame.new(0, 1.5, 1.6) * CFrame.Angles(math.rad(-100), 0, 0) }
		)
		task.spawn(function()
			-- Guns flick past faster, then slower, before it settles.
			local elapsed = 0
			local step = 0.08
			while elapsed < Bastion.fortuneCrateSeconds do
				if not alive or crateState.token ~= token then
					return
				end
				local entry = (Bastion.FortunePool :: any)[rng:NextInteger(1, #Bastion.FortunePool)]
				crateShow(entry.id)
				task.wait(step)
				elapsed += step
				step = math.min(step * 1.12, 0.5)
			end
			if not alive or crateState.token ~= token then
				return
			end
			crateState.weaponId = final
			crateShow(final)
			cratePrompt.ActionText = "Take"
			cratePrompt:SetAttribute("Ready", true)
			ctx.notify(player, Weapons[final].displayName, "Take it from the crate")
			task.delay(Bastion.fortuneCrateCollectSeconds, function()
				if alive and crateState.token == token and crateState.busy then
					crateReset()
				end
			end)
		end)
	end)

	return {
		unlocked = unlocked,
		powered = function(): boolean
			return power
		end,
		planksUp = planksUp,
		tearPlank = tearPlank,
		rebuildAll = rebuildAll,
		applyTonics = applyTonics,
		maxHealth = maxHealth,
		stop = function()
			alive = false
			for _, connection in connections do
				connection:Disconnect()
			end
			for _, instance in cleanup do
				instance:Destroy()
			end
			if forgeState.display then
				forgeState.display:Destroy()
			end
			if crateState.display then
				crateState.display:Destroy()
			end
		end,
	}
end
