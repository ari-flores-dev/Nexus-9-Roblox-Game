--!strict
-- Maps: every playable map, built from parts when a match on it begins. Each map module
-- returns `build(parent, modeId): Info`, describing where each mode's spawns, hills, payload
-- route and giants go on it. Names and blurbs for the vote screen are in Config/Modes.
local Frontline = require(script.Parent.World.Frontline)

export type SpawnArea = Frontline.SpawnArea

-- Wild Colossi (PvP): where they rise, the box they roam, and the Warden's route.
export type Wild = {
	giantSpawn: CFrame,
	roamMin: Vector3,
	roamMax: Vector3,
	wholeMin: Vector3,
	wholeMax: Vector3,
	wardenEntry: CFrame,
}

-- Payload: the wagon's route as points on the ground, which points are checkpoints, and the
-- spawns for each stretch (one more stretch than checkpoints before the end).
export type PayloadRoute = {
	path: { Vector3 },
	checkpoints: { number }, -- indices into `path`; the last one is the end of the route
	spawns: { { [string]: SpawnArea } },
}

export type Info = {
	id: string,
	model: Model,
	lighting: string, -- a preset in World/Lighting
	overview: { center: Vector3, radius: number, height: number }, -- deploy screen camera orbit
	spawns: { [string]: SpawnArea }?, -- symmetric modes: faction id -> spawn area
	hills: { Vector3 }?, -- King of the Hill points (also Team Deathmatch hot spots for bots)
	payload: PayloadRoute?,
	breakthrough: Frontline.Layout?,
	wild: Wild?,
	bastion: any?, -- Last Bastion layout (see Maps/Fort)
	cleanup: (() -> ())?, -- extra teardown (terrain water) when the map is replaced
}

local Maps = {}

local builders: { [string]: (Instance, string) -> Info } = {
	RailYards = require(script.RailYards),
	Stonegate = require(script.Stonegate),
	Emberwall = require(script.Emberwall),
	Millbrook = require(script.Millbrook),
	CrownSpire = require(script.CrownSpire),
	ElderwoodGrove = require(script.ElderwoodGrove),
	SaltglassCoast = require(script.SaltglassCoast),
	PortVesper = require(script.PortVesper),
	AshenMarch = require(script.AshenMarch),
	HarrowRidge = require(script.HarrowRidge),
}

function Maps.exists(id: string): boolean
	return builders[id] ~= nil
end

function Maps.build(id: string, parent: Instance, modeId: string): Info
	local builder = builders[id] or builders.RailYards
	return builder(parent, modeId)
end

return Maps
