# Gameplay checks

> These checks were written for v1.13.1 and do not match the current scripts. To run them, check out the `v1.13.1` tag first.

Run the suite from the repository root on Windows with PowerShell 7, the Luau CLI tools and a VISE installation for GTA VI 1.0.2.1. The game can stay closed.

```powershell
./tests/Run.ps1 -LuauTools 'C:\Tools\Luau' -ViseRoot 'C:\Games\VODKA'
```

Replace both paths with your own. The Luau tools folder must contain `luau.exe`, `luau-analyze.exe` and `luau-compile.exe`. The runner uses `sdk/luau/vise.d.luau`, `profiles/natives.1.0.2.1.json` and `scripts/lib/world_helpers.luau` from the VISE installation.

The runner checks direct native names, compiles and analyzes the scripts, then runs fresh keyboard and Xbox sessions at 16, 33, 67 and 100 ms per frame. The scenario suite covers grabs, infection timing, movement recovery, car doors, swimming, tracking, map markers, city response and countdown cancellation.

The v1.13.1 baseline is eight first-bite checks followed by `397 scenarios passed`. The tests simulate the clock, actors and native calls. They cannot verify how a particular shoreline, vehicle model or lighting effect looks in the game.

## Useful live checks

- Start on foot and bite one person. Confirm the grab releases and the new hunter can infect a second person.
- Observe a hunter at a beach near an occupied boat. Check pursuit, a blocked approach, and recovery on land.
- Return to human mode and check that the map layer clears and ordinary breathing returns.
- Compare dense city and quiet rural areas when reporting crowd or performance problems.
