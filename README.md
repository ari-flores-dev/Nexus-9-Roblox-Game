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

## Playtest the combat prototype

The arena, gear and Colossus are built by code when the game starts, so the place looks empty
in edit mode. Press **Play** (F5) in Studio to see them.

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
| Weapons | 1 Kestrel Pistol, 2 Harrier Bolt Carbine, 3 Blast Pikes, 4 Rig Sabres; mouse wheel switches |
| Sabre slash | F from any weapon, or left click with the sabres out (much harder at speed; 5x on the Boiler Core) |
| Reload / swap shoulder | R / middle mouse |
| Free the cursor / hide help | Left Alt / H |

Gamepad: sticks, RT fire, LT aim, L3 sprint, B crouch / slide, LB / RB hooks, A jump and boost,
X reload, Y switch weapon, R3 sabre slash, D-pad right swaps shoulder.

Things to try: shoot the training dummies by the trenches, swing between the cranes over the
freight lot, then hook onto the Colossus's back, boost in and slash the glowing Boiler Core with
the sabres, or stick a Blast Pike next to it from range (supply crates restock pikes). Shooting a limb enough cripples it; the core moves after every 30% of health lost.

## Layout

| Path | In Studio | What lives there |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | Types, remote definitions (`Net.luau`), tuning config |
| `src/server` | ServerScriptService.Server | Bootstrap plus one module per service in `Services/` |
| `src/client` | StarterPlayerScripts.Client | Bootstrap plus one module per controller in `Controllers/` |
| `src/character` | StarterCharacterScripts | Scripts that run inside each soldier (health regen) |
| `src/server/World` | ServerScriptService.Server.World | The greybox arena, gear and training dummies, built from parts |
| `assets/animations` | ServerStorage.NexusAnimations | First-pass R15 KeyframeSequences to upload (see docs/ANIMATIONS.md) |
| `tools/animations` | (not synced) | Python script that generates those animations |
| `src/server/Giants` | ServerScriptService.Server.Giants | The Colossus model and its AI |

Services and controllers expose `Init` and `Start`. The bootstrap calls every `Init`, then every `Start`.

## Rules

- The server is authoritative for damage, Battle Points, currency and purchases.
- Robux never buys power: no damage, health, speed, Steam or Battle Points.
- Keep everything original: no names, characters or art from existing anime or games.

## Roadmap

1. Design doc and repo skeleton (this commit)
2. Combat prototype: camera, gun, Skyhook Rig, one AI Colossus
3. Match layer: teams, classes, Breakthrough mode, Battle Points, streaks, Vessels
4. Progression and launch: saved data, levels, shop, boosters, UI, publish checklist

## Checks

`stylua --check src` and `selene src` run on every pull request.
