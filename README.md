# Nexus 9

A steampunk, WW1-inspired team shooter for Roblox: grapple across a rail city with the Skyhook Rig,
fight over objectives, earn Battle Points, and spend them on flamethrowers, landship tanks, zeppelins,
heroes, or turning into a giant Colossus.

Design doc: see [docs/DESIGN.md](docs/DESIGN.md).

## Setup

1. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in this folder.
   It installs the pinned Rojo, Wally, Selene and StyLua versions from `rokit.toml`.
2. Run `wally install` to fetch packages (none yet).
3. Run `rojo serve`, open Roblox Studio, and connect with the Rojo plugin.
   To build a place file instead: `rojo build -o Nexus9.rbxl`.

## Layout

| Path | In Studio | What lives there |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | Types, remote definitions (`Net.luau`), tuning config |
| `src/server` | ServerScriptService.Server | Bootstrap plus one module per service in `Services/` |
| `src/client` | StarterPlayerScripts.Client | Bootstrap plus one module per controller in `Controllers/` |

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
