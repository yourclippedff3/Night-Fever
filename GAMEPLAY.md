# Night Fever VI 1.29.0 - Community Edition

An offline free-roam mod for GTA VI build 1.0.2.1, VODKA and VISE 1.2.2. Start on foot and press **Z** to start the outbreak. The mod loads with zombie mode off.

## How the outbreak spreads

**Infected** shows the statewide total out of **25,000**. **Local Humans** and **Local Infected** show the living NPCs in the loaded area. Both local counters exclude the player and animals. A grab counts only after infection takes hold. Incubating scratches and pending revivals reserve space under the limit.

The first confirmed infection starts a simulation across 25 districts. Every ten game minutes, the simulation adds new infections and moves some infected between neighboring districts. Downtown has the largest population weight. Open **Show district counts** in the Night Fever menu for a north-up view of the off-screen population. An asterisk marks your district and D marks downtown. Use **District spread %** to adjust growth. Zero pauses new district infections. Time skips process at most six steps at once.

As you travel, the mod transfers district cases to individual walkers on nearby sidewalks. Each transfer keeps the statewide total unchanged. The mod checks for a clear spot out of view, 38 to 110 metres away, with at least 15 metres between new arrivals and tracked infected. A crowded street delays arrivals. The system aims for up to 38 nearby infected downtown and 16 elsewhere through these transfers. Bites, waves and revivals can add more. The game runs individual walking and hunting tasks for loaded NPCs. The remaining districts use population counts.

## Outbreak protocols

Threat stars use the statewide total. They are independent of the player's wanted level.

| Stars | Statewide infected | Response |
| --- | ---: | --- |
| 1 | 500 | Police cruisers respond to attacks |
| 2 | 1,250 | Ambulances and additional cruisers |
| 3 | 2,500 | Quarantine checkpoints and screening |
| 4 | 5,000 | Guard mobilization |
| 5 | 7,500 | Civilian flights grounded and maximum downtown unrest |
| 6 | 12,500 | Military aircraft, additional armor, blackout and building fires |

Evacuation orders and gridlock begin at 8,500, regional martial law at 9,000 and federal intervention at 10,000. Low stability can bring nationwide martial law at 12,500. Sustained breakdown at 15,000 starts the containment timer. Operation Cobalt requires at least 17,500 infected and 30 in-game minutes of failed containment. Government command collapses at 22,500. At 25,000, new infections pause until space opens. Existing district walkers can still enter the loaded area.

Open **VISE Menu → Night Fever VI → Recent broadcasts** for the last six fictional reports.

## What changes on the street

Open the **Night Fever VI** panel to see how many officers, Guard members, crewed vehicles and rioters are in the loaded area. The screening line counts civilians waiting for admission.

* The mod requests 5× the usual foot traffic within 650 metres of the downtown tower and 2× elsewhere. Curfews, evacuation, streaming and crowd limits reduce actual totals. Extra civilian spawns favor less common models and skip models with three loaded examples. Existing residents and uniformed groups can repeat.
* Witnesses can call in an attack. A marked Police Stanier G2 starts on an out-of-view road 108 to 137 metres away. Its driver follows the incident with the siren on and gets out after slowing down nearby. If the game cannot supply a clear road or driver, the mod waits. Officers already in the area can still respond. Civilian crimes can also lead to vehicle pursuits.
* **Quarantine zones** are run by soldiers. From 2,500 infected one is set up on a clear road near you, fenced on all four sides with a wall of parked military vehicles behind the fence, up to 16 uniformed soldiers with rifles, a screening line, medical tents and a coned-off isolation corner. Cars coming at any side stop and queue, and cars caught inside are removed. The panel counts what is really standing and says what failed to load. Holding the cars follows Leonida Viva by XAndromedaXR. The soldiers shoot the infected. One in five people fails screening. When you are at Mile Zero Air Station, the zone is built there instead.
* The zone closes below 1,750 infected, at Cobalt and at government collapse. When you travel more than 330 m away it is removed, and a new one starts where you are. The main panel shows how far away it is.
* When no clear road is found, a small checkpoint is used. Screening opens where the game returns a usable site. Workers can place barriers and queue civilians. A checkpoint stays open through small changes in headcount, then closes below 7% or during collapse.
* Nearby slow, grounded civilian planes receive engine shutdown and pilot exit orders. Airborne, mission and player aircraft are exempt. Helicopters and armor can join at 40%. Military crews need suitable models, positions and targets.
* The blackout turns off distant city lights, hides known street light posts within about 350 metres, and sets buildings on fire. The posts disappear while hidden. It is not confirmed that every street light's glow goes with its post. Windows, signs and car lights stay on. Two optional switches in the menu are off by default. **Black out building fixtures and skyline glow** hides known fixtures and neon signs. **Cut street, window and sign lights at night** holds the night lighting and moves the game clock to noon between 21:00 and 05:00, with outbreak time running separately. Both are unconfirmed in the game. The older per-object dimming option stays off by default because it previously caused a crash.
* **Evacuation gridlock** starts with the evacuation orders at 8,500 infected and lasts until Operation Cobalt or government collapse. Every civilian car and motorbike the game has loaded, at any distance, is sent to **Mile Zero Air Station**, the military base on Goose Key. Civilians on foot within 110 metres walk that way in stages. Anyone with a zombie within 24 metres is left to run. Zombies, police, soldiers and story characters keep their own behavior. Drivers near the front of the line crawl while those behind close up, so the line packs together.
* The jam asks the game for three times the normal traffic and twice the usual distance for keeping cars loaded. More traffic stops being requested at 220 loaded vehicles. **Most vehicles loaded in the gridlock** changes that limit. Raise it for a longer line, or lower it if the game slows down. The line can only be as long as the cars the game keeps loaded, and it follows you as you move.
* **Riots** are fights between civilians on foot near you, up to about 46 people at level 3 when that many are around. Bystanders without a partner join the nearest fight. Downtown they start at 1,250 infected and reach level 3 at 7,500. Elsewhere they start at 10,000 and reach level 2. **Test a riot** in the menu starts and stops a level 3 riot at any infection count. People start with fists. If nobody swings, the mod forces the order, then hands out baseball bats. The main panel and the menu show whether it is working or which step failed. The fight orders follow the Riot Mode in Kerosene by ACDevkit and contributors (MIT licence).
* The mod also adds its own cars, each with a driver, that only drive to the base. It lines them up on the right-hand side of roads that lead there and leaves the oncoming side alone. On a divided road, that is the right-hand carriageway. It works within about 430 metres of you, so quiet roads and bridges fill up too. On open roads you can see them appear from about 70 metres away. **Cars the mod may add** sets the most at once, 60 by default. It stops early when the game's vehicle or people lists are 70% full. Added cars are removed when they fall about 450 metres behind you or never get a driver. When the jam ends, the ones you can't see are removed and the rest drive off.
* **Send everyone to my map waypoint** and **Send everyone to where I stand** pick a different destination, and the mod remembers it. **Send everyone to the military base** goes back. The base position is approximate. It comes from "GTA VI Landmarks Data" by gtadb.org and contributors (https://map.gtadb.org), used under CC BY 4.0.
* Use **Test gridlock** in the menu to start and stop the jam at any infection count. The main panel gets a GRIDLOCK line while the jam is on. **Cars heading there** shows how many loaded civilian cars have orders to drive to the base. The other lines count the cars the game really has loaded, how many are stuck and how far the stuck cars reach, then say whether the gridlock is working. Stay in one place while you check.
* The blackout and building fires start by themselves at 12,500 infected, half of the statewide limit. They last until you return to human or clear the outbreak. The mod skips a step interrupted by a crash.
* The search checks above and below your viewpoint for separate rooftops at least 68 metres apart. It aims for three towers and three smaller buildings, retrying after six seconds if fewer than three sites qualify. Each building gets priority for one flame before extra flames start. The mod renews fire effects throughout the outage within 1.5 km. The game needs to stream suitable roofs and particles. Dense black smoke uses projected textures and may appear through scenery.

**Slowing new arrivals** activates at 86 people or 68 nearby infected. Extra civilian spawns and new waves pause. At 112 people, new patrols and evacuation traffic are also limited. Normal rates resume at 64 people or fewer with at most 50 nearby infected. The game may unload unseen idle infected under load. Their saved locations and bite histories allow them to return.

This feature is based on local headcount. It cannot measure GPU memory or prevent graphics driver failures.

## Aircraft

Patrol planes fly level across the district at 58 metres per second. After the pass there is a cooldown before the next plane approaches from another direction. Helicopters follow a wider orbit at about 5.4 degrees per second. Cobalt jets fly parallel at 87 metres per second. The script controls the flight paths and corrects heading drift.

## Operation Cobalt

**Save first.** A live 1.18.0 test crashed at impact. This revision removes the full object scan and uses the normal pedestrian updates. It cancels before launch if fewer than seven follow-up drop points have loaded terrain. Start near street level if a rooftop pass cancels. These changes have only been tested in simulation.

**Live damage, bright flashes and camera shake.** Fires and explosions can injure you. Vehicle damage, deaths and broken objects can outlast the strike. Turn off **Strike flash and glow** to suppress the scripted flash and blast lighting. Turn off Cobalt airstrikes to disable the feature.

### Launch one strike

1. Start zombie mode in free roam with the outbreak and Cobalt airstrikes enabled. Keep the VISE overlay on.
2. Face an open area. Open **VISE Menu > Night Fever VI** and select **Arm Operation Cobalt**. Select **Confirm live strike** within 12 seconds. Use **Disarm** to back out.
3. Watch the direction and distance. The target is about 155 metres ahead when ground can be found there. The game checks other directions if needed. The default warning is 30 seconds and can be set from 15 to 90 seconds. Select **Cancel Cobalt strike** before impact to stop it.

The manual strike works at any infection level. It leaves automatic authorization, sector progression and the one-time downtown event intact. Leaving the area or losing the HUD during the warning cancels the pass. The jets must arrive for impacts to begin.

### What comes down

Every pass drops a line of explosive charges and starts fires. Manual strikes and the first authorized downtown strike add a central blast and a 168-metre casualty sweep. The automatic downtown event requires a loaded road near the high tower. During the warning, the mod checks for individual cars and objects near each drop. It rechecks those targets before applying damage. The outer limit is 88 metres on ordinary raids and 168 metres on heavy strikes. The script skips the player and protected actors during the casualty sweep. The vehicle shock skips your current car. Those checks cannot prevent damage from game explosions, impacts or fires.

During the warning the mod looks for space for up to three temporary three-storey buildings. Crowds, roads, slopes and unavailable models can reduce the number. Each floor falls separately. The strike also breaks supported object fragments, throws cars, and sets off secondary blasts along nearby facades. Before impact it checks for walls at multiple heights, even if the blackout has not started.

Up to six suitable standalone structures can be temporarily hidden with their collision disabled. When the model loads, a separate copy tilts and falls into the debris. Towers baked into the permanent map can show blasts and fires but stay standing. Smoke and fire particles depend on the available game effects. No Cobalt smoke is drawn over the camera.

The mod clears its wreckage and restores hidden structures after 100 seconds, on leaving the area, when a new pass begins or when the outbreak ends. Return to human mode to restore lighting. Check vise.log for Cobalt hit and aftermath counts.

## Finding the infected

If a map update fails, the mod retries it after two seconds while bites, transformations and hunting continue.

Start zombie mode on foot with **Z** or **LS + RS**. In the map filters, look for **Night Fever - Infected**.

| Marker | Meaning |
| --- | --- |
| Gold diamond | A bite, scratch, revival, or newly infected zombie. The highlight lasts 45 seconds after turning or spawning. |
| Gold plus | The original bite or spawn site once the hunter moves over 14 metres away. The 16 newest sites can remain until the highlight expires. |
| Red dot | A hunter. The pin follows the character. |
| Red ring | Last known infected position. |
| Red bullseye | Other infected in this area. Use the individual pin pages for exact positions. |

Place a waypoint to prioritize infected near that street. Without a waypoint the map prioritizes your area.

Open **VISE Menu → Night Fever VI** to hide recent sites, or turn off the entire layer. The **Individual pin page** slider appears above 192 located cases. Page one favors new cases, or those nearest your waypoint. Remaining cases are represented by groups on the map. The game may hide overlapping pins when zoomed out. Map icons and labels depend on VISE support. If the custom map bridge is unavailable, the script uses stock markers.

## Hourly waves

The first wave starts after 12 seconds. Every in-game hour another small wave can begin. By default, up to two existing civilians become infected at least four seconds apart. The mod prefers people near the action, 14 to 105 metres from you and at least 16 metres from the previous carrier. If too few people qualify, the wave stays small. Time skips never stack missed waves.

Use **New infections per wave** to choose zero to five. Waves require outbreak response and NPC spread. Setting the slider to zero stops waves while bites and reanimation continue. **Spread** counts secondary infections.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Become a zombie | Z | Hold LS and click RS |
| Return to human and end the outbreak | 0 or Numpad 0 | Hold LS and click RS |
| Bite or bite again | B | Click RS |
| Scratch a fresh target | L | Hold LB and click RS |
| Headbutt a car (face it on foot) | H | Hold RB and click RS |
| Open VISE Menu | Insert | |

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
- **Water bites and boarding.** Face a swimmer within 1.36 metres and press Bite. Infected NPCs can also bite swimmers. Hunters can approach and attempt to climb aboard nearby slow boats. Mission and player boats are excluded. Hull shape, speed and obstacles can prevent boarding.
- Infected NPCs can pursue nearby land animals. Animals provide food and are excluded from every infection and reanimation path. Swimmers and divers can be followed back to shore.
- With reanimation enabled, the mod scans for dead civilians within **110 metres** during an outbreak. It also checks vehicle seats. The game has to expose the death to the mod. The first revival attempt starts about 3.4 seconds after detection. Failed attempts retry on the same person. This also applies if a scratched civilian dies early. Players, animals, mission characters and anyone killed by a recognized headshot stay excluded.
- **Deaths inside cars** get a separate scan of the driver and three passenger seats. The revived occupant gets a normal exit task. If the car is nearly stationary, the mod opens the matching door first. After two failed attempts in a slow car, the mod clears the old seated task once and retries. They start hunting on foot. A permanently trapped occupant may remain inside.
- Infected civilians have **10x** a regular person's health. Once infected and turning or hunting, the mod restores body damage and tries to revive them after fatal injuries. A recognized gunshot to the head ends the infection and excludes that body from reanimation. At six stars, confirmed lethal military shots can also kill infected NPCs. The player's normal health rules still apply. The game can remove actors completely, and damage detection depends on the hit data it reports.
- Nearby civilians flee. Some more distant witnesses watch or raise their hands briefly before retreating. The script interrupts phone, item, scenario, vehicle entry and weapon tasks on zombies.
- **Night pursuit.** Hunters request 23% more sprint speed from 20:00 until 06:00. They can leap, try to climb obstacles and strike a windshield from the hood. Four or more hunters can push recognized movable gates. Navigation and collision still limit access.
- **Leaving an area.** Distant district walkers return to the simulated population once out of view. Individually tracked bite victims retain their last known locations for restoration. The map shows individual records and groups. The menu shows district totals.
- **Police** arrive in cars for scripted dispatches. Base-game police behavior and wanted responses remain under game control.
- Idle walkers pick a destination ahead of them. Up to four hunters per frame receive new routes when they stop making progress. A second stall can trigger a short step on walkable ground. The game handles collisions and pathfinding. Hunters check nearby targets first, prefer occupied cars and use the correct door for each seat. Up to four contact attacks play at once. Others can keep moving while they wait.
- Ambient sirens, static and wind depend on installed sound files or supported game events.
- Press **0** to return to human form, end the outbreak and remove temporary effects. Story missions, cutscenes, player death and character changes also end the mode. State lasts for the current session and is cleared by a script reload. Ordinary game consequences such as deaths, damage and police responses can remain.

## Visual effects

The game handles blood through damage packs, timed wounds on supported skeletons, decals and ground pools. Visibility depends on clothing, the character model and the game renderer. Night Fever draws no floating eyes, mouth lines, or blood spray on your screen. VISE Menu controls these options and displays the status HUD.

Open **Night Fever VI** in VISE Menu to switch individual behaviors and effects on or off. The status HUD can be hidden separately. Settings reset at reload. For different startup defaults, edit the `C` table in `scripts/NightFeverVI.luau` while the game is closed.
