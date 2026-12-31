# Night Fever VI 1.13.1 - Community Edition

An offline free-roam mod for GTA VI build 1.0.2.1, VODKA and VISE 1.2.2. Start on foot and press **Z** to start the outbreak. The mod loads with zombie mode off.

## National outbreak

**ACTIVE** counts symptomatic cases and wave reserves. A scratch still incubating does not count. **DEAD** counts observed civilian fatalities and estimated fatalities from offscreen conversions. The national report distributes the same population across ten US regions, with travel delays from Leonida. Only the loaded part of Leonida has physical actors. The in-game date, elapsed outbreak day, growth, public awareness, stability and military response update during the session.

Open **VISE Menu → Night Fever VI → National report and recent broadcasts** to see regional totals and the last six reports. Bulletins appear on the HUD and may also appear on the in-game phone if supported. All reports are fictional.

| Active cases | Response |
| --- | --- |
| 1 | Local dispatch investigates unexplained incidents. |
| 50 | Rumors and local coverage begin. |
| 500 | Hospitals separate fever cases. The federal flu-like outbreak announcement comes at 1,000. |
| 2,500 | Emergency declarations and local quarantine begin. |
| 10,000 | The Guard mobilizes. Schools close. |
| 50,000 | Evacuation orders and checkpoints begin. Regional martial law starts at 75,000. |
| 100,000 | Federal forces intervene as services fail. Public acknowledgment of reanimation requires time and awareness. |
| 500,000 | Leonida loses grid power. Guard patrols engage walkers. Evacuation traffic peaks. Nationwide martial law depends on geographic spread, growth and stability. |
| 1 million | Containment can fail under sustained pressure across at least six regions. |
| 2 million | Operation Cobalt requires national martial law and at least 30 game minutes of failed containment. |
| 5 million | Federal command collapses. Traffic and patrols thin out. |

During the blackout, distant artificial lights and nearby public object lights dim. Headlights, baked lighting and some building lights can remain visible. The game determines how many cars it can stream. Nearby civilian drivers receive a shared outbound destination. Patrols use up to six armed NPCs, with an officer or local pedestrian model if uniformed models are unavailable. The VISE panel shows patrol size and recent traffic orders.

The **30-second** warning shows the fixed sector, distance and direction. Change it to 15–90 seconds or disable Cobalt in VISE. The warning works with the regular stats panel hidden. Missing aircraft, a lost overlay or leaving the area cancels the pass. Jets, explosions and fire run locally. Each pass also affects five simulated sectors, temporarily interrupting offscreen encounters for one game hour. Returning to human mode clears the simulation, patrol control and blackout. Damage and game fires may persist.

## Finding the infected

If a map update fails, the mod retries it after two seconds while bites, transformations and hunting continue.

Start zombie mode on foot with **Z** or **LS + RS**. Markers appear automatically on the native map. If you use map filters, enable **Night Fever** for infected people and **Wave reserves** for future spawns.

| Marker | Meaning |
| --- | --- |
| Gold diamond | A bite, scratch, revival, or newly infected zombie. The highlight lasts 45 seconds after turning or spawning. |
| Gold plus | The original bite or spawn site once the hunter moves over 14 metres away. The 16 newest sites can remain until the highlight expires. |
| Red dot | A hunter. The pin follows the character. |
| Red ring | Last known position or a simulated offscreen infection with a saved location. |
| Red bullseye | Other infected in this area. Use the individual pin pages for exact positions. |
| Purple square | An area with wave zombies waiting to spawn. It marks an area, which can include water. Exact positions are chosen on walkable ground when loaded. |

**Place a waypoint** near the street you want to inspect. After gameplay resumes, reopen the map to see that region split into 16 smaller areas and nearby hunters prioritized. Without a waypoint, detail follows you. The marker code reads your waypoint and leaves it in place.

Open **VISE Menu → Night Fever VI** to hide reserve areas or recent sites, or turn off the entire layer. The **Individual pin page** slider appears above 192 located cases. Page one favors new cases, or those nearest your waypoint. Remaining cases are represented by groups on the map. The game may hide overlapping pins when zoomed out. Map icons and labels depend on VISE support. If the custom map bridge is unavailable, the script uses stock markers.

## Hourly waves

Starting zombie mode starts the clock, even before you bite anyone. Every 60 elapsed in-game minutes, **2,000** more zombies join the pack. Every third hour, the wave arrives first, then the entire pack doubles. Starting from zero, with no other infections or deaths, the totals are 2,000 at hour one, 4,000 at hour two, 12,000 at hour three and 36,000 at hour six. Skipping forward catches up in order. The configured pack limit still applies.

Each wave adds five zombies to each of 400 map areas. **PACK** includes these reserves. **SPREAD** counts secondary infections. Areas with previously observed civilians can gain simulated infections while you are away. Unvisited areas keep their wave population until you visit. On loaded streets the mod looks for a civilian model and a safe spot near you, then brings in about one hunter per second. Failed placement leaves that zombie in reserve. The mod limits wave spawns to 24 nearby and 160 active across the map, with a further pause at 96 nearby infected. This keeps the game from trying to run thousands of pedestrian tasks at once.

In **VISE Menu → Night Fever VI**, use **New zombies per game hour** and **Virus doubling every game hours** to change the two rates separately. Set either to zero to disable it. Large waves advance existing outbreak stages faster, including the military response. Returning to human form or reloading ends the session and clears the counts.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Become a zombie | Z | Hold LS and click RS |
| Return to human and end the outbreak | 0 or Numpad 0 | Hold LS and click RS |
| Bite or bite again | B | Click RS |
| Scratch a fresh target | L | Hold LB and click RS |
| Headbutt a car (face it on foot) | H | Hold RB and click RS |
| Open VISE Menu | Insert or F4 | |

Face a living pedestrian on foot within **2 metres** for a bite or **1.75 metres** for a scratch. Tap the button once. Both attacks lock onto one nearby target. A wall, a victim escaping the hold or the game unloading someone can still interrupt an attack.

- **Bite** prioritizes civilians over pack members. A tap can pick up someone entering reach over the next 0.42 seconds. The attacker steps in and pulls the target close. Player and NPC bites aim for the neck and also connect in a close upper-body hold if the head moves. Neither person is teleported. The victim drops where the bite lands, gets back up and hunts. The transition takes about 3.4 seconds plus any time needed to stand. A successful bite restores stamina. Recovery takes 1.76 seconds. A single tap in the last 0.70 seconds of recovery queues the next attack.
- **Moving targets** can be bitten during a close pass, before the animation reaches its usual impact frame. Up to four NPC hunters check the last few steps of a chase every frame. They start standing bites within 1.08 metres. The victim can keep running until the hunter is close enough to grab them. Once the bite makes contact, recoil, a stumble or a shoulder blocking the view can no longer cancel the hit while both people remain close and loaded.
- **Scratch** starts a random **5–60 in-game minute** delay. The HUD shows how many game minutes the victim has left at contact. Unchecking **Fast scratches** changes subsequent scratches to 2–4 game hours. A second scratch keeps the original deadline. A bite takes priority. At expiry the civilian drops, then rises as an infected NPC. A seated civilian has to exit first.
- **Repeated bites** on the same person can remove one limb every five landed bites. Forearms and calves go first. The mod tries a game fragment break and falls back to hiding bones on supported rigs. A real break can remain after the outbreak is cleared.
- **Tearing** uses the attacker's pulling motion, the victim's recoil, blood, and a small temporary meat prop from the installed game. The skin mesh stays intact. Only props created by this effect are removed.

- **Step assist** gives the player a short approach task of up to 0.42 seconds when the pull stalls before contact. It only targets the pedestrian already grabbed. The game handles the movement. The mod checks for an unobstructed path at the grab, then reuses that result while both people stay on the same short path. Moving off that path forces a new check. A new obstacle entering the path during a hold can take time to register.

## Outbreak rules

- Zombies approach cars when there is no prey on foot nearby. Face a car at arm's reach and use **H** or **RB + RS** to damage the body and attempt to smash the matching window. Front and rear hits target the windshield and back glass. Visible damage varies by car.
- To grab a rider, stand beside the **occupied side window** of a stopped car. Headbutt once and stay close. Both player and AI zombies can use this attack. When the glass breaks, the zombie reaches in and opens that door. The mod uses the game's exit motion, then pulls the victim down and feeds on contact. The attack can fail if the seat changes, the car accelerates, the glass resists or the victim cannot exit. Players and mission characters are excluded.
- Zombies move faster while roaming and chasing. They can tackle after a run-up of over seven metres, bend down and feed. Only the first hit spreads the infection. Up close they can also use standing bites. The game controls actual running speed, pathfinding and animation.
- **Swimming** is automatic. Start on foot, then enter the water. The player and infected NPCs have drowning disabled and keep their stamina. During long swims the mod also renews air when the game reports a valid breath limit. It restores normal breathing when you end zombie mode.
- **Boat pursuit** starts when hunters have no closer prey to chase. A walker can approach an occupied boat from up to 46 metres away or an empty one within 28 metres. A swimmer can acquire a boat up to 82 metres away. Hunters favor occupied boats and follow their movement. They swim alongside the hull, try a different side if blocked and resume hunting on shore. Player and mission boats are excluded. Swimming zombies cannot board, pull passengers out, or bite underwater. Obstacles, steep banks and fast boats can prevent contact.
- Infected NPCs can pursue nearby land animals. Animals provide food and are excluded from every infection and reanimation path. Swimmers and divers can be followed back to shore.
- With reanimation enabled, the mod scans for dead civilians within **110 metres** during an outbreak. It also checks vehicle seats. The game has to expose the death to the mod. The first revival attempt starts about 3.4 seconds after detection. Failed attempts retry on the same person. This also applies if a scratched civilian dies early. Players, animals, mission characters and anyone killed by a recognized headshot stay excluded.
- **Deaths inside cars** get a separate scan of the driver and three passenger seats. The revived occupant gets a normal exit task. If the car is nearly stationary, the mod opens the matching door first. After two failed attempts in a slow car, the mod clears the old seated task once and retries. They start hunting on foot. A permanently trapped occupant may remain inside.
- Infected civilians have **10x** a regular person's health. Once infected and turning or hunting, the mod restores body damage and tries to revive them after fatal injuries. A recognized gunshot to the head ends the infection and excludes that body from reanimation. This rule applies to NPCs. The player's normal health rules still apply. The game can remove actors completely, and damage detection depends on the hit data it reports.
- Nearby civilians flee. Some more distant witnesses watch or raise their hands briefly before retreating. The script interrupts phone, item, scenario, vehicle entry and weapon tasks on zombies.
- NPCs use a sprint task speed of **6.6**. With sprint disabled, the normal chase speed tops out at 4.4. The engine determines the actual pace. Infected NPCs swim after visible prey or swim around on their own. They resume land movement on shore. Feeding requires contact on land.
- **Teleporting leaves the outbreak in its own area.** Distant infected stay counted. On your return within 95 metres, the mod checks for the original. If the game unloaded that character, the mod tries to restore their model, infection stage and bite count near the saved coordinates. Their clothes and exact wounds can change.
- **Off-screen spread** starts after a jump of at least 150 metres from an infected area. The game unloads distant streets, so Night Fever simulates infections there. It uses recently seen civilians first, then generates additional cases from local character models. Every four seconds of gameplay away from the area, one to five people can turn. Each area gains up to 24 simulated cases by default. The mod adds them to PACK and SPREAD once. It restores them gradually when you return and the game can place them. Turn off NPC spread to stop growth. The outbreak and its history last for the current zombie session.
- **Police** who notice an infected NPC attacking someone can engage it in combat. A witness can request a police response to that attacker. The game decides whether to accept the request and whether the officer fires. Night Fever does not set a wanted level on the player for NPC attacks.
- Idle walkers pick a destination ahead of them. Up to four hunters per frame receive new routes when they stop making progress. A second stall can trigger a short step on walkable ground. The game handles collisions and pathfinding. Hunters check nearby targets first, prefer occupied cars and use the correct door for each seat. Up to four contact attacks play at once. Others can keep moving while they wait.
- The HUD includes pending scratch victims. Set a lower outbreak limit in the VISE window to reduce the load in crowded areas.
- Press **0** to return to human form, end the outbreak and remove temporary effects. Story missions, cutscenes, player death and character changes also end the mode. State lasts for the current session and is cleared by a script reload. Ordinary game consequences such as deaths, damage and police responses can remain.

## Visual effects

The game handles blood through damage packs, timed wounds on supported skeletons, decals and ground pools. Visibility depends on clothing, the character model and the game renderer. Night Fever draws no floating eyes, mouth lines, or blood spray on your screen. VISE Menu controls these options and displays the status HUD.

Open **Night Fever VI** in VISE Menu to switch individual behaviors and effects on or off. The status HUD can be hidden separately. Settings reset at reload. For different startup defaults, edit the `C` table in `scripts/NightFeverVI.luau` while the game is closed.
