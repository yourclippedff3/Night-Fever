<img src="banner.svg" alt="Night Fever VI, Community Edition. A zombie outbreak in Leonida." width="100%">

# Night Fever VI

**Play as the first infected.** Bite a pedestrian, watch them turn, and follow the red dots as the outbreak spreads across Leonida. A scratch gives someone time to leave the scene before they turn.

[**Download v1.29.0 for Windows**](https://github.com/yourclippedff3/Night-Fever/releases/download/v1.29.0/Night-Fever-VI-1.29.0.zip) · [Release notes](https://github.com/yourclippedff3/Night-Fever/releases/latest) · [Gameplay guide](GAMEPLAY.md) · [Report a bug](https://github.com/yourclippedff3/Night-Fever/issues/new)

| Game | Runtime | Input |
| --- | --- | --- |
| GTA VI 1.0.2.1 · offline free roam | VODKA with VISE 1.2.2 on Windows | Keyboard or Xbox controller |

> **Before you play** · This mod includes graphic violence, blood, dismemberment and flashing effects. Ending the outbreak clears your pack. Damage, deaths and police activity can remain in the game world.

## Get started

1. Close the game and extract the [Community Edition ZIP](https://github.com/yourclippedff3/Night-Fever/releases/download/v1.29.0/Night-Fever-VI-1.29.0.zip).
2. Find your VODKA folder. Check that it already contains `scripts/lib/world_helpers.luau`, which comes with VISE. Back up any older Night Fever files, including your own sounds in `scripts/NightFeverVI`.
3. Merge the included `scripts` folder into that VODKA folder. Keep your other scripts and libraries in place.
4. Launch through VODKA with VISE enabled. In free roam, stand on foot and press **Z** or hold **LS** and click **RS**.

After installation, these are the fourteen mod files you need.

```text
scripts/
├── NightFeverVI.luau
├── NightFeverVI/
│   ├── nf_bite1.wav
│   ├── nf_bite2.wav
│   ├── nf_bite3.wav
│   ├── nf_growl.wav
│   ├── plume-a.png
│   └── plume-b.png
└── lib/
    ├── nfvi_bite.luau
    ├── nfvi_city.luau
    ├── nfvi_cobalt.luau
    ├── nfvi_convoy.luau
    ├── nfvi_power.luau
    ├── nfvi_riot.luau
    └── nfvi_zone.luau
```

If the HUD doesn't appear, check the active profile and look for `Night Fever VI 1.29.0 | Community | ready` in `vise.log`. [Installation and removal](INSTALL.txt)

## Controls

| Action | Keyboard | Xbox controller |
| --- | --- | --- |
| Start the outbreak | **Z** | Hold LS, click RS |
| Bite | **B** | Click RS |
| Scratch | **L** | Hold LB, click RS |
| Headbutt a vehicle | **H** | Hold RB, click RS |
| Return to human and end the outbreak | **0** or **Numpad 0** | Hold LS, click RS |
| Open VISE Menu | **Insert** | Use the keyboard |

**Try it first** · Face a pedestrian within two metres and tap bite once. A gold diamond marks a fresh infection. When the new hunter moves, look for a red dot on the map.

## How the outbreak spreads

- **In the streets** · Hunters roam, chase, tackle and feed. At a stopped car, they can smash an occupied side window and pull down a passenger as they exit.
- **Along the coast** · Infected can swim after people, bite swimmers and try to climb aboard nearby slow boats.
- **Across the map** · A simulation spreads the outbreak through 25 districts, up to 25,000 infected statewide. Change **District spread %** in VISE Menu to speed it up or slow it down.

| Statewide infected | What happens |
| ---: | --- |
| 1,250 | Riots break out downtown |
| 2,500 | Soldiers set up a fenced quarantine zone on a road near you |
| 8,500 | Evacuation begins and civilians head for the military base, jamming the roads |
| 12,500 | The power fails, buildings burn and military aircraft arrive |
| 17,500 | Operation Cobalt can begin after 30 game minutes of failed containment |

The HUD tracks infections and threat level. Only the loaded area has physical NPCs. Pathfinding, available models, traffic and lighting depend on the game. Windows, signs and car lights stay on during the blackout.

[Map legend](GAMEPLAY.md#finding-the-infected) · [Outbreak timeline](GAMEPLAY.md#outbreak-protocols) · [Gameplay settings](GAMEPLAY.md#outbreak-rules)

## Community Edition

This build includes an original procedural bite motion, and bite and growl sounds made for this mod. The game, launcher, VISE, third-party sound packs and save data are separate. This is an unofficial single-player project.

**Verification** · The blackout with building fires and the riots have been seen working in the game, in versions 1.20.0 and 1.24.1. The automatic quarantine zone and the new bite sounds have only been tested in simulation. The gridlock only partly worked in the game and has been changed since. An earlier Operation Cobalt build crashed during a live strike, and the revised one has only been tested in simulation, so save first.

[Run the tests](tests/README.md) · [All releases](https://github.com/yourclippedff3/Night-Fever/releases)

When reporting an issue, include your game and VISE versions, control method, approximate pack size, and steps to reproduce it. Remove personal paths from any log excerpts.

## Credits

- **VISE / VODKA runtime** — native-call bridge, tracked entity creation, phone/UI bridges, pose FK system, and the bundled `scripts/lib` helpers (UI kit, phone apps, social feed, bite tracks) that this mod is built on.
- **Luau** — the programming language this mod is written in (open-source, by Roblox).
- **GTA VI 1.0.2.1 (Rockstar Games)** — game and all of its assets. Night Fever VI is an unofficial fan-made single-player mod and is not affiliated with or endorsed by Rockstar Games or Take-Two Interactive.
- **[Kerosene](https://github.com/ACDevkit/Kerosene)** by ACDevkit and contributors (MIT) — the riot fight order follows its Riot Mode, and item numbers come from its catalog.
- **[Leonida Viva](https://github.com/XAndromedaXR/leonida-viva)** by XAndromedaXR and contributors (MIT) — the way cars are held outside quarantine zones.
- **[GTA VI Landmarks Data](https://map.gtadb.org)** by gtadb.org and contributors ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) — the approximate military base position.
- **Night Fever VI contributors** — infection AI, outbreak simulation, in-world emergency deployments, and gameplay balancing.

Full notices are in [CREDITS.txt](CREDITS.txt).
