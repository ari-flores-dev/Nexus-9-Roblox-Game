--!strict
-- What a game mode looks like to MatchService. Each file in this folder (except this one)
-- returns `function(host: Host): Mode`, called when a match of that mode is loaded.
export type SpawnArea = { center: CFrame, halfSize: Vector2 }

export type Host = {
	services: { [string]: any },
	state: Folder, -- ReplicatedStorage.MatchState
	objectives: Folder, -- MatchState.Objectives
	map: any, -- the Maps.Info of the current map
	award: (c: any, reason: string) -> (), -- Battle Points (PvP)
	setClock: (seconds: number) -> (),
	clockLeft: () -> number,
	endMatch: (winner: string, title: string?, subtitle: string?) -> (),
	event: (kind: string, title: string, subtitle: string) -> (), -- banner for everyone
	inBattle: () -> boolean,
	now: () -> number,
}

export type Objective = { id: string, position: Vector3, progress: number }

export type Mode = {
	pve: boolean?,
	setup: (() -> ())?, -- the map is built; make objective entries and props
	begin: () -> (), -- the battle starts
	tick: (dt: number) -> (), -- ten times a second during the battle
	step: ((dt: number) -> ())?, -- every frame during the battle (smooth movement)
	stop: (() -> ())?, -- the match ended or is being replaced
	spawnArea: (team: string) -> SpawnArea?,
	activeObjectives: () -> { Objective },
	isAttacking: ((team: string) -> boolean)?,
	defendBonus: ((killer: any, victim: any, position: Vector3) -> boolean)?,
	onKill: ((killer: any?, victim: any, info: any) -> ())?,
	onGiantHit: ((attacker: any?, result: any, giant: any, kind: string) -> ())?,
	giantDamage: ((attacker: any?, giant: any, base: number, kind: string) -> number)?,
	startingLoadout: ((player: Player) -> { string }?)?,
	maxHealth: ((player: Player) -> number)?,
	playerAdded: ((player: Player, combatant: any) -> ())?,
	playerRemoving: ((player: Player) -> ())?,
}

return nil
