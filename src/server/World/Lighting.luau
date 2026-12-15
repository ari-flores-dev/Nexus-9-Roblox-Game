--!strict
-- Lighting presets, one per map: grounded, semi-realistic materials under a painterly,
-- anime-leaning grade (warm key light, cool shade, soft bloom, light shafts). Applying a preset
-- reuses the effects already in Lighting. See docs/ART_DIRECTION.md.
local Lighting = game:GetService("Lighting")

export type Preset = {
	clockTime: number,
	brightness: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	shiftTop: Color3,
	shiftBottom: Color3,
	fogColor: Color3, -- atmosphere color
	decay: Color3,
	density: number,
	haze: number,
	glare: number,
	tint: Color3,
	saturation: number,
	contrast: number,
	bloom: number,
	rays: number,
}

local Presets: { [string]: Preset } = {
	-- Rail Yards: golden hour with blue-violet shade.
	GoldenHour = {
		clockTime = 17.2,
		brightness = 3,
		ambient = Color3.fromRGB(58, 62, 92),
		outdoorAmbient = Color3.fromRGB(118, 124, 168),
		shiftTop = Color3.fromRGB(255, 214, 160),
		shiftBottom = Color3.fromRGB(70, 80, 140),
		fogColor = Color3.fromRGB(255, 196, 150),
		decay = Color3.fromRGB(110, 120, 180),
		density = 0.3,
		haze = 1.4,
		glare = 0.8,
		tint = Color3.fromRGB(255, 244, 232),
		saturation = 0.12,
		contrast = 0.14,
		bloom = 0.9,
		rays = 0.07,
	},
	-- Stonegate: a bright, cool morning; the great wall throws long blue shadows.
	CoolMorning = {
		clockTime = 8.4,
		brightness = 3.2,
		ambient = Color3.fromRGB(64, 72, 96),
		outdoorAmbient = Color3.fromRGB(128, 140, 176),
		shiftTop = Color3.fromRGB(255, 236, 204),
		shiftBottom = Color3.fromRGB(80, 100, 150),
		fogColor = Color3.fromRGB(214, 226, 240),
		decay = Color3.fromRGB(120, 140, 190),
		density = 0.28,
		haze = 1.2,
		glare = 0.4,
		tint = Color3.fromRGB(246, 248, 255),
		saturation = 0.1,
		contrast = 0.12,
		bloom = 0.7,
		rays = 0.1,
	},
	-- Emberwall: an ember-red dusk that deepens toward night as the rounds go on.
	EmberDusk = {
		clockTime = 17.7,
		brightness = 2.6,
		ambient = Color3.fromRGB(70, 50, 66),
		outdoorAmbient = Color3.fromRGB(124, 100, 130),
		shiftTop = Color3.fromRGB(255, 170, 110),
		shiftBottom = Color3.fromRGB(80, 60, 120),
		fogColor = Color3.fromRGB(255, 150, 110),
		decay = Color3.fromRGB(110, 80, 140),
		density = 0.36,
		haze = 1.8,
		glare = 1,
		tint = Color3.fromRGB(255, 236, 224),
		saturation = 0.16,
		contrast = 0.16,
		bloom = 1,
		rays = 0.09,
	},
}

local LightingPresets = {}

local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing then
		return existing
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created
end

function LightingPresets.apply(name: string)
	local p = Presets[name] or Presets.GoldenHour
	Lighting.ClockTime = p.clockTime
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = p.brightness
	Lighting.Ambient = p.ambient
	Lighting.OutdoorAmbient = p.outdoorAmbient
	Lighting.ColorShift_Top = p.shiftTop
	Lighting.ColorShift_Bottom = p.shiftBottom
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.ShadowSoftness = 0.25
	Lighting.GlobalShadows = true

	local atmosphere = ensure("Atmosphere", "Nexus9Atmosphere") :: Atmosphere
	atmosphere.Density = p.density
	atmosphere.Offset = 0.2
	atmosphere.Color = p.fogColor
	atmosphere.Decay = p.decay
	atmosphere.Glare = p.glare
	atmosphere.Haze = p.haze

	local grade = ensure("ColorCorrectionEffect", "Nexus9Grade") :: ColorCorrectionEffect
	grade.Saturation = p.saturation
	grade.Contrast = p.contrast
	grade.Brightness = 0.02
	grade.TintColor = p.tint

	local bloom = ensure("BloomEffect", "Nexus9Bloom") :: BloomEffect
	bloom.Intensity = p.bloom
	bloom.Size = 30
	bloom.Threshold = 1.1

	local rays = ensure("SunRaysEffect", "Nexus9SunRays") :: SunRaysEffect
	rays.Intensity = p.rays
	rays.Spread = 0.6

	-- A soft blur on the far distance gives the painted-backdrop feel.
	local depth = ensure("DepthOfFieldEffect", "Nexus9Depth") :: DepthOfFieldEffect
	depth.FarIntensity = 0.18
	depth.FocusDistance = 120
	depth.InFocusRadius = 160
	depth.NearIntensity = 0

	local sky = ensure("Sky", "Nexus9Sky") :: Sky
	sky.SunAngularSize = 16
	sky.MoonAngularSize = 10
	sky.StarCount = 3000
	sky.CelestialBodiesShown = true
end

return LightingPresets
