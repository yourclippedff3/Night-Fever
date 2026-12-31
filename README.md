<img src="banner.svg" alt="Night Fever VI, Community Edition. A zombie outbreak in Leonida." width="100%">

# Night Fever VI

**Play as the first infected.** Bite a pedestrian, watch them turn, and follow the red dots as the outbreak spreads across Leonida. A scratch gives someone time to leave the scene before they turn.

[**Download v1.13.1 for Windows**](https://github.com/yourclippedff3/Night-Fever/releases/download/v1.13.1/Night-Fever-VI-1.13.1.zip) · [Release notes](https://github.com/yourclippedff3/Night-Fever/releases/latest) · [Gameplay guide](GAMEPLAY.md) · [Report a bug](https://github.com/yourclippedff3/Night-Fever/issues/new)

| Game | Runtime | Input |
| --- | --- | --- |
| GTA VI 1.0.2.1 · offline free roam | VODKA with VISE 1.2.2 on Windows | Keyboard or Xbox controller |

> **Before you play** · This mod includes graphic violence, blood, dismemberment and flashing effects. Ending the outbreak clears your pack. Damage, deaths and police activity can remain in the game world.

## Get started

1. Close the game and extract the [Community Edition ZIP](https://github.com/yourclippedff3/Night-Fever/releases/download/v1.13.1/Night-Fever-VI-1.13.1.zip).
2. Find your VODKA folder. Check that it already contains `scripts/lib/world_helpers.luau`, which comes with VISE. Back up any older Night Fever files.
3. Merge the included `scripts` folder into that VODKA folder. Keep your other scripts and libraries in place.
4. Launch through VODKA with VISE enabled. In free roam, stand on foot and press **Z** or hold **LS** and click **RS**.

After installation, these are the only two mod files you need.

```text
scripts/
├── NightFeverVI.luau
└── lib/
    └── nfvi_bite.luau
```

If the HUD doesn't appear, check the active profile and look for `Night Fever VI 1.13.1 | Community | ready` in `vise.log`. [Installation and removal](INSTALL.txt)

## Controls

| Action | Keyboard | Xbox controller |
| --- | --- | --- |
| Start the outbreak | **Z** | Hold LS, click RS |
| Bite | **B** | Click RS |
| Scratch | **L** | Hold LB, click RS |
| Headbutt a vehicle | **H** | Hold RB, click RS |
| Return to human and end the outbreak | **0** or **Numpad 0** | Hold LS, click RS |
| Open VISE Menu | **Insert** or **F4** | Use the keyboard |

**Try it first** · Face a pedestrian within two metres and tap bite once. A gold diamond marks a fresh infection. When the new hunter moves, look for a red dot on the map.

## How the outbreak spreads

- **In the streets** · Hunters roam, chase, tackle and feed. At a stopped car, they can smash an occupied side window and pull down a passenger as they exit.
- **Along the coast** · Infected can swim after people and moving boats. They favor occupied boats, swim beside the hull and resume the hunt on shore. They cannot board or bite underwater.
- **Across the map** · Unloaded districts keep simulated cases. By default, 2,000 more infected arrive each game hour and the pack doubles every third hour. Both rates can be changed independently in VISE Menu.
- **As the city fails** · At 500,000 active infections, the power grid fails, drivers evacuate and armed patrols engage the infected. Operation Cobalt requires at least two million active cases and failed containment. Each local strike has an on-screen countdown.

The HUD tracks active infections, fatalities, awareness and stability. The national report models ten regions. Only the loaded area of Leonida has physical NPCs. Pathfinding, available models, traffic and lighting depend on the game.

[Map legend](GAMEPLAY.md#finding-the-infected) · [Outbreak timeline](GAMEPLAY.md#national-outbreak) · [Gameplay settings](GAMEPLAY.md#outbreak-rules)

## Community Edition

This build includes an original procedural bite motion and uses the game's audio. The game, launcher, VISE, third-party sound packs and save data are separate. This is an unofficial single-player project.

**Verification** · The v1.13.1 package passed 397 simulated scenarios and eight keyboard and controller startup checks. These exercise the Luau logic with simulated actors and game calls. Swimming and late-stage city events still need more live gameplay testing.

[Run the tests](tests/README.md) · [All releases](https://github.com/yourclippedff3/Night-Fever/releases)

When reporting an issue, include your game and VISE versions, control method, approximate pack size, and steps to reproduce it. Remove personal paths from any log excerpts.
## Credits

- **VISE / VODKA runtime** — native-call bridge, tracked entity creation, phone/UI bridges, pose FK system, and the bundled `scripts/lib` helpers (UI kit, phone apps, social feed, bite tracks) that this mod is built on.
- **Luau** — the programming language this mod is written in (open-source, by Roblox).
- **GTA VI 1.0.2.1 (Rockstar Games)** — game and all of its assets. Night Fever VI is an unofficial fan-made single-player mod and is not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.
- **Night Fever VI contributors** — infection AI, outbreak simulation, in-world emergency deployments, and gameplay balancing.
