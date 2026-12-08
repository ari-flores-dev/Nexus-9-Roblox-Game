# Nexus 9 art direction

**Semi-realistic, anime-stylized.** Grounded WWI materials (brick, riveted iron, brass, canvas,
mud) shaped and lit like a painted anime frame. The feel Ari is after sits between gritty
semi-realistic war shooters and stylized anime action RPGs. We take only that feel: no assets,
characters or exact looks from any existing game.

## Pillars

1. **Readable silhouettes.** Big, simple shapes first; detail second. Every threat has a clear
   outline (giants and soldiers get a dark ink outline via `Build.outline`).
2. **Grounded base, saturated accents.** Most surfaces use the muted base palette (soot, iron,
   brass, brick). A few saturated accents carry the eye: Concord gold, Dominion crimson, cool
   ribbon blue, cyan Aether, orange furnace glow, fresh foliage.
3. **Painterly light.** Golden-hour key light, blue-violet shadows, soft bloom on glowing parts,
   light shafts through the haze, a gentle blur on the far distance.
4. **Glow means interaction.** Neon is reserved for things that matter in play: Boiler Cores,
   furnace eyes, Aether, supply crate gauges.

## Where it lives

- Colors: `src/shared/Palette.luau` (always build from these).
- Lighting and post effects: `Arena.light` in `src/server/World/Arena.luau`; the Future lighting
  engine is set in `default.project.json`.
- Outlines: `Build.outline` in `src/server/World/Build.luau` (Roblox draws at most 31 at once).

## Still to come (art pass in step 4)

Character outfits and rig skins, custom animations for sprint, slide, dive and mantle, sculpted
giant meshes, decals and UI art.
