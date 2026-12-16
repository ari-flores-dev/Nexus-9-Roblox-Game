--!strict
-- Payload: the Iron Dominion escort the Boiler Wagon, a steam tractor hauling a charge, down
-- the map's route; the Brass Concord stop it. Attackers within pushRadius move it (more of them
-- push faster), any defender nearby stops it, and if no attacker has been near it for a while
-- it rolls back toward the last checkpoint. Each checkpoint adds time and moves both spawns.
-- The attackers win at the end of the route; the defenders win when the clock runs out (with
-- overtime while attackers are still at the wagon).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Match = require(ReplicatedStorage.Shared.Config.Match)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)
local Palette = require(ReplicatedStorage.Shared.Palette)
local Build = require(script.Parent.Parent.World.Build)
local Soldiers = require(script.Parent.Parent.Match.Soldiers)
local Types = require(script.Parent.Types)

local Tuning = Modes.Payload
local M = Enum.Material

-- The wagon, built facing -Z around its own origin on the ground.
local function buildWagon(parent: Instance): (Model, BasePart, BasePart)
	local model = Build.model("BoilerWagon", parent)
	local base = Build.part(
		model,
		Vector3.new(9, 1.4, 16),
		CFrame.new(0, 2.6, 0),
		Palette.Gunmetal,
		M.Metal,
		{ Name = "Chassis" }
	)
	model.PrimaryPart = base
	local function add(
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local part = Build.part(model, size, cframe, color, material)
		if shape then
			part.Shape = shape
		end
		return part
	end
	-- Wheels.
	for _, x in { -4.6, 4.6 } do
		for _, z in { -5, 0, 5 } do
			add(
				Vector3.new(1, 4.2, 4.2),
				CFrame.new(x, 2.1, z),
				Palette.Iron,
				M.Metal,
				Enum.PartType.Cylinder
			)
			add(
				Vector3.new(1.1, 1.4, 1.4),
				CFrame.new(x, 2.1, z),
				Palette.Brass,
				M.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
	-- Boiler barrel with brass bands, a smokestack and a glowing firebox at the back.
	add(
		Vector3.new(10, 6.4, 6.4),
		CFrame.new(0, 6.6, -2) * CFrame.Angles(0, math.pi / 2, 0),
		Palette.Iron,
		M.CorrodedMetal,
		Enum.PartType.Cylinder
	)
	for _, z in { -6, -2, 2 } do
		add(
			Vector3.new(0.6, 6.8, 6.8),
			CFrame.new(0, 6.6, z) * CFrame.Angles(0, math.pi / 2, 0),
			Palette.Brass,
			M.Metal,
			Enum.PartType.Cylinder
		)
	end
	local stack = add(
		Vector3.new(6, 2, 2),
		CFrame.new(0, 12, -5.5) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Soot,
		M.Metal,
		Enum.PartType.Cylinder
	)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(3, 0, 0)
	top.Parent = stack
	local smoke = Build.smoke(top, Color3.fromRGB(80, 74, 72), 6, 6)
	smoke.EmissionDirection = Enum.NormalId.Right
	add(Vector3.new(7, 7, 5), CFrame.new(0, 6.8, 5.2), Palette.DarkBrass, M.Metal)
	local firebox = add(Vector3.new(3.6, 2.4, 0.4), CFrame.new(0, 5.2, 7.8), Palette.Glow, M.Neon)
	Build.light(firebox, Palette.Glow, 18, 1.6)
	-- The charge: a crate of glowing Aether shells lashed on top.
	local charge = add(Vector3.new(4, 2.4, 3), CFrame.new(0, 11, 2), Palette.Wood, M.WoodPlanks)
	add(Vector3.new(3.4, 0.4, 2.4), CFrame.new(0, 12.4, 2), Palette.Aether, M.Neon)
	-- A ring on the ground showing the push radius.
	local ring = Build.cylinder(
		model,
		0.2,
		Tuning.pushRadius * 2,
		CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2),
		Palette.Parchment,
		M.Neon,
		{ Name = "PushRing", CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 0.8 }
	)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= base then
			Build.weld(part, base)
		end
	end
	local _ = charge
	return model, base, ring
end

return function(host: Types.Host): Types.Mode
	local route = host.map.payload
	local path: { Vector3 } = route.path
	local checkpoints: { number } = route.checkpoints
	-- Distance along the route at every path point.
	local along: { number } = { 0 }
	for i = 2, #path do
		along[i] = along[i - 1] + (path[i] - path[i - 1]).Magnitude
	end
	local total = along[#path]
	local checkpointDistance: { number } = {}
	for i, index in checkpoints do
		checkpointDistance[i] = along[index]
	end

	local distance = 0
	local segment = 1 -- which stretch we are on (1 to #checkpoints)
	local lastPushAt = 0
	local overtime = false
	local status = "Held"
	local wagon: Model? = nil
	local base: BasePart? = nil
	local ring: BasePart? = nil
	local entry: Configuration? = nil
	local markers: { BasePart } = {}

	local function pointAt(d: number): (Vector3, Vector3)
		d = math.clamp(d, 0, total)
		for i = 2, #path do
			if d <= along[i] or i == #path then
				local span = along[i] - along[i - 1]
				local t = if span > 0 then (d - along[i - 1]) / span else 0
				local dir = (path[i] - path[i - 1])
				return path[i - 1]:Lerp(path[i], t), if dir.Magnitude > 0 then dir.Unit else Vector3.zAxis
			end
		end
		return path[1], Vector3.zAxis
	end

	local yawCurrent = 0
	local function place(dt: number)
		local position, dir = pointAt(distance)
		local yaw = math.atan2(-dir.X, -dir.Z)
		local diff = (yaw - yawCurrent + math.pi) % (2 * math.pi) - math.pi
		yawCurrent += diff * math.min(1, dt * 3)
		local b = base
		if b then
			b.CFrame = CFrame.new(position + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, yawCurrent, 0)
		end
	end

	local function headline()
		host.state:SetAttribute(
			"Headline",
			`PAYLOAD  ·  CHECKPOINT {math.min(segment, #checkpoints)}/{#checkpoints}  ·  {math.floor(
				distance / total * 100
			)}%`
		)
	end

	local function setStatus(newStatus: string, attackers: number, defenders: number)
		status = newStatus
		local e = entry
		if e then
			local position = pointAt(distance)
			e:SetAttribute("Position", position)
			e:SetAttribute("Progress", distance / total)
			e:SetAttribute("Status", newStatus)
			e:SetAttribute("AttackersIn", attackers)
			e:SetAttribute("DefendersIn", defenders)
		end
		local r = ring
		if r then
			r.Color = if newStatus == "Contested"
				then Palette.Parchment
				elseif newStatus == "Attacking" then Palette.Dominion
				elseif newStatus == "Recovering" then Palette.Concord
				else Palette.Parchment
			r.Transparency = if newStatus == "Held" then 0.85 else 0.6
		end
	end

	local mode: Types.Mode = {
		setup = function()
			wagon, base, ring = buildWagon(host.map.model)
			local e = Instance.new("Configuration")
			e.Name = "W"
			e:SetAttribute("Name", "Boiler Wagon")
			e:SetAttribute("Letter", "W")
			e:SetAttribute("Kind", "Payload")
			e:SetAttribute("Shown", true)
			e:SetAttribute("Active", true)
			e.Parent = host.objectives
			entry = e
			-- Checkpoint gates: brass arches over the route.
			for i, index in checkpoints do
				local p = path[index]
				local prev = path[math.max(1, index - 1)]
				local dir = (p - prev)
				local frame = CFrame.lookAt(p, p + (if dir.Magnitude > 0 then dir else Vector3.zAxis))
				local arch = Build.model(`Checkpoint{i}`, host.map.model)
				for _, x in { -10, 10 } do
					Build.part(
						arch,
						Vector3.new(1.4, 16, 1.4),
						frame * CFrame.new(x, 8, 0),
						Palette.Brass,
						M.Metal,
						{ CanCollide = false }
					)
				end
				local bar = Build.part(
					arch,
					Vector3.new(21.4, 1.4, 1.4),
					frame * CFrame.new(0, 16, 0),
					if i == #checkpoints then Palette.Dominion else Palette.Brass,
					M.Metal,
					{ CanCollide = false }
				)
				table.insert(markers, bar)
			end
			-- Rails along the route, so you can read where the wagon is going.
			for i = 2, #path do
				local a, b = path[i - 1], path[i]
				local mid = (a + b) / 2
				local frame = CFrame.lookAt(mid, b)
				for _, x in { -2.4, 2.4 } do
					Build.part(
						host.map.model,
						Vector3.new(0.5, 0.5, (b - a).Magnitude + 1),
						frame * CFrame.new(x, 0.5, 0),
						Palette.Iron,
						M.Metal,
						{ CanCollide = false }
					)
				end
			end
			distance = 0
			place(1)
			setStatus("Held", 0, 0)
			headline()
		end,

		begin = function()
			distance = 0
			segment = 1
			lastPushAt = host.now()
			host.setClock(Tuning.startSeconds)
			headline()
			host.event("Phase", "Payload", "The Dominion escort the Boiler Wagon. The Concord stop it")
		end,

		step = function(dt: number)
			place(dt)
		end,

		tick = function(dt: number)
			local wagonPos = pointAt(distance)
			local attackers, defenders = 0, 0
			for _, soldier in Soldiers.alive() do
				local offset = soldier.root.Position - wagonPos
				if
					Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.pushRadius
					and math.abs(offset.Y) < 20
				then
					if soldier.combatant.team == Match.Attackers then
						attackers += 1
					else
						defenders += 1
					end
				end
			end
			local floor = if segment > 1 then checkpointDistance[segment - 1] else 0
			if attackers > 0 then
				lastPushAt = host.now()
			end
			if attackers > 0 and defenders == 0 then
				local speed =
					math.min(1 + (attackers - 1) * Tuning.extraAttackerSpeed, Tuning.maxSpeedMultiplier)
				distance = math.min(total, distance + Tuning.speed * speed * dt)
				setStatus("Attacking", attackers, defenders)
			elseif attackers > 0 and defenders > 0 then
				setStatus("Contested", attackers, defenders)
			elseif host.now() - lastPushAt > Tuning.rollbackAfterSeconds and distance > floor then
				distance = math.max(floor, distance - Tuning.rollbackSpeed * dt)
				setStatus("Recovering", attackers, defenders)
			else
				setStatus("Held", attackers, defenders)
			end
			-- Checkpoints.
			local nextCheckpoint = checkpointDistance[segment]
			if nextCheckpoint and distance >= nextCheckpoint then
				if segment >= #checkpoints then
					host.endMatch(Match.Attackers, nil, "The Boiler Wagon reached its target")
					return
				end
				segment += 1
				overtime = false
				host.state:SetAttribute("Overtime", false)
				local bonus = Tuning.bonusSecondsPerCheckpoint
				host.setClock(math.max(0, host.clockLeft()) + bonus)
				host.event(
					"Phase",
					`Checkpoint {segment - 1} reached`,
					`+{bonus // 60}:{string.format("%02d", bonus % 60)} on the clock. Spawns move up`
				)
				local bar = markers[segment - 1]
				if bar then
					bar.Color = Palette.Dominion
					bar.Material = M.Neon
				end
			end
			headline()
			if host.clockLeft() <= 0 then
				if attackers > 0 then
					if not overtime then
						overtime = true
						host.state:SetAttribute("Overtime", true)
						host.event("Overtime", "Overtime", "Keep the wagon moving!")
					end
				else
					host.endMatch(Match.Defenders, nil, "The Concord stopped the Boiler Wagon")
				end
			end
		end,

		stop = function()
			local w = wagon
			if w then
				for _, part in w:GetDescendants() do
					if part:IsA("ParticleEmitter") then
						part.Enabled = false
					end
				end
			end
			local _ = status
		end,

		spawnArea = function(team: string)
			local spawns = route.spawns[math.min(segment, #route.spawns)]
			return spawns[team]
		end,

		activeObjectives = function()
			return { { id = "W", position = pointAt(distance), progress = distance / total } }
		end,

		defendBonus = function(killer: any, victim: any, position: Vector3): boolean
			if killer.team ~= Match.Defenders or victim.team ~= Match.Attackers then
				return false
			end
			local offset = position - pointAt(distance)
			return Vector3.new(offset.X, 0, offset.Z).Magnitude <= Tuning.pushRadius * 2.5
		end,
	}
	return mode
end
