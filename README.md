# Nexus 9

A steampunk, WW1-inspired team shooter for Roblox: grapple across a rail city with the Skyhook Rig,
fight over objectives, earn Battle Points, and spend them on flamethrowers, landship tanks, zeppelins,
heroes, or turning into a giant Colossus.

Design doc: see [docs/DESIGN.md](docs/DESIGN.md). Art direction: [docs/ART_DIRECTION.md](docs/ART_DIRECTION.md). Animations: [docs/ANIMATIONS.md](docs/ANIMATIONS.md).

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder.
   It installs the pinned Rojo, Wally, Selene and StyLua versions from `rokit.toml`.
2. Run `wally install` to fetch packages (none yet; this step is optional until there are some).
3. Run `rojo serve`, open Roblox Studio, and connect with the Rojo plugin.
   To build a place file instead: `rojo build -o Nexus9.rbxl`.

## Modes and maps

Between matches everyone votes on the next mode and map (four cards, keys 1 to 4). The server
starts on Last Bastion in Emberwall behind the first vote.

| Mode | How it plays | Maps |
| --- | --- | --- |
| Breakthrough | Attackers take objectives phase by phase; defenders hold | Rail Yards |
| Payload | Attackers escort the Boiler Wagon through checkpoints; defenders stop it | Rail Yards, Stonegate Garrison, Harrow Ridge, Millbrook, Crown Spire, Elderwood Grove, Saltglass Coast, Port Vesper, Ashen March |
| King of the Hill | Hold the hill to score; it moves every so often | Rail Yards, Stonegate Garrison, Harrow Ridge, Millbrook, Crown Spire, Elderwood Grove, Saltglass Coast, Port Vesper, Ashen March |
| Team Deathmatch | First team to the kill target | Rail Yards, Stonegate Garrison, Harrow Ridge, Millbrook, Crown Spire, Elderwood Grove, Saltglass Coast, Port Vesper, Ashen March |
| Last Bastion | Co-op survival against endless rounds of giants (below) | Emberwall, Harrow Ridge, Millbrook, Crown Spire, Elderwood Grove, Saltglass Coast, Port Vesper, Ashen March |

Modes live in `src/server/Modes` (one module each, run by `MatchService`); maps in
`src/server/Maps`. Mode and map names and the vote are in `src/shared/Config/Modes.luau`.

Every Last Bastion map shares one fort plan (`src/server/Maps/Fort.luau`): six districts behind
a curtain wall, the same gates, breaches and stations, dressed differently on each map. In the
PvP modes the same towns open up: gates stand open, the Dominion spawn by the south gate and
the Concord hold the keep, and the Boiler Wagon rolls through the Keep Steps gate. Harrow Ridge
puts the fort on a ridge above a trench battlefield; in PvP the fight runs from the Dominion
trenches across no-man's-land and up the slope into the fort.

| Map | Look |
| --- | --- |
| Emberwall | Frontier town at dusk (the original Last Bastion map) |
| Millbrook | Farming village, timber palisade, windmill and granary silos |
| Crown Spire | White-stone capital, cathedral, clock tower and the spire on the keep |
| Elderwood Grove | Log fort among giant trees with branch platforms to swing from |
| Saltglass Coast | Sea fort on a beach, lighthouse, salt pans, ships offshore |
| Port Vesper | Brick harbor ward at night, festival stage, chimneys, warships |
| Ashen March | Sandstone caravan fort in a desert of dunes and giant bones |
| Harrow Ridge | Fort on a ridge over trenches, wire, craters and a fallen steam walker |

### Last Bastion

Everyone starts in the south district (Lantern Square on Emberwall) with 500 points, a Kestrel
Pistol and the Rig Sabres. Giants come out of the wilds, tear the planks off the breaches in the
town wall and hunt you through the streets. Hits, kills and rebuilding planks (G at a breach) earn points. Spend them (G) on:

- **Gates** into the five other districts (each opens more breaches, and the wards over the walls)
- **Wall-buys**: WW1-style guns on the walls, or ammo for one you carry
- **Boiler Power**: the lever in the Old Keep. Until someone throws it, your Skyhook Rig is
  unpowered and most tonics stay dark
- **Tonics** (perks): Ironhide (more health), Quickhand (reload), Hammerfall (fire rate and
  damage), Second Wind (revive; alone, get back up yourself), Fleetfoot (sprint), Bellows (Steam)
- **The Aether Forge** (Old Keep): upgrades the gun in your hands
- **The Fortune Crate** (Chapel Close): a random gun

Giants always head for the nearest soldier and come in at the breaches closest to you. They
walk in rounds 1 and 2, start to speedwalk from round 3 (all of them by round 5) and to sprint
from round 6 (all of them by round 8).

A Ravager (a fast boss that vaults the wall) joins every 8th round and the 50 m Warden every
30th. Kills sometimes drop power-ups: Full Munitions, Deathblow, Double Pay, Firestorm and
Mason's Mark. A lethal hit puts you in last stand with your pistol; a teammate holds G to revive
you, or you bleed out and return next round. All numbers are in `src/shared/Config/Bastion.luau`.

## Playtest a Breakthrough match

The map, objectives, gear and the Colossus are built by code when the game starts, so the
place looks empty in edit mode. Press **Play** (F5) in Studio to see them.

1. You join a team (the **Iron Dominion** attack, the **Brass Concord** defend) and get the
   deploy screen. Pick a class with a card or keys 1 to 4. The battle starts after a short
   countdown and everyone deploys.
2. Bots fill both teams up to 12 v 12 (`Match.teamSize` and `Match.fillWithBots` in
   `src/shared/Config/Match.luau`).
3. Attackers stand on the glowing rings to take objectives; defenders stand on them to stop or
   undo progress. Phase 1: the Signal Box (A) and Freight Office (B). Phase 2: the two Aether
   Pumps (C, D). Phase 3: plant charges on the Grand Boiler (E). Each phase adds time to the
   clock and moves both teams' spawns forward. If the clock runs out the defenders win, unless
   attackers are still on a point, which starts overtime.
4. Kills, assists, objectives, healing and Colossus hits earn Battle Points (bottom right).
   Score streaks to spend them on come in the next increment.
5. When you go down, the deploy screen comes back: change class if you like and deploy again
   after the respawn timer.
6. Wild Colossi rise from the Aether Well as the battle goes on, from packs of 3 m Gnashers
   (35 s in) up to the 20 m Behemoth (about 4 min), and finally the 50 m Warden, which wades in
   from the east around 6 minutes and walks the whole map. Every kind is the same humanoid giant
   scaled to its height at 3 studs per meter; their stats are in `Combat.ColossusKinds` and the
   schedule in `Match.WildColossus.roster`.
7. Bots keep moving: they reposition inside the rings, prefer spots with cover, strafe and hop
   in fights, fall back when hurt, and some attackers flank. Many fly with the Skyhook Rig
   (every Skyhook Ranger, most Fusiliers) and hook onto giants to slash their Boiler Cores.

| Class | Primary | Passive |
| --- | --- | --- |
| Fusilier | Lever Carbine (automatic) | none yet (abilities come later) |
| Grenadier | Drum Trench Gun (8 pellets) | 10 spare Blast Pikes |
| Field Officer | Lever Carbine | Heals teammates within 22 studs |
| Skyhook Ranger | Harrier Bolt Carbine | 150 Steam, 80-stud hooks |

Every class also carries the Kestrel Pistol (2), Blast Pikes (3) and Rig Sabres (4).

| Action | Keys |
| --- | --- |
| Move / look | WASD / mouse (move and sprint work in any direction) |
| Fire / aim | Left click / right click |
| Sprint / crouch | Shift / C or Ctrl |
| Slide / dive | C while sprinting (hold it to dive) |
| Mantle | Space at a ledge up to 14 studs high, or hold Space while jumping at one |
| Wall climb | While a hook is attached to the wall in front of you: W or Space climbs, S drops, A / D shimmy; you mantle at the top |
| Skyhook left / right | Q / E (hold to stay hooked, release to let go) |
| Reel in and boost | Space (hold) while hooked or in the air |
| Air control | WASD steers along the camera: look up or down to climb or drop |
| Steam dash / dive down | Shift / C while in the air |
| Weapons | 1 primary, 2 Kestrel Pistol, 3 Blast Pikes, 4 Rig Sabres; mouse wheel switches |
| Sabre slash | F from any weapon, or left click with the sabres out (much harder at speed; 5x on the Boiler Core) |
| Reload / swap shoulder | R / middle mouse |
| Scoreboard | Tab (hold) |
| Use a station, rebuild, revive (Last Bastion) | G |
| Free the cursor / hide help | Left Alt / H |

Gamepad: sticks, RT fire, LT aim, L3 sprint, B crouch / slide, LB / RB hooks, A jump and boost,
X reload, Y switch weapon, R3 sabre slash, D-pad right swaps shoulder, D-pad up uses
stations in Last Bastion, Back for the scoreboard.
On the deploy screen the D-pad picks a class and A deploys.

## Layout

| Path | In Studio | What lives there |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | Types, remote definitions (`Net.luau`), tuning config |
| `src/server` | ServerScriptService.Server | Bootstrap plus one module per service in `Services/` |
| `src/client` | StarterPlayerScripts.Client | Bootstrap plus one module per controller in `Controllers/` |
| `src/character` | StarterCharacterScripts | Scripts that run inside each soldier (health regen) |
| `src/server/World` | ServerScriptService.Server.World | The Rail Yards map, Breakthrough objectives (`Frontline`), gear and uniforms, built from parts |
| `src/server/Match` | ServerScriptService.Server.Match | `Soldiers`: the registry of every fighter (players and bots), teams and kill credit |
| `assets/animations` | ServerStorage.NexusAnimations | First-pass R15 KeyframeSequences to upload (see docs/ANIMATIONS.md) |
| `tools/animations` | (not synced) | Python script that generates those animations |
| `src/server/Giants` | ServerScriptService.Server.Giants | The Colossus model and its AI |
| `src/server/Modes` | ServerScriptService.Server.Modes | One module per game mode; `Bastion/` holds the giant pathing (`Nav`), the horde brain and the town's stations |
| `src/server/Maps` | ServerScriptService.Server.Maps | One module per map: builds it and says where each mode's spawns and objectives go |
| `tools/tests` | (not synced) | Pure-Luau self-checks (`luau tools/tests/nav_test.luau`) |

Services and controllers expose `Init` and `Start`. The bootstrap calls every `Init`, then every `Start`.

## Rules

- The server is authoritative for damage, Battle Points, currency and purchases.
- Robux never buys power: no damage, health, speed, Steam or Battle Points.
- Keep everything original: no names, characters or art from existing anime or games.

## Roadmap

1. Design doc and repo skeleton (this commit)
2. Combat prototype: camera, gun, Skyhook Rig, one AI Colossus
3. Match layer: teams, classes, Breakthrough mode, bots and Battle Points (increment 1, done);
   Payload, King of the Hill, Team Deathmatch, the Last Bastion wave mode, the mode vote and
   the Stonegate and Emberwall maps (increment 2); seven more fort maps including the Harrow Ridge
   trench battlefield (increment 3); score streaks, heroes and Vessels next
4. Progression and launch: saved data, levels, shop, boosters, UI, publish checklist

## Checks

`stylua --check src` and `selene src` run on every pull request.
