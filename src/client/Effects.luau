--!strict
-- Client-only visual effects: bullet tracers, muzzle flashes and the Rivet Lance thrust.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Palette = require(ReplicatedStorage.Shared.Palette)

local Effects = {}

local function folder(): Instance
	return workspace:FindFirstChild("Effects") or workspace
end

local function effectPart(size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	part.Parent = folder()
	return part
end

local function fade(part: BasePart, seconds: number, goal: { [string]: any }?)
	local props: { [string]: any } = goal or {}
	props.Transparency = 1
	TweenService:Create(part, TweenInfo.new(seconds), props):Play()
	Debris:AddItem(part, seconds + 0.05)
end

function Effects.tracer(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.5 then
		return
	end
	local tracer = effectPart(
		Vector3.new(0.12, 0.12, length),
		CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2),
		Color3.fromRGB(255, 214, 150)
	)
	tracer.Transparency = 0.2
	fade(tracer, 0.09)
end

function Effects.muzzleFlash(at: Vector3)
	local flash = effectPart(Vector3.one * 0.7, CFrame.new(at), Palette.Glow)
	flash.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Palette.Glow
	light.Range = 10
	light.Brightness = 3
	light.Parent = flash
	fade(flash, 0.06, { Size = Vector3.one * 1.4 })
end

function Effects.impact(at: Vector3, color: Color3)
	local spark = effectPart(Vector3.one * 0.6, CFrame.new(at), color)
	spark.Shape = Enum.PartType.Ball
	fade(spark, 0.2, { Size = Vector3.one * 2 })
end

-- A brass spike that shoots forward from the soldier and fades.
function Effects.lance(root: BasePart, look: Vector3)
	local start = root.Position + look * 1.5
	local spike = effectPart(
		Vector3.new(0.35, 0.35, 2),
		CFrame.lookAt(start, start + look) * CFrame.new(0, 0, -1),
		Palette.Brass
	)
	spike.Material = Enum.Material.Metal
	fade(spike, 0.15, {
		Size = Vector3.new(0.35, 0.35, 9),
		CFrame = CFrame.lookAt(start, start + look) * CFrame.new(0, 0, -4.5),
	})
end

return Effects
