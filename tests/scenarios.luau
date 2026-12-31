-- Isolate scenario locals from the runtime and native doubles in the combined harness.
local function runTests()
local defaultHourly,defaultDouble=C.hourly,C.dblHours
-- Run the first grab on a fresh load with the shipped map setting.
-- A reset before the first pin used to hide a production startup failure.
local shippedMap=C.mapBlips
-- Test ordinary bites, scratches, etc. without independent population waves.
-- Exercise time-based population changes separately below.
C.hourly,C.dblHours,C.outbreak=0,0,false
local tests = 0
local function check(value,label)
    assert(value,label)
    tests += 1
    print("PASS",label)
end
-- The pack clear key is gone: reset between sections by toggling human, then zombie.
local function resetPack()
    if player then step(50,"0") end
    step(50,"Z")
end
menuFn()
step(100,"B")
check(not player and snapshots==0 and #orders==0,"disabled mode is inert")
mission=true
step(100,"Z")
check(not player,"mission blocks toggle")
mission=false
peds[me].riding=true
step(100,"Z")
check(not player,"on-foot activation")
peds[me].riding=false
step(100,"Z")
check(player==me and hasMotion and (if C.sounds then string.find(audioCalls[1],"idle_short") else #audioCalls==0),
    "keyboard toggle, bite motion and edition-specific audio")
local protectedCases = {"animal","player","mission","riding","dead","wall","swimming","ragdoll"}
for i,reason in ipairs(protectedCases) do peds[ped(i+1,0,0.6)][reason]=true end
ped(10,0,-0.6)
ped(11,0,2.4)
peds[ped(12,0,0.1)].z=1.3
step(100,"B")
check(pack==0 and #orders==0,"reject players, animals, missions, cars, dead, walls, swimmers, ragdolls, behind, range and height")
local first=ped(13,0,1.1)
step(50,"B")
check(pack==1 and cases[first].phase=="grab" and bites==0,"reserve grab in front")
Pack.nextBlips=0
Pack.blips()
check(shippedMap and player==me and cases[first].phase=="grab" and next(Radar.pins) and not failed.stopped,
    "first ever marker is placed during grabbing before any reset")
peds[first].x,peds[first].wall=1.05,true
advance(550)
check(pack==0 and bites==0 and validation.reach,"lost sight cancels bite during converted animation")
peds[first].x,peds[first].wall=0,false
advance(1400)
step(100,"B")
advance(550)
check(bites==1 and turning==1 and validation.fed==1 and #audioCalls==(if C.sounds then 2 else 0),
    "timed infection, edition-specific sound and stamina")
check(Radar.pins["z"..cases[first].mapId] and message~="Grabbing..." and player==me,
    "player bite moves past Grabbing with markers on at startup")
check(cases[first].held==me and attacks[me].separation<0.24 and peds[first].stains[FACE] and peds[first].stains[CHEST_L] and peds[me].stains[FACE],"jaw contact, hold, victim and attacker blood")
check(peds[first].blocked,"ambient event suppression")
check(peds[first].marks==10 and peds[me].marks==3,"two tooth arcs and a three-patch jaw stain")
step(50,"B")
check(pack==1 and bites==1,"cooldown and repeat-bite guard")
for n=2,12 do peds[handle(n)]=nil end
local second=ped(14,0,7)
advance(1600)
check(peds[first].fell and not cases[first].held and cases[first].phase=="turn" and validation.pool>=2,"fall after the first bite, blood pools and release")
check(not peds[first].warps and not peds[first].stagger,"no teleport or forced retreat during the turn")
advance(4100)
check(not peds[first].steps and not peds[first].warps,"victim gets up at the bite site")
check(cases[first].phase=="hunt" and validation.chase[1]==first and validation.chase[2]==second,"turned NPC receives chase task")
C.collapse=true
peds[second].y=peds[first].y+0.90
advance(1000)
check(spread==1 and pack==2 and bites==1 and cases[second].phase=="turn","NPC bite spreads without player input")
check(cases[second].mapId and Radar.pins["z"..cases[second].mapId] and not failed.stopped,
    "first secondary NPC infection is tracked without interrupting the bite")
C.mapBlips=false
check(peds[second].stains[FACE],"secondary infection also adds visible blood")
check(peds[first].marks==13 and peds[second].marks==10,"AI jaw and new victim receive their own marks")
C.cap=2
local third=ped(15,0,1.3)
advance(1250)
check(peds[second].fell and peds[second].stains[FACE] and cases[second].phase=="turn","optional collapse preserves infection")
peds[first].y=40
advance(4800)
check(cases[second].phase=="hunt" and not peds[second].wound,"recover and hunt after optional collapse, wound closed")
C.collapse=true
step(50,"B")
check(pack==2 and not cases[third],"outbreak cap bounds player and NPC bites")
-- Repeated bites on an already-turned victim eventually tear a limb off.
peds[first].y=40
peds[second].x,peds[second].y=0,1.1
for i=1,4 do step(50,"B"); advance(600); advance(1400) end
check(validation.severed and #validation.severed==1 and validation.severed[1][1]==second,"repeated bites tear a limb off")
advance(700)
check(validation.breakConfirmed and validation.breakConfirmed[second],"fragment break confirmed for severed limb")
peds[second].y=2.0
peds[first].entering=true
advance(400)
check(peds[first].interrupted and not peds[first].entering and cases[first]~=nil,"cancel entry at the pack cap")
peds[first].riding=true
advance(450)
check(peds[first].exited and cases[first]~=nil,"force exit after unexpected seating")
advance(1900)
check(cases[first].phase=="hunt" and not cases[first].paused,"resume hunting after recovering")
peds[first].phone,peds[first].busy,peds[first].item,peds[first].armed=true,true,true,true
advance(700)
check(not peds[first].phone and not peds[first].busy and not peds[first].item and not peds[first].armed,"phone, prop, scenario and weapon suppressed")
peds[first].health=15
advance(350)
check(peds[first].health==1000 and peds[first].maxhp==1000,"100 base health gives 1000 and body damage restores")
peds[first].health=0
peds[first].dead=true
advance(350)
check(not peds[first].dead and cases[first].phase=="hunt","fatal body damage revives")
C.cap=14
peds[first].headshot=true
peds[first].dead=true
peds[second].model="replacement"
advance(350)
check(pack==0 and peds[first].dead,"fatal headshot stays dead and reused handle dropped")
check(not peds[first].blocked and not peds[first].rate,"restore ambient event setting and movement rate on release")
step(50,"B")
peds[third].y=5
advance(600)
check(pack==0 and bites==5,"moving out of reach cancels the grab")
advance(1350)
peds[third].y=1.2
step(50,"B")
step(50,"0")
advance(600)
check(not player and pack==0 and bites==0 and validation.cleared,"human toggle during grab cancels the pack")
trigger,lStick,overlay=true,true,false
step(50)
trigger=true
step(50)
advance(550)
check(player==me and bites==1,"controller toggle and bite with no HUD")
restoreFn()
step(50)
check(not player and pack==0,"VISE restore event")
check(not peds[third].blocked and not peds[third].wound and not next(peds[third].stains),"reset clears mod stains and blocking state")
step(50,"Z")
cutscene=true
step(100)
check(not player,"cutscene ends mode")
cutscene=false
step(50,"Z")
peds[me].dead=true
step(50)
check(not player,"death ends mode")
peds[me].dead=false
step(50,"Z")
step(50,"B")
peds[third]=nil
advance(550)
check(pack==0 and bites==0,"despawn during grab")
unloadFn("reload")
check(not player and pack==0 and next(failed)==nil,"clean reload without runtime errors")
for h in pairs(peds) do if h~=me then peds[h]=nil end end
worldClock=1390
local carrier=ped(16,0,0.85)
local runner=ped(17,0,4)
local onlooker=ped(18,0,9)
local mediator=ped(19,0,12)
step(50,"Z")
step(50,"L")
advance(700)
check(exposed[carrier] and exposedCount==1 and not cases[carrier] and peds[carrier].mission,"scratch pins a living civilian without an immediate turn")
local delay=exposed[carrier].deadline-gameMinute
check(C.fastScratch and delay>=5 and delay<=60,"default incubation lasts five to sixty game minutes")
check(peds[runner].flee and peds[onlooker].watch and peds[mediator].plead,"fleeing, onlooker and hands-up reactions")
advance(2000)
check(peds[onlooker].flee and peds[mediator].flee,"onlookers retreat after reacting")
step(50,"L")
advance(1200)
check(exposedCount==1 and exposed[carrier].deadline==delay,"a second scratch does not reroll the deadline")
peds[carrier].y=160
worldClock+=delay-1
advance(950)
check(not peds[carrier].dead and not cases[carrier],"incubating outside the normal radius across midnight")
worldClock+=1
advance(1000)
check(peds[carrier].dead and not cases[carrier],"delayed death when the game clock reaches the deadline")
peds[carrier].y=0.82
C.spread=false
advance(5500)
check(not peds[carrier].dead and cases[carrier].phase=="hunt" and exposedCount==0,"same scratched civilian rises and turns")
resetPack()
check(not peds[carrier].mission and not next(pinned) and peds[carrier].maxhp==100,"release scratch ownership and health")
step(50,"L")
advance(1250)
step(50,"B")
advance(650)
check(exposedCount==0 and bites==1 and cases[carrier].biteCount==1,"bite overrides pending scratch")
advance(4050)
peds[carrier].hit,peds[carrier].health,peds[carrier].shooter=21030,850,me
peds[me].shooting=true
advance(450)
check(peds[carrier].dead and not cases[carrier],"verified firearm head impact kills despite high health")
resetPack()
local stuck=ped(20,0,1.25)
-- Immobilize both actors to keep a real gap despite the new forward step.
peds[me].x,peds[me].y,peds[me].stuck=0,0,true
peds[stuck].stuck=true
step(50,"B")
advance(1900)
check(not cases[stuck] and bites==0 and not peds[stuck].stains,"no infection across a gap when alignment fails")
peds[stuck].y,peds[stuck].neckOffset=0.40,0.54
step(50,"B")
advance(1900)
check(cases[stuck] and bites==1,"a secure close hold still lands when the neck joint is offset")
peds[me].stuck=false
resetPack()
step(50,"L")
advance(980)
resetPack()
check(exposedCount==0 and not peds[stuck].mission and not next(failed),"reset clears scratched civilians and pending timers")
-- Exercise the actual scheduler, including both bounds of the game-clock delay.
resetPack()
for h in pairs(peds) do if h~=me then peds[h]=nil end end
local function emptyStreet()
    -- Clear fixture actors while the outbreak is off. Otherwise an old
    -- corpse can be remembered as an unloaded victim in the next test.
    if player then step(50,"0") end
    for h in pairs(peds) do if h~=me then peds[h]=nil end end
    pool,vehicles={me},{}
    worldClock=1380
    step(50,"Z")
    Pack.pool=nil
end
for i,delayMinutes in ipairs({5,60,120,240}) do
    C.fastScratch=delayMinutes<120
    emptyStreet()
    local h=ped(30+i,0,1.67)
    scratchRoll=delayMinutes
    step(50,"L")
    peds[h].x=0.25
    advance(800)
    check(exposed[h] and exposed[h].deadline==delayMinutes and peds[h].flee,"moving scratch target, delay "..delayMinutes)
    worldClock+=delayMinutes-1
    advance(850)
    check(not peds[h].dead and not cases[h],"no early turn before "..delayMinutes.." minutes")
    worldClock+=1
    advance(800)
    check(peds[h].dead,"scratch expires after midnight at "..delayMinutes.." minutes")
    advance(5500)
    check(cases[h] and cases[h].phase=="hunt" and peds[h].kept>1,"scratch reanimation, continued cleanup protection")
end
scratchRoll=nil
C.fastScratch=true
emptyStreet()
local slider=ped(33,0,1.63)
step(50,"B")
peds[slider].x=0.26
peds[me].y=0.39
step(70)
peds[me].y=0.68
advance(900)
check(cases[slider] and cases[slider].phase=="turn" and attacks[me].ripped and validation.strip,"moving bite, pull-away and visible piece")
peds[me].y=0
advance(1500)
check(#pieces==0 and validation.created==validation.deleted,"temporary props removed after feeding")
emptyStreet()
local function corpse(n,x,y)
    local h=ped(n,x,y)
    peds[h].dead,peds[h].health=true,0
    return h
end
local walker=corpse(34,0,5)
local pet=corpse(35,1,1)
peds[pet].animal=true
local scriptActor=corpse(36,-1,0)
peds[scriptActor].mission=true
local distant=corpse(37,0,160)
local spectator=corpse(38,1,2)
peds[spectator].player=true
advance(600)
check(exposed[walker] and exposed[walker].corpse and exposedCount==1,"only ambient human deaths near the outbreak are queued")
check(not exposed[scriptActor] and not exposed[pet] and not exposed[distant] and not exposed[spectator],"animals, other players, distant and mission corpses excluded")
advance(5600)
check(cases[walker] and cases[walker].phase=="hunt" and peds[walker].health>0,"unbitten civilian rises from an unrelated death")
peds[walker].health,peds[walker].dead=0,true
advance(900)
check(not peds[walker].dead and cases[walker].phase=="hunt","fatal body damage does not end the outbreak")
peds[walker].dead,peds[walker].health,peds[walker].headshot=true,0,true
advance(6800)
check(not cases[walker] and not exposed[walker] and peds[walker].dead,"headshot kill stays final through repeated corpse scans")
emptyStreet()
local cancel=corpse(39,0,2)
advance(500)
step(50,"0")
check(peds[cancel].dead and not peds[cancel].mission,"human toggle leaves a pending natural death dead")
step(50,"Z")
emptyStreet()
local hunter=corpse(40,0,4)
C.spread=true
local prey=ped(41,0,20)
advance(6900)
check(cases[hunter].charge==prey and validation.chase[3]==6.6 and peds[hunter].rate>1.1,"zombie sprints at 6.6 on distant prey")
peds[prey].y=4.67
advance(500)
check(meals[hunter] and peds[prey].fell and peds[prey].getUp>timer and not meals[hunter].landed,"running tackle puts prey down before feeding")
advance(1600)
check(spread==1 and cases[prey].phase=="turn" and meals[hunter].chews>=2 and peds[hunter].crouch,"crouching zombie feeds on ground and spreads once")
advance(5200)
check(not meals[hunter] and not peds[hunter].crouch and cases[prey].phase=="hunt" and spread==1,"feeder releases and new zombie hunts")
local critter=ped(42,0,4.37)
peds[critter].animal=true
C.cap=2
advance(1600)
check(peds[critter].hits==1 and peds[critter].dead and not cases[critter] and not exposed[critter] and spread==1,"one animal damage event and no infection, even at pack limit")
C.cap=14
advance(6300)
check(peds[critter].dead and not cases[critter] and not exposed[critter] and not feedingOn[critter],"animal never rises or infects anyone")
emptyStreet()
local again=corpse(43,0,3)
advance(6500)
local small=ped(44,0,3.66)
peds[small].animal=true
advance(730)
resetPack()
check(not next(meals) and not next(feedingOn) and not peds[again].crouch and not next(pinned),"reset interrupts ground feeding and clears crouch")
emptyStreet()
local injured=ped(45,0,1.00)
step(50,"L")
advance(600)
peds[injured].health,peds[injured].dead=0,true
advance(6300)
check(cases[injured] and cases[injured].phase=="hunt","an unrelated death can cut incubation short")
emptyStreet()
overlay=true
local faceTest=ped(46,0,1.4)
step(50,"B")
advance(1080)
check(peds[me].wound and peds[me].tag==14 and peds[faceTest].tag==14283,"jaw and throat use native wound attachments")
check(not validation.eye and not validation.stream and not validation.teeth,"no blood or eyes drawn by HUD")
local peak=peds[faceTest].amount
C.hud=false
advance(360)
check(peds[faceTest].amount<peak and peds[me].wound,"native bleeding fades with status HUD off")
overlay=false
advance(2200)
check(not peds[me].wound and not peds[faceTest].wound,"mouth and neck effects stop with no renderer")
emptyStreet()
-- Head trauma, headshot, visibility, claimant and lifecycle regressions.
C.hud=true
local victim=ped(47,0,1.2)
step(50,"B")
advance(1000)
peds[victim].health,peds[victim].hit,peds[victim].shooter=750,21030,me
peds[me].shooting=false
advance(400)
check(peds[victim].health==1000 and cases[victim],"a non-shooting head impact is not a headshot")
peds[victim].health=900
peds[me].shooting=true
advance(8000)
check(peds[victim].dead and not exposed[victim] and not cases[victim],"firearm headshot during transformation stays down")
peds[me].shooting=false
emptyStreet()
local brain=corpse(4801,3,2)
peds[brain].headshot=true
local fresh=corpse(48,1,2)
advance(6700)
check(not cases[brain] and not exposed[brain] and permanent[brain] and not peds[brain].revivals,
    "fatal civilian headshot prevents the first reanimation")
check(cases[fresh] and cases[fresh].phase=="hunt","an unrelated civilian death still causes reanimation")
check(Nation.fatal==2,"a civilian death counts once even if the same person reanimates")
local hiddenAnimal=ped(49,1,2.6)
peds[hiddenAnimal].animal,peds[hiddenAnimal].wall=true,true
advance(2200)
check(not peds[hiddenAnimal].dead and not meals[fresh],"no animal attack through a wall")
peds[hiddenAnimal].wall,peds[hiddenAnimal].mission=false,true
advance(2200)
check(not peds[hiddenAnimal].dead and not meals[fresh],"protected animal cannot become prey")
emptyStreet()
C.cap=2
local bodies={corpse(50,0,2),corpse(51,0,4),corpse(52,0,6)}
advance(600)
check(exposedCount==2 and #bodies==3,"natural death reservations obey pack cap")
advance(7000)
check(pack==2 and exposedCount==0,"only reserved corpses are raised at the cap")
emptyStreet()
C.cap=14
C.riseDead=false
local still=corpse(53,2,1)
advance(7000)
check(not cases[still] and not exposed[still] and peds[still].dead,"turning off reanimation respects unrelated deaths")
C.riseDead=true
emptyStreet()
local trapped=ped(54,0,1)
step(50,"L")
peds[trapped].wall=true
advance(600)
check(not exposed[trapped] and not peds[trapped].mission,"failed scratch drops target ownership without infection")
emptyStreet()
local impatient=ped(55,0,1)
C.collapse=false -- isolate the optional standing rebite path
step(50,"B")
advance(1490)
step(50,"B")
advance(1050)
check(bites==2 and cases[impatient].biteCount==2,"an early bite tap near the end of recovery is buffered exactly once")
C.collapse=true
emptyStreet()
local function car(n,x,y)
    local h=handle(n)
    peds[h]={x=x,y=y,z=0,model="test-car",car=true}
    vehicles={h}
    return h
end
local parked=car(56,0,2.45)
trigger,rbHeld=true,true
step(50)
check(usingPad and rams[me] and not attacks[me] and not peds[parked].bodyHealth,"Xbox RB+RS starts windup without a bite")
advance(490)
check(math.abs(peds[parked].bodyHealth-0.81)<1e-9 and math.abs(peds[parked].petrolHealth-0.88)<1e-9 and peds[parked].marks==1,"single impact damages the trunk and leaves an attached mark")
step(50,"H")
advance(700)
check(math.abs(peds[parked].bodyHealth-0.81)<1e-9 and not rams[me],"impact recovery blocks duplicate hits")
step(50,"H")
advance(600)
check(math.abs(peds[parked].bodyHealth-0.62)<1e-9,"keyboard headbutt adds damage")
advance(800)
step(50,"H")
peds[parked].y=6
advance(600)
check(math.abs(peds[parked].bodyHealth-0.62)<1e-9 and not rams[me],"car escaping during windup takes no hit")
emptyStreet()
local side=car(57,0,1.42)
peds[side].side=true
step(50,"H")
advance(600)
check(math.abs(peds[side].bodyHealth-0.85)<1e-9,"rotated car takes a side hit")
emptyStreet()
local blocked=car(58,0,2.40)
peds[blocked].wall=true
step(50,"H")
check(not rams[me],"no headbutt through a wall")
peds[blocked].wall,peds[blocked].mission=false,true
step(50,"H")
check(not rams[me],"mission vehicles excluded")
peds[blocked].mission,peds[blocked].speed=false,15
step(50,"H")
check(not rams[me],"fast traffic ignored")
peds[blocked].speed,peds[blocked].y=0,-2.4
step(50,"H")
check(not rams[me],"cannot attack behind the player")
emptyStreet()
local padVictim=ped(59,0,1.10)
trigger,lbHeld=true,true
step(50)
advance(610)
check(exposed[padVictim] and bites==0,"Xbox LB+RS scratches without biting")
trigger,lbHeld,rbHeld=true,true,true
step(50)
check(exposed[padVictim] and not rams[me] and player==me,"Xbox LB+RB+RS no longer clears the pack")
emptyStreet()
local wanderer=corpse(60,0,1)
advance(7600)
check(peds[wanderer].roams and peds[wanderer].roams>=1,"idle infected roam without following player")
local firstWalk=peds[wanderer].roams
advance(4100)
check(peds[wanderer].roams>firstWalk,"stationary walker gets a new path")
local sedan=car(61,0,8)
advance(1800)
check(cases[wanderer].vehicle==sedan and validation.chase[2]==sedan,"roaming hunter walks up to nearby car")
peds[sedan].y=3.5
advance(1750)
check(peds[sedan].bodyHealth and peds[sedan].bodyHealth<1000,"AI rams the car without entering")
local newPrey=ped(62,0,8)
advance(1600)
check(cases[wanderer].target==newPrey and not cases[wanderer].vehicle,"visible person overrides car attack")
peds[newPrey].wall=true
advance(2550)
check(not cases[wanderer].target,"losing sight of prey releases the chase")
emptyStreet()
local otherCar=car(63,0,2.4)
step(50,"H")
step(50,"0")
advance(600)
check(not player and not next(rams) and not peds[otherCar].bodyHealth,"human toggle cancels windup without late damage")
emptyStreet()
local freshPed=ped(64,0,1.12)
C.blood=false
step(50,"B")
advance(840)
check(cases[freshPed] and not peds[freshPed].wound and not peds[freshPed].marks,"blood toggle leaves infection active")
C.blood=true
emptyStreet()
local alpha,beta=corpse(101,0,3),corpse(102,1,5)
peds[alpha].maxhp=170
advance(6800)
check(pack==2 and peds[alpha].health==1700 and peds[beta].health==1000,"10x each zombie's individual max, no artificial minimum")
check(peds[me].rate==1.45 and peds[beta].rate>0 and peds[alpha].flags[540],"faster player and roaming zombies with tireless pursuit")
check(not peds[alpha].flags[209] and not peds[alpha].flags[211] and not peds[me].flags[211],"critical hits enabled and drowning disabled for both")
peds[alpha].swimming,peds[me].swimming=true,true
peds[alpha].flags[211],peds[me].flags[211]=true,true
advance(3100)
check(cases[alpha].swimming and peds[alpha].swims and not peds[alpha].rate and not peds[alpha].flags[211]
    and not peds[me].flags[211] and pack==2,"water protection and swim wander replace the land pose")
local food=ped(221,0,19)
peds[food].swimming=true
peds[alpha].diving,peds[alpha].swimming=true,false
advance(1200)
check(cases[alpha].swimming and cases[alpha].target==food and not peds[alpha].warps and not rams[alpha],
    "submerged infected pursue visible swimmers with no warp or land attack")
peds[food]=nil
peds[alpha].diving,peds[me].swimming=false,false
advance(700)
check(not cases[alpha].swimming and peds[alpha].rate and peds[alpha].roams,"leaving the water restores roaming")
available=false
advance(450)
available=true
local hero=peds[me]
peds[me]=nil
advance(350)
peds[me]=hero
check(player==me and pack==2,"temporary streaming gap keeps pack")
C.spread=false -- isolate preservation without adding new members
validation.oldX={peds[alpha].x,peds[beta].x}
hero.x=901
advance(4500)
check(pack==2 and peds[alpha].x==validation.oldX[1] and peds[beta].x==validation.oldX[2] and not peds[alpha].warps and not peds[beta].warps
    and not validation.respawns,"teleport never relocates or clones either living zombie")
check(peds[alpha].health==1700 and peds[alpha].maxhp==1700 and cases[alpha].phase=="hunt" and cases[alpha].away,
    "distant original is retained in its home area without compounding health")
local retained=peds[beta]
peds[beta]=nil
hero.x=-733
advance(6000)
check(pack==2 and not validation.respawns and cases[beta].missing,"unloaded zombie kept without spawning at the player")
peds[beta]=retained
advance(1200)
check(not validation.respawns and not cases[beta].missing and dist2(peds[beta],hero)>700^2,"original returns in its own area")
local before=cases[beta]
before.biteCount=4
peds[beta]=nil
hero.x=1300
advance(5000)
hero.x=28
validation.noGround=true
advance(1800)
check(pack==2 and not validation.respawns,"returning to unloaded ground never triggers a random placement")
validation.noGround=false
validation.failLoad=true
advance(1850)
check(pack==2 and cases[beta]==before and cases[beta].missing,"failed model request retains slot")
validation.failLoad=false
advance(4600)
local returned=handle(3002)
check(pack==2 and not cases[beta] and not pinned[beta] and cases[returned]==before and before.biteCount==4
    and peds[returned].model==retained.model and dist2(peds[returned],retained)<0.01 and dist2(peds[returned],hero)>24^2,
    "on return, recover the missing zombie at its saved coordinates with bite history")
check(peds[returned].blocked and peds[returned].maxhp==1000 and not peds[returned].flags[211]
    and not cases[returned].paused and not Pack.job,"restored zombie resumes protected hunt")
hero.x=340
step(50)
peds[alpha].health,peds[alpha].hit,peds[alpha].shooter,hero.shooting=1600,21030,me,true
step(16)
check(not cases[alpha] and peds[alpha].dead and pack==1,"one frame firearm headshot ends the distant original")
hero.shooting=false
hero.x=0
advance(6800)
check(pack==1 and validation.respawns==2 and not exposed[alpha],"headshot victim never returns")
step(50,"Z")
check(player==me and pack==1,"pressing Z again does not clear a live pack")
step(50,"0")
check(not player and hero.flags[211] and peds[returned].flags[211] and peds[returned].flags[209]
    and not peds[returned].flags[540] and peds[returned].maxhp==100 and not peds[returned].mission,
    "0 restores human form, original flags, health and ownership")
step(50,"0")
check(not player,"0 never starts an outbreak")
step(50,"Z")
step(50,"NUMPAD0")
check(not player,"numpad zero returns to human too")
emptyStreet()
local late=corpse(103,1,3)
advance(6900)
local oldPed=peds[late]
peds[late]=nil
hero.x=450
advance(4000)
hero.x=15
for _=1,80 do
    step(50)
    if Pack.job then break end
end
check(Pack.job and Pack.job.old==late,"single in-flight request when re-entering the area")
peds[late]=oldPed
advance(1100)
check(not Pack.job and pack==1 and cases[late] and not cases[handle(3003)] and not peds[handle(3003)].mission,
    "late creation result never duplicates a returned original in the pack")
hero.x=950
peds[late]=nil
advance(4500)
hero.x=15
for _=1,120 do
    step(50)
    if Pack.job then break end
end
check(Pack.job and Pack.job.old==late,"return to last location retries recovery")
step(50,"0")
check(not Pack.job and not validation.spawn and pack==0,"returning to human during recovery releases pending creation")
hero.x=0
emptyStreet()

local function vehicleTests()
    C.spread=true
    local function rider(v,n,seat,x,y)
        local auto=peds[v]
        local h=ped(n,auto.x,auto.y)
        local t=peds[h]
        t.riding,t.carId,t.seat,t.exitX,t.exitY=true,v,seat,x,y
        auto.seats=auto.seats or {}
        auto.seats[seat]=h
        return h
    end
    local function setup(n)
        emptyStreet()
        local v=car(n,0,1.5)
        peds[v].side=true
        return peds[v],peds[rider(v,n+1,-1,0,0.5)],v,handle(n+1)
    end
    local auto,person,v,driver=setup(230)
    local passenger=rider(v,232,0,0,2.65)
    trigger,rbHeld=true,true
    step(50)
    advance(520)
    check(auto.broken[0] and not auto.broken[1] and Doors.claims[driver] and not cases[driver]
        and person.riding and not auto.open,"Xbox side impact shatters driver glass without a bite inside")
    advance(630)
    check(auto.open==0 and person.exited and person.fell and person.tug and meals[me] and bites==0
        and not person.warps and peds[passenger].riding,"driver pulled outside and down without teleporting")
    advance(1500)
    check(bites==1 and cases[driver].phase=="turn" and meals[me].chews>=2 and hero.crouch and not cases[passenger],
        "player crouches and eats after verified contact, other passenger stays in car")
    advance(2900)
    check(not meals[me] and not hero.crouch and not next(Doors.claims) and bites==1,"player released after feeding")
    emptyStreet()
    local a,b=corpse(233,0,2),corpse(234,0.12,2)
    advance(6500)
    v=car(235,1.52,1.95)
    driver=rider(v,236,-1,0.53,2)
    advance(2950)
    check(peds[v].broken and peds[v].broken[0] and peds[driver].pullAttempts==1 and cases[driver]
        and (meals[a] or meals[b]) and spread==1 and peds[driver].tug,"competing zombies pull one driver and start exactly one infection")
    check(not peds[a].riding and not peds[b].riding and not peds[a].warps and not peds[b].warps,
        "infected never enter the vehicle or warp to a seat")
    emptyStreet()
    local hunter2=corpse(237,0,2)
    advance(6800)
    v=car(238,3.6,2.75)
    passenger=rider(v,239,1,2.6,2)
    -- Idle vehicle searches take 0.85-1.15 s plus one scan interval.
    advance(1500)
    check(peds[hunter2].doorPath and peds[hunter2].doorPath.x<0 and peds[hunter2].doorPath.y<0
        and not peds[v].broken,"hunter approaches occupied rear left door before striking")
    peds[hunter2].x=2.11
    advance(3000)
    check(peds[v].open==2 and peds[v].broken[2] and peds[passenger].tug and cases[passenger] and spread==1,
        "rear passenger exits through matching rear door and is fed on")
    for i,reason in ipairs({"jam","armoured","mission","player","animal","speed","swap","human"}) do
        auto,person,v,driver=setup(260+i*4)
        if reason=="jam" or reason=="armoured" then auto[reason]=true end
        if reason=="mission" or reason=="player" or reason=="animal" then person[reason]=true end
        step(50,"H")
        advance(520)
        if reason=="speed" then auto.speed=6 end
        if reason=="swap" then rider(v,262+i*4,-1,0,0.55) end
        if reason=="human" then step(50,"0") end
        advance(5100)
        check(person.riding and not person.tug and not cases[driver] and not next(Doors.claims)
            and not next(meals) and not rams[me] and bites==0 and (reason=="jam" or not auto.open),
            "safe pull cancellation for "..reason)
    end
    emptyStreet()
    v=car(251,0,2.45)
    driver=rider(v,252,-1,0,0.6)
    step(50,"H")
    advance(1300)
    check(peds[v].broken[7] and not peds[v].open and peds[driver].riding,"back glass breaks without pulling through the trunk")
end
vehicleTests()
emptyStreet()
local unloading=ped(328,0,1.1)
local probes=validation.rays
peds[unloading].noPhysics=true
step(50,"B")
check(validation.rays==probes and not cases[unloading],"no visibility calls against actors without physics")
peds[unloading].noPhysics,peds[unloading].noDrawable=false,true
step(50,"B")
check(validation.rays==probes and not cases[unloading],"no visibility calls against unstreamed models")
peds[unloading].noDrawable=false
step(50,"B")
advance(750)
check(bites==1 and cases[unloading] and validation.rays>probes,"bite resumes with a loaded target using coordinates")
emptyStreet()
local function districtsAndPolice()
    emptyStreet()
    validation.suspect,validation.calls=nil,0
    C.spread=false
    C.cap=1000
    local source=corpse(400,0,7)
    local cop=ped(401,0,15)
    peds[cop].cop=true
    local witness=ped(402,4,8)
    advance(6900)
    local prey=ped(403,0,7.71)
    C.spread=true
    advance(1250)
    check(cases[prey] and cases[prey].phase=="turn" and peds[cop].threat==source
        and not peds[cop].flee and not peds[cop].plead,"nearby officer targets the attacking zombie instead of fleeing")
    check(validation.suspect==source and validation.calls==1 and not peds[witness].threat,
        "civilian witness dispatch targets the NPC attacker")
    Pack.reportAttack(me,witness,peds[witness])
    Pack.reportAttack(source,prey,peds[prey])
    advance(1300)
    check(validation.calls==1 and validation.suspect~=me,"witness calls are rate limited and never frame the player")
    advance(1600)
    check(not attacks[source] and (cases[source].target or cases[source].roam or meals[source] or peds[source].roams),
        "finished attacker resumes pursuit or wandering")
    emptyStreet()
    C.spread=false
    local h=corpse(404,0,9)
    local sampled=ped(405,15,7)
    local other=ped(406,-14,9)
    advance(6900)
    check(cases[h].phase=="hunt" and Pack.history[sampled] and Pack.history[other],"records the local civilian population")
    local old=cases[h]
    peds[h],peds[other]=nil,nil
    C.spread=true
    hero.x=2700
    local created=validation.respawns
    advance(18900)
    local total=pack
    check(total>=5 and spread==total-1 and Pack.pending==spread and cases[h]==old,"off-screen outbreak grows and keeps its first infected")
    check(validation.respawns==created and not cases[sampled] and not peds[sampled].warps,"distant simulation leaves actual peds and player location alone")
    hero.x=16
    advance(8500)
    check(Pack.pending==0 and cases[sampled] and pack==total and spread==total-1,"restored offscreen victims counted once on return")
    local active,original=0,false
    for id,z in pairs(cases) do
        if z==old then original=true end
        if peds[id] and dist2(peds[id],hero)<60^2 and z.phase=="hunt" and not z.missing then active+=1 end
    end
    check(active==total and original,"every returned case is active in the original neighborhood")
    hero.x=2300
    advance(54000)
    check(pack==1+C.remoteGrowth and #Pack.regions==1,"repeat trips grow the same area without unbounded spawns")
    step(50,"0")
    check(not Pack.job and not next(Pack.regions) and Pack.pending==0 and not next(Pack.alerts),"0 ends remote outbreaks, pending jobs and alerts")
    hero.x=0
    emptyStreet()
    C.spread=false
    local stuckHunter=corpse(407,0,4)
    advance(7200)
    local target=ped(408,0,15)
    C.spread=true
    advance(4100)
    check(peds[stuckHunter].roams and cases[stuckHunter].skip==target,"stalled pursuit releases the blocked target to start a fresh route")
    emptyStreet()
    C.spread=false
    for i=1,60 do
        local who=ped(500+i,(i%10)*2.1,3+math.floor(i/10)*2.0)
        cases[who]={id=peds[who].model,pos=pos(who),phase="hunt",hit=now-5,phaseOffset=i*1.17,
            nextTask=0,nextBite=0,released=true,severed={},biteCount=1}
        pin(who,peds[who].model)
    end
    for i=1,100 do ped(700+i,i%30,33+math.floor(i/10)) end
    validation.peak=0
    advance(5400)
    local roamed=0
    for who in pairs(cases) do if peds[who].roams then roamed+=1 end end
    check(roamed==60 and pack==60,"all 60 simulated zombies receive AI work in a crowd of 160")
    local stepped=0
    for who,z in pairs(cases) do
        if z.stalls and z.stalls>=2 and z.strideUntil and not peds[who].warps then stepped+=1 end
    end
    check(stepped==60,"every hung path in a sixty-hunter crowd receives recovery steps without warps")
    local v=car(899,3,8)
    advance(6500)
    check(peds[v].bodyHealth and not next(failed),"large pack keeps attacking cars without stopping the script")
    print("Stress test peak native calls per tick",validation.peak)
    check(validation.peak<1200,"native work stays bounded in the crowded car test")
    C.spread=true
    emptyStreet()
end
districtsAndPolice()
local function biteReliability()
    local function fresh()
        hero.x,hero.y,hero.z,hero.stuck=0,0,0,false
        emptyStreet()
    end
    local function hunter()
        local who=ped(904,0,4)
        peds[who].simulateChase=true
        cases[who]={id=peds[who].model,pos=pos(who),phase="hunt",hit=now-5,phaseOffset=1.17,
            nextTask=0,nextBite=0,released=true,severed={},biteCount=1}
        pin(who,peds[who].model)
        return who
    end
    local function reachPrey(src,ms)
        if src~=me then
            for _=1,math.ceil(800/ms) do
                if attacks[src] then break end
                step(ms)
            end
        end
        return attacks[src]
    end
    for _,actor in ipairs({"player","NPC"}) do
        for _,ms in ipairs({16,33,50,83}) do
            for i,mode in ipairs({"moving","resists pull","no joints","uneven ground","briefly unstreamed","attacker stationary"}) do
                fresh()
                validation.frameTime=ms/1000
                local mine=actor=="player"
                local src=if mine then me else hunter()
                local h=ped(905,0.14,peds[src].y+1.90)
                local v=peds[h]
                if i==2 then v.stuck=true
                elseif i==3 then v.noJoints=true
                elseif i==4 then v.z=0.37
                elseif i==6 then peds[src].stuck=true end
                if mine and i%2==0 then trigger=true end
                nextScan=0
                step(ms,if mine and i%2==1 then "B" else nil)
                local grab=reachPrey(src,ms)
                local label=actor.." one attempt / "..ms.." ms / "..mode
                assert(grab and grab.target==h,label.." acquisition")
                if i==1 then
                    v.x+=0.24
                    v.y+=0.18
                end
                for frame=1,math.ceil(1900/ms) do
                    v.noDrawable=i==5 and frame*ms>=410 and frame*ms<620
                    step(ms)
                end
                validation.frameTime=nil
                local outcome=Bite.stats[actor]
                check(outcome and outcome.attempts==1 and outcome.hits==1 and grab.landed
                    and cases[h] and cases[h].phase=="turn" and cases[h].biteCount==1
                    and bites+spread==1 and v.fell and not v.warps and not peds[src].warps,label)
            end
        end
    end
    for _,mine in ipairs({true,false}) do
        for _,kind in ipairs({"crossing","stance","shoulder"}) do
            fresh()
            local src=if mine then me else hunter()
            local target=ped(914,0,peds[src].y+(if kind=="shoulder" then 0.93 else 1.54))
            local victim=peds[target]
            victim.stuck,peds[src].stuck=true,true
            if kind=="stance" then victim.standResists=true end
            nextScan=0
            step(50,if mine then "B" else nil)
            local hold=reachPrey(src,50)
            assert(hold,"grab must begin")
            if kind=="crossing" then
                advance(200)
                victim.x,victim.y=0.39,peds[src].y+0.03
                step(50)
                victim.y=peds[src].y-1.17
            end
            advance(1450)
            check(hold.landed and cases[target] and bites+spread==1 and (kind~="stance" or victim.steppedIn or peds[src].ran)
                and not victim.warps and not peds[src].warps,(if mine then "player" else "NPC").." one grab / "..kind)
        end
    end
    for _,mine in ipairs({true,false}) do
        local actor=if mine then "player" else "NPC"
        for _,move in ipairs({"runner","fall","recoil","shoulder after contact"}) do
            fresh()
            local source=if mine then me else hunter()
            local h=ped(915,0,peds[source].y+1.02)
            nextScan=0
            step(50,if mine then "B" else nil)
            local event=attacks[source]
            assert(event and event.target==h)
            if move~="runner" then
                step(50)
                assert(event.secured and not event.landed)
            end
            if move=="fall" then
                peds[h].downUntil=timer+450
            elseif move=="shoulder after contact" then
                peds[h].x,peds[h].hideDuringHold=0.72,true
            else
                peds[h].y=peds[source].y+1.29
            end
            step(50)
            assert(event.landed and bites+spread==1,actor.." must resolve contact before separation")
            advance(1700)
            check(bites+spread==1 and cases[h] and cases[h].biteCount==1 and not peds[h].warps,
                actor.." counts a confirmed bite exactly once / "..move)
        end
        for _,distance in ipairs({0.42,0.84}) do
            fresh()
            local src=if mine then me else hunter()
            local target=ped(916,0,peds[src].y+distance)
            nextScan=0
            step(50,if mine then "B" else nil)
            peds[target].hideDuringHold=true
            advance(1350)
            check(cases[target] and bites+spread==1 and cases[target].phase=="turn",
                actor.." preserves a clear hold at "..distance.." m when the close ray self-occludes")
        end
        fresh()
        local src=if mine then me else hunter()
        local target=ped(917,0,peds[src].y+1.68)
        nextScan=0
        step(50,if mine then "B" else nil)
        if not mine then
            check(not attacks[src] and not cases[target] and Bite.following[src] and validation.chase[1]==src and validation.chase[2]==target,
                "NPC keeps moving at 1.68 m before starting its jaw animation")
            assert(reachPrey(src,50) and peds[src].ran and dist2(peds[src],peds[target])<=Bite.arm^2,
                "hunter covers the gap before grabbing")
        end
        peds[target].shoulderInRay=true
        advance(1350)
        check(cases[target] and bites+spread==1,actor.." checks the clear gap when a shoulder clips the usual ray")
        fresh()
        src=if mine then me else hunter()
        target=ped(918,0,peds[src].y+0.7)
        nextScan=0
        step(50,if mine then "B" else nil)
        peds[target].x,peds[target].wall=1.12,true
        advance(1200)
        check(not cases[target] and bites+spread==0,actor.." loses the lock if the victim moves behind cover")
    end
    for _,distance in ipairs({1.10,1.56,1.97}) do
        fresh()
        local runner=ped(921,0,distance)
        step(50,"B")
        peds[runner].hideDuringHold=true
        advance(1500)
        check(bites==1 and cases[runner] and cases[runner].biteCount==1 and not peds[runner].warps,
            "preserve the original clear approach at "..distance.." m when the victim blocks later rays")
    end
    fresh()
    local h=ped(906,0,2.31)
    step(50,"B")
    advance(200)
    peds[h].y=1.85
    advance(1800)
    check(bites==1 and cases[h] and not Bite.tap,"one early tap connects as a pedestrian enters reach")
    fresh()
    h=ped(907,0,2.31)
    step(50,"B")
    advance(550)
    peds[h].y=0.8
    advance(850)
    check(bites==0 and not cases[h] and not Bite.tap,"expired tap cannot bite a later passerby")
    fresh()
    local ally=hunter()
    peds[ally].y,cases[ally].pos.y=0.6,0.6
    h=ped(908,0,1.3)
    step(50,"B")
    advance(900)
    check(cases[h] and bites==1 and cases[ally].biteCount==1,"prioritize a civilian over a closer pack member")
    fresh()
    local a=ped(909,0,1.65)
    step(50,"B")
    advance(1210)
    local b=ped(910,hero.x,hero.y+1.7)
    trigger=true
    step(50)
    advance(1500)
    check(bites==2 and cases[a] and cases[b] and not pendingKey,"one RS tap in late recovery bites the next civilian")
    fresh()
    local src=hunter()
    h=ped(911,0,4.9)
    crowd[h]={id=model(h),pos=pos(h),seen=now}
    peds[h].y=8
    hunt(true)
    check(not attacks[src] and not cases[h] and cases[src].target==h,"chase a moving civilian instead of biting stale coordinates")
    peds[h].y=5.2
    hunt(true)
    assert(not attacks[src] and Bite.following[src])
    step(50)
    assert(attacks[src] and attacks[src].target==h,"intercept between scans")
    advance(1350)
    check(spread==1 and cases[h] and cases[h].phase=="turn","NPC closes a gap before the next crowd scan")
    fresh()
    src=hunter()
    h=ped(912,0,5)
    nextScan=0
    step(50)
    -- Moving behind cover leaves the original clear grab segment.
    peds[h].wall,peds[h].x=true,1.2
    advance(1400)
    check(not cases[h] and not attacks[src] and spread==0,"wall interrupts a locked NPC bite")
    fresh()
    src=hunter()
    h=ped(919,0,5)
    peds[h].wall=true
    nextScan=0
    advance(800)
    check(not cases[h] and not attacks[src] and spread==0,"NPC never starts a grab through a wall at arm's length")
    fresh()
    hero.simulateChase,hero.stuck,hero.walkAssist=true,true,nil
    h=ped(920,0,1.56)
    peds[h].stuck=true
    step(50,"B")
    advance(1700)
    check(cases[h] and bites==1 and hero.walkAssist==h and hero.ran and not hero.warps
        and not peds[h].warps,"one tap at 1.56 m closes a resisted pull using a short step")
    hero.simulateChase,hero.stuck,hero.runTo=nil,false,nil
    fresh()
end
biteReliability()
local function roamAndRise()
    C.cap=1000
    local function street()
        emptyStreet()
        C.spread=false
        C.cars=false
    end
    local function seed(i,x,y)
        local h=ped(i,x,y)
        cases[h]={id=model(h),phase="hunt",pos=pos(h),hit=now-9,phaseOffset=i*1.17,
            nextTask=0,nextBite=0,released=true,severed={},biteCount=1}
        pin(h,model(h))
        return h
    end
    street()
    local late
    for i=1,332 do ped(1100+i,0,250) end
    late=corpse(1500,0,86)
    peds[late].rejectRise=2
    local dying=corpse(1501,1,67)
    peds[dying].delayedDeath=true
    local faint=ped(1502,3,72)
    peds[faint].dead,peds[faint].health=true,23
    advance(2450)
    check(exposed[late] and exposed[dying] and not exposed[faint] and not cases[faint],
        "scan beyond 256 pedestrians and 45 m, wait for death rather than reviving an injured person")
    advance(9200)
    check(peds[late].revivals==3 and cases[late] and cases[late].phase=="hunt" and peds[late].roams,
        "two resisted revivals retry on the original person and start roaming")
    check(cases[dying] and peds[dying].roams and pack==2,"fatal health still counts when the entity death flag lags")
    street()
    local missing=corpse(1503,4,8)
    advance(800)
    local original=peds[missing]
    peds[missing]=nil
    advance(8800)
    local replaced=0
    for id,z in pairs(cases) do
        if z.id==original.model and peds[id] and dist2(peds[id],original)<0.2 then replaced+=1 end
    end
    check(replaced==1 and pack==1 and exposedCount==0,"one confirmed unloaded death returns once at the death site")
    street()
    local function occupant(v,idx,seat,hidden)
        local vehicle=peds[v]
        local h=corpse(idx,vehicle.x,vehicle.y)
        if hidden then table.remove(pool) end
        local t=peds[h]
        vehicle.seats=vehicle.seats or {}
        vehicle.seats[seat]=h
        t.riding,t.carId,t.seat,t.exitX,t.exitY=true,v,seat,vehicle.x+2,vehicle.y+seat
        return h
    end
    local carId=car(1510,7,6)
    local driver=occupant(carId,1511,-1,false)
    local back=occupant(carId,1512,2,true)
    local front=occupant(carId,1513,0,false)
    peds[front].dead,peds[front].health=false,100
    peds[back].slumped=true
    advance(1800)
    check(exposed[driver] and exposed[back] and exposedCount==2 and not peds[carId].open,
        "seat scan finds a slumped passenger absent from the pedestrian list and does not open doors on corpses")
    advance(6000)
    check(pack==2 and cases[driver] and cases[back] and peds[driver].exited and peds[back].exited
        and peds[carId].openedDoors[0] and peds[carId].openedDoors[3] and not peds[carId].broken,
        "revived driver and rear passenger use the matching doors of the same intact car")
    check(peds[driver].roams and peds[back].roams and not peds[driver].warps and not peds[back].warps
        and peds[front].riding and not cases[front],"both occupants walk away without a warp and leave the living passenger alone")
    C.spread=true
    local nearby=ped(1514,peds[driver].x,peds[driver].y+0.58)
    advance(1350)
    check(cases[nearby] and spread==1,"a revived occupant hunts and bites a nearby civilian after exiting")
    street()
    carId=car(1520,6,7)
    local blocked=occupant(carId,1521,1,false)
    peds[carId].jam=true
    advance(10700)
    check(cases[blocked] and cases[blocked].exitReset,"a blocked passenger clears the old seated task after two failed exits")
    check(cases[blocked] and peds[blocked].riding and peds[blocked].pullAttempts>=2 and not peds[blocked].roams,
        "a jammed door gets retries while the revived passenger stays seated")
    peds[carId].jam=false
    advance(5100)
    check(peds[blocked].roams and not peds[blocked].riding and peds[blocked].revivals==1 and not peds[blocked].warps,
        "unjammed passenger walks away without a second resurrection")
    street()
    carId=car(1530,8,3)
    local protectedRider=occupant(carId,1531,0,true)
    peds[protectedRider].mission=true
    local animal=occupant(carId,1532,1,true)
    peds[animal].animal=true
    advance(6100)
    check(pack==0 and exposedCount==0 and not peds[carId].open,"seat checks exclude protected humans and animals")
    street()
    local idle=seed(1540,0,8)
    local tracker=seed(1541,0,15)
    local quarry=ped(1542,3,18)
    C.spread=true
    crowd[quarry]={id=model(quarry),pos=pos(quarry),seen=now}
    cases[idle].target,cases[idle].nextTask=handle(1543),now+15
    for i=1,4 do attacks[handle(1550+i)]={target=quarry} end
    Pack.batch.hunt=nil
    hunt(true)
    check(cases[tracker].target==quarry and validation.chase[2]==quarry,
        "four simultaneous attacks still allow pursuit of a civilian")
    crowd={}
    Pack.batch.hunt=nil
    hunt(true)
    check(peds[idle].roams and peds[tracker].roams,"no prey and four occupied attacks still produce movement")
    attacks={}
    street()
    local group={}
    for i=1,180 do group[i]=seed(1600+i,(i%18)*1.7-13,3+math.floor(i/18)*1.7) end
    for i=1,120 do ped(2000+i,5,155) end
    validation.peak=0
    advance(7600)
    local walkers,redirected=0,0
    for _,h in ipairs(group) do
        local t=peds[h]
        if t.roams then walkers+=1 end
        if t.path and t.roams>1 and not t.warps then redirected+=1 end
    end
    check(pack==180 and walkers==180,"all 180 hunters receive movement in a 300-person population")
    check(redirected==180,"all 180 stalled hunters get fresh reachable destinations without teleportation")
    print("Large outbreak peak native calls per tick",validation.peak)
    check(validation.peak<1200,"bounded native calls with 180 nearby infected and full pool scans")
    C.spread,C.cars=true,true
    emptyStreet()
end
roamAndRise()
local function waveTests()
    local function start()
        C.hourly,C.dblHours,C.mapBlips,C.outbreak=defaultHourly,defaultDouble,true,false
        C.cap,C.spread,C.cars=1000000000,true,false
        hero.x,hero.y,hero.z=200,200,0
        emptyStreet()
    end
    local function skip(minutes)
        worldClock+=minutes
        advance(650)
    end
    local function sum()
        local total=0
        for i=1,400 do total+=Wave.available(i) end
        return total
    end
    start()
    check(C.hourly==2000 and C.dblHours==3,"hourly +2,000 and three-hour doubling both enabled")
    skip(59)
    check(pack==0 and Wave.reserve==0,"no early wave at 59 elapsed game minutes")
    skip(1)
    check(gameMinute==60 and pack==2000 and sum()==2000 and Wave.reserve==2000 and spread==0,
        "first hourly wave at midnight works before the first manual bite")
    local full=true
    for i=1,400 do if Wave.available(i)~=5 then full=false end end
    check(full and Wave.tile({x=-5500,y=-3700})~=Wave.tile({x=5000,y=5900}),
        "all 400 map cells get five members in the first wave")
    advance(1000)
    check(pack==2000 and not next(cases) and not Pack.job,"clock paused without a model keeps the whole wave in reserve")
    skip(60)
    check(pack==4000 and sum()==4000,"second hour adds exactly 2,000")
    skip(60)
    check(pack==12000 and sum()==12000 and Wave.nextDouble==360 and Wave.nextHour==240,
        "third hour adds 2,000 then doubles 6,000 to 12,000")
    skip(180)
    check(pack==36000 and sum()==36000 and not next(cases),"skip across hours four to six preserves all waves and doubling")
    skip(60*24)
    check(pack==12276000 and sum()==pack and #Wave.known==0 and #Pack.regions==0,
        "30 game hours fit in constant population storage and preserve chronological growth")
    skip(60*50)
    advance(900)
    check(pack==C.cap and Wave.reserve==C.cap and sum()==C.cap,"long catch-up respects the existing pack limit")
    step(50,"0")
    check(Wave.reserve==0 and Wave.issued==0 and pack==0 and not next(Wave.cells) and not Pack.ob,
        "human mode clears population, timers, and outbreak state")
    start()
    C.cap=2251
    skip(120)
    check(pack==2251 and sum()==2251,"partial wave distributes even the last member at a custom pack limit")
    start()
    C.spread=false
    validation.noGround=true
    corpse(7780,202,204)
    advance(6200)
    skip(180)
    check(pack==12002 and sum()==12001,"a pre-existing zombie doubles with all three waves")
    validation.noGround=false
    start()
    C.spread=false
    ped(7781,202,204)
    advance(800)
    skip(360)
    advance(26000)
    check(Wave.live==24 and Wave.reserve==35976 and pack==36000,"a 36,000 pack respects the local wave limit")
    start()
    local h=ped(7700,198,204)
    advance(900)
    local key=Wave.tile(hero)
    check(Wave.cells[key] and Wave.cells[key].model==model(h),"learn a civilian model without infecting the source")
    validation.noGround=true
    skip(60)
    advance(1400)
    check(Wave.reserve==2000 and not Pack.job and not cases[h] and validation.blips,
        "no safe ground means no actor, no lost count, and one district marker")
    validation.noGround=false
    validation.failLoad=true
    advance(1400)
    check(Wave.reserve==2000 and Wave.born==0 and pack==2000,"failed creation retains the slot for a retry")
    validation.failLoad=false
    for _=1,45 do
        step(50)
        if Wave.born>0 then break end
    end
    local zombie,z=next(cases)
    check(zombie and z.wave and z.phase=="hunt" and Wave.born==1 and Wave.reserve==1999 and pack==2000
        and Wave.available(key)==4 and sum()==1999,"one live hunter replaces exactly one virtual member in the correct district")
    local fresh=ped(7701,peds[zombie].x,peds[zombie].y+0.7)
    advance(1250)
    check(cases[fresh] and spread==1 and pack==2001,"wave member hunts an ordinary civilian and spreads the infection")
    advance(6300)
    check(Wave.available(key)==0 and Wave.born==5 and Wave.reserve==1995,"one cell cannot consume the rest of the map")
    hero.x,hero.y=2950,1750
    local secondKey=Wave.tile(hero)
    advance(2800)
    check(Wave.born>5 and Wave.available(secondKey)<5 and dist2(peds[zombie],hero)>2000^2,
        "teleport to a different part of the map activates its own hunters")
    check(sum()==Wave.reserve,"active and offscreen members never count twice")
    step(50,"0")
    check(not next(Radar.pins) and validation.removedBlips==validation.blips,"wave map markers removed on reset")
    start()
    h=ped(7720,202,204)
    advance(800)
    hero.x=-2600
    validation.noGround=true
    skip(60)
    advance(4600)
    check(Wave.recruits>0 and spread==Wave.recruits and pack==2000+spread and sum()==pack,
        "unloaded populated districts spread infection while the player is across the map")
    validation.noGround=false
    start()
    C.outbreak,validation.stageSmoke=true,true
    skip(60)
    advance(1250)
    check(Pack.obStage==2 and validation.stageRequests and pack==2000,"existing escalation reacts to the first wave even if scenery assets fail")
    skip(120)
    advance(1250)
    check(Pack.obStage==4 and pack==12000,"third-hour wave and doubling feed the existing outbreak stages")
    for _=1,7 do skip(180) end
    advance(1500)
    check(Pack.obStage==8 and pack==3060000,"high population triggers the existing million-strong outbreak stage")
    skip(180)
    advance(1500)
    check(Pack.obStage==9 and pack==6132000,"late doubling reaches the highest existing outbreak stage")
    C.outbreak,validation.stageSmoke=false,false
    step(50,"0")
end
waveTests()
local function mapTests()
    -- First run used the fallback style. Exercise the full 1.2.2 map bridge as well.
    Radar.unload()
    local acquired,retired,labels,freed=0,0,0,0
    local function register(_name,opts)
        if opts.rgba then assert(#opts.rgba==24*24*4) end
        acquired+=1
        return 500+acquired
    end
    local function free() retired+=1 end
    vise.gameui={map={row_add=register,style_add=register,sprite_add=register,
        row_remove=free,style_remove=free,sprite_remove=free},
        text_key=function(_word) labels+=1 return 700+labels end,
        text_key_release=function(_key) freed+=1 end}
    local function sync()
        Pack.nextBlips=0
        for _=1,50 do
            Pack.blips()
            if not Radar.queue then return end
        end
        error("map update never completed")
    end
    local function totals()
        local n,r,count=0,0,0
        for _,pin in pairs(Radar.pins) do
            if pin.kind=="reserve" then r+=pin.n else n+=pin.n end
            count+=1
        end
        return n,r,count
    end
    C.mapBlips,C.mapSites,C.mapReserve=true,true,true
    hero.x,hero.y=140,305
    emptyStreet()
    local h=ped(7911,140,306)
    step(50,"B")
    advance(1100)
    sync()
    local z=cases[h]
    local key="z"..z.mapId
    local first=Radar.pins[key]
    check(first and first.h==h and first.kind=="new" and first.words=="Turning" and acquired==14,
        "an actual bite produces a labelled fresh diamond and two map filters")
    advance(4000)
    sync()
    check(Radar.pins[key].id==first.id and Radar.pins[key].words=="Newly infected",
        "a turning victim keeps one marker when they start hunting")
    z.pos={x=195,y=312,z=0}
    sync()
    local site=Radar.pins["s"..z.mapId]
    check(site and site.p==z.site and dist2(z.site,z.pos)>14^2 and site.n==0 and totals()==1,
        "a moved hunter leaves a temporary infection site without inflating the population")
    now+=46
    sync()
    check(Radar.pins[key].kind=="hunt" and not Radar.pins["s"..z.mapId],
        "fresh highlight and infection site expire after 45 seconds")
    z.away,z.missing=true,now
    sync()
    check(Radar.pins[key].kind=="last" and Radar.pins[key].p==z.pos and not Radar.pins[key].h,
        "an unloaded zombie gets a last-known marker at the saved position")
    local old=Radar.pins[key].id
    validation.retire=old
    now+=12
    sync()
    check(Radar.pins[key].id~=old,"a dropped blip is replaced on the health check")
    validation.retire=nil
    z.away,z.missing=nil,nil
    sync()
    check(Radar.pins[key].h==h and Radar.pins[key].kind=="hunt","streaming back in resumes live tracking")
    C.mapBlips=false
    sync()
    check(not next(Radar.pins) and not next(Radar.labels) and labels==freed,"map toggle releases every pin and text key")
    C.mapBlips=true
    local other=ped(7912,145,302)
    exposed[other]={id=model(other),pos=peds[other],deadline=gameMinute+15}
    exposedCount=1
    sync()
    local otherKey="z"..exposed[other].mapId
    check(key~=otherKey and Radar.pins[otherKey].h==other and totals()==2,
        "re-enabling markers and scratching a new target cannot collide with a previous marker")
    local record={id="test",pos={x=2012,y=790,z=1},infectedAt=now}
    local records={{id="other",pos={x=22,y=1730,z=1}},record}
    Pack.regions={{pos=origin,records=records}}
    sync()
    local rk="z"..record.mapId
    local identity=Radar.pins[rk].id
    table.remove(records,1)
    sync()
    check(Radar.pins[rk].id==identity and Radar.pins[rk].p==record.pos and totals()==3,
        "offscreen infections use persistent keys when the first record is restored")
    check(Radar.pins[rk].kind=="new","new offscreen cases get highlighted too")
    emptyStreet()
    Wave.issue(2000)
    sync()
    local n,r,count=totals()
    check(n==0 and r==2000 and count==40 and not next(Wave.cells),
        "all 400 unseen wave areas are covered by 24 regions and 16 detail squares")
    local dest=Radar.center(400,1)
    validation.focus=dest
    sync()
    check(Radar.pins.c400 and Radar.pins.c400.n==5 and Radar.pins.c400.p.x==dest.x and not Radar.pins.b25,
        "a waypoint expands a distant region into separately labelled cells")
    Wave.issue(999998000)
    sync()
    n,r,count=totals()
    check(n==0 and r==1000000000 and count==40,"a billion wave members still use forty reserve markers")
    C.mapReserve=false
    sync()
    check(not next(Radar.pins),"reserve markers can be hidden separately")
    C.mapReserve=true
    validation.focus=nil
    emptyStreet()
    local people={}
    for i=1,301 do
        local person=ped(8000+i,hero.x+i*10,hero.y)
        local row={id=model(person),pos=peds[person],phase="hunt",hit=now-100,turned=now-80}
        cases[person]=row
        people[i]=row
    end
    people[300].turned=now
    sync()
    n,r,count=totals()
    check(n==301 and r==0 and count<=217 and Radar.pageCount==2 and Radar.stats.exact==192,
        "all 301 hunters are represented including those beyond the old 60 limit")
    check(Radar.pins["z"..people[300].mapId] and not Radar.pins["z"..people[301].mapId],
        "a distant newly turned zombie is prioritized ahead of older hunters")
    local visible={}
    for k,pin in pairs(Radar.pins) do if pin.h then visible[k]=true end end
    C.mapPage=2
    sync()
    for k,pin in pairs(Radar.pins) do if pin.h then visible[k]=true end end
    local all=true
    for _,person in ipairs(people) do if not visible["z"..person.mapId] then all=false end end
    check(all and totals()==301,"each individual zombie can be located across two pages with no double counting")
    C.mapPage=1
    validation.focus=peds[handle(8301)]
    sync()
    check(Radar.pins["z"..people[301].mapId]~=nil,"placing a waypoint promotes the desired distant street to page one")
    validation.focus=nil
    menuFn()
    for _,person in ipairs(people) do person.turned=now end
    Pack.nextBlips=0
    Pack.blips()
    check(Radar.queue~=nil,"a mass marker refresh is spread over frames")
    reset(true)
    Radar.unload()
    check(not Radar.queue and not next(Radar.pins) and labels==freed and acquired==retired,
        "reload mid-update releases icons, labels, both filters and all pending work")
    vise.gameui=nil
end
mapTests()
local function mapFailureDuringBite()
    hero.x,hero.y,hero.z=0,0,0
    C.hourly,C.dblHours,C.mapBlips,C.spread=0,0,true,true
    emptyStreet()
    local h=ped(8620,0,1.1)
    trigger=true
    step(50)
    check(cases[h] and cases[h].phase=="grab" and attacks[me],"Xbox bite begins with the map on")
    local place=Radar.place
    Radar.place=function() error("simulated marker failure") end
    Pack.nextBlips=0
    step(50)
    Radar.place=place
    check(failed["map retry"] and not Radar.queue and player==me and attacks[me] and not failed.stopped,
        "map refresh failure preserves the active hold and player state")
    failed["map retry"]=nil
    advance(650)
    check(bites==1 and cases[h].phase=="turn" and message~="Grabbing..." and attacks[me].landed,
        "Xbox bite completes exactly once while map recovery is pending")
    advance(2200)
    check(not attacks[me] and not cases[h].held and Radar.pins["z"..cases[h].mapId],
        "hold releases and the marker recovers on the next pass")
    advance(2200)
    local other=ped(8621,peds[h].x,peds[h].y+0.75)
    advance(1250)
    check(spread==1 and bites==1 and cases[other] and cases[other].phase=="turn",
        "hunter infected during a map failure can still infect another civilian")
    step(50,"0")
    check(not next(Radar.pins) and not player and not next(attacks),"human mode still clears the bite and pins after recovery")
end
mapFailureDuringBite()
local function nationalTests()
    emptyStreet()
    C.outbreak,C.airRaids,C.warning,validation.crisis=true,true,30,true
    hero.x,hero.y,hero.z=0,0,0
    origin=pos(me)
    local ob=Nation.start()
    Nation.advance(ob,1)
    check(ob.stage==0 and ob.reach==1 and not ob.fired.reveal and not ob.fired[50],"single unexplained incident with no public warning")
    Nation.advance(ob,49)
    check(not ob.fired[50],"no rumors before fifty active cases")
    Nation.advance(ob,50)
    check(ob.stage==1 and ob.fired[50] and not ob.fired[500],"rumors begin at fifty")
    Nation.advance(ob,500)
    check(ob.stage==2 and ob.fired[500] and not ob.fired[1000],"hospital precautions precede federal announcement")
    Nation.advance(ob,1000)
    local count=#ob.history
    Nation.advance(ob,2400)
    check(ob.fired[1000] and #ob.history==count and not ob.fired[2500],"flu announcement occurs exactly once within the same stage")
    Nation.advance(ob,2500)
    check(ob.stage==3 and ob.fired[2500] and not ob.regional,"local quarantine at 2500")
    Nation.advance(ob,10000)
    check(ob.stage==4 and ob.fired[10000] and not ob.regional,"mobilization and school closures at ten thousand")
    Nation.advance(ob,74999)
    check(ob.stage==5 and not ob.regional,"evacuation orders do not trigger premature martial law")
    Nation.advance(ob,75000)
    check(ob.regional and ob.fired[75000] and not ob.national,"regional order at seventy-five thousand")
    Nation.advance(ob,499999)
    City.run(ob)
    check(ob.stage==6 and not City.live and not ob.fired[500000] and not ob.fired.reveal,"no grid failure before 500000 or early public disclosure")
    local lamp,private,far=handle(8701),handle(8702),handle(8703)
    validation.objects={lamp,private,far}
    for i,h in ipairs(validation.objects) do
        peds[h]={x=if i==3 then 170 else 11,y=7,z=1,model="lit"..i,lit=true,prop=true,mission=i==2}
    end
    Nation.advance(ob,500000)
    City.run(ob)
    check(ob.stage==7 and City.live and validation.grid and not ob.national and not ob.cobalt
        and peds[lamp].intensity==0 and not peds[private].intensity and not peds[far].intensity,
        "500000 triggers grid failure independently of national law and dims only local public lights")
    check(City.traffic(ob,0.08)>1 and Nation.density(ob)<0.1,"dense evacuation vehicles with sparse foot traffic")
    local driver=ped(8710,0,6)
    local v=car(8711,0,6)
    peds[v].seats={[-1]=driver}
    peds[driver].riding=v
    local function route()
        Pack.seatNext,City.nextCar=0,0
        Pack.scanSeats()
    end
    Doors.claims[driver]=true
    route()
    check(not peds[v].orders,"an active extraction owns its car")
    Doors.claims[driver],peds[v].seats[1]=nil,me
    route()
    check(not peds[v].orders,"evacuation never commandeers the player's car")
    peds[v].seats[1]=nil
    route()
    route()
    check(peds[v].orders==1 and peds[v].destination.y>550,"a live civilian driver gets a single outbound order")
    local zombie=ped(8712,2,6)
    cases[zombie]={id=model(zombie),pos=pos(zombie),phase="hunt",phaseOffset=0,nextTask=0,nextBite=0}
    local function uniform(_) return "test-guard" end
    City.officer="local-officer"
    check(City.uniform(function() return nil end)=="local-officer","missing uniform asset falls back to a local officer model")
    City.style=nil
    City.patrol(ob,uniform)
    timer+=300; now+=0.3
    City.patrol(ob,uniform)
    local unit=next(City.units)
    check(unit and peds[unit].cop and peds[unit].threat==zombie,"newly equipped patrol engages a nearby active infected NPC")
    cases[zombie].phase="turn"
    City.patrol(ob,uniform)
    check(peds[unit].roams==1,"patrol resumes street search when its target is gone")
    cases[zombie].phase="hunt"
    local z=cases[zombie]
    z.stalls=2
    local old=pos(zombie)
    Pack.walk(zombie,z,true)
    local moved=dist2(old,pos(zombie))
    check(moved>0 and moved<0.04 and not peds[zombie].warps and z.strideUntil>now,
        "a repeatedly stuck hunter takes a physical step without a coordinate warp")
    cases[zombie]=nil
    Nation.advance(ob,499999)
    City.run(ob)
    check(not City.live and not validation.grid and peds[lamp].intensity==1 and not next(City.units)
        and not peds[unit].mission,"falling under the threshold restores lighting and releases guards")
    Nation.advance(ob,2000000)
    check(not ob.cobalt and not ob.national and ob.reach==1 and not ob.fired.reveal,
        "two million confined to one region cannot authorize Cobalt")
    gameMinute+=200
    ob.travel=20
    ob.stab=12
    Nation.advance(ob,2000000)
    local total=0
    for _,n in ipairs(ob.region) do total+=n end
    check(ob.national and ob.reach==10 and total==ob.active and ob.fired.reveal and not ob.cobalt,
        "sustained widespread transmission activates national law and delayed disclosure without duplicate totals")
    gameMinute+=29
    Nation.advance(ob,2000000)
    check(not ob.cobalt and ob.lost==29,"containment must fail for a full thirty game minutes")
    gameMinute+=1
    Nation.advance(ob,1999999)
    check(ob.failed and not ob.cobalt,"failed containment alone never authorizes an early strike")
    Nation.advance(ob,2000000)
    check(ob.cobalt and ob.fired[2000000] and not ob.collapse,"Cobalt requires both two million active and sustained failed containment")
    Wave.reserve=2000000
    local function frame()
        lastDraw=now
        Air.update(ob)
        Air.draw(1920,1080,ob)
    end
    Air.available=nil
    overlay=false
    frame()
    check(not ob.strike and not validation.impacts,"no unseen raid when the HUD cannot draw")
    overlay=true
    frame()
    check(ob.strike and validation.warning=="T-30" and ob.strike.rendered,"airstrike starts with the complete on-screen timer")
    origin.x+=900
    frame()
    origin.x-=900
    check(not ob.strike and not validation.impacts,"teleport cancels the fixed local raid without chasing the player")
    validation.noJet=true
    now+=16
    frame()
    for _=1,29 do now+=1; frame() end
    check(not ob.strike and not validation.impacts,"failed jet creation cancels impacts")
    validation.noJet=false
    now+=91
    frame()
    for _=1,149 do now+=0.2; frame() end
    check(validation.planes==2 and validation.warning=="T-01" and not validation.impacts,"a visible pair of jets makes no early impacts")
    for _=1,30 do now+=0.2; frame() end
    check(validation.impacts==11 and validation.fires==6 and ob.scorched==5 and validation.retired==2 and not ob.strike,
        "staggered pass resolves five sectors and cleans up both jets")
    for _=1,4 do
        now+=116
        frame()
        for _=1,180 do now+=0.2; frame() end
    end
    check(ob.scorched==25 and validation.retired==10,"five distinct sweeps cover all 25 sectors")
    local district=Wave.visit({x=1500,y=700,z=0},"witness")
    Wave.issued=2000000
    C.spread=true
    Wave.spreadAway()
    check(district.gained==0,"affected districts pause secondary infections without removing survivors")
    now+=5
    gameMinute+=61
    Wave.spreadAway()
    check(district.gained>0,"offscreen encounters resume an hour after the sweep")
    Nation.advance(ob,5000000)
    check(ob.collapse and ob.stage==9 and Nation.density(ob)<0.03 and City.traffic(ob,1)<1,"collapse leaves only remnants and thinning evacuation traffic")
    City.run(ob)
    reset(true)
    check(not player and not Pack.ob and not City.live and not validation.grid,"returning to human clears the entire response")
    validation.crisis,validation.objects=false,nil
end
nationalTests()
local function waterTests()
    C.outbreak,C.headshots,C.riseDead,C.cars,C.spread=false,true,true,true,true
    C.hourly,C.dblHours=0,0
    hero.x,hero.y,hero.z=0,0,0
    emptyStreet()
    local h=corpse(9100,0,3)
    advance(7200)
    local actor=peds[h]
    actor.simulateChase,actor.shore=true,9
    local function vessel(n,y,afloat)
        local v=handle(n)
        peds[v]={x=0,y=y,z=0,boat=true,model="test-boat",floating=afloat,seats={}}
        table.insert(vehicles,v)
        return v
    end
    local dry=vessel(9101,6,false)
    local protectedBoat=vessel(9102,7,true)
    peds[protectedBoat].mission=true
    local empty=vessel(9103,16,true)
    local launch=vessel(9104,27,true)
    local rider=ped(9105,0,27)
    peds[rider].riding=true
    peds[launch].seats[1]=rider
    C.riseDead=false
    advance(700)
    check(not Swim.boats[dry] and not Swim.boats[protectedBoat] and Swim.boats[empty] and Swim.boats[launch].occupied,
        "shore scan finds an afloat passenger even with corpse scanning off and skips dry or mission boats")
    check(cases[h].boat==launch and actor.runTo and actor.runTo.h==launch and not rams[h],
        "hunter on shore favors an occupied boat over a closer empty hull")
    advance(2100)
    check(actor.swimming and cases[h].swimming and actor.y>9 and not actor.rate and not actor.warps,
        "approach crosses the simulated shoreline and switches to swimming without teleporting")
    peds[launch].x=9
    advance(1500)
    check(actor.x>0.5 and actor.runTo and actor.runTo.h==launch and not cases[rider] and not actor.riding,
        "swim pursuit follows a moving boat without grabbing its riders or boarding")
    peds[launch].x,peds[launch].y=actor.x,actor.y+3.5
    advance(2200)
    check(actor.alongside and actor.alongside.boat==launch and not rams[h] and not attacks[h] and not meals[h],
        "swimmer moves alongside the hull with no land attacks")
    local side=actor.alongside.x
    advance(2450)
    check(actor.alongside.x~=side and not actor.warps,"stuck swimmer retries on the other side of the boat")
    peds[launch].floating=false
    advance(500)
    check(cases[h].boat==empty and not Swim.boats[launch],"beached target is discarded and an afloat boat takes its place")
    peds[empty].model="test-car"
    peds[empty].boat,peds[empty].car=false,true
    advance(800)
    check(not cases[h].boat and not next(Swim.boats) and actor.swims,"recycled boat handle releases pursuit and the swimmer keeps exploring")
    actor.diving,actor.swimming,actor.z=true,false,-6
    hero.diving,hero.z=true,-1
    actor.airUsed,actor.airLimit,actor.airClock=3,17,true
    hero.airUsed,hero.airLimit,hero.airClock=2,22,true
    -- End the first water interval so the next dive has its own original limit.
    actor.diving,actor.shore=false,nil
    advance(500)
    actor.diving,actor.airLimit=true,17
    advance(1150)
    check(not actor.flags[211] and not hero.flags[211] and actor.airLimit>=3600 and hero.airLimit>=3600,
        "NPC and player gain a renewable air allowance in addition to the drowning flag")
    local diver=ped(9106,actor.x,actor.y+7)
    peds[diver].diving=true
    advance(900)
    check(cases[h].target==diver and not attacks[h] and not Bite.following[h],"submerged prey can be followed across depth without a dry-land bite")
    peds[diver]=nil
    actor.flags[211],hero.flags[211]=true,true
    advance(650)
    check(not actor.flags[211] and not hero.flags[211],"water checks repair an engine reset of both drowning flags")
    actor.airUsed,hero.airUsed=actor.airLimit-6,hero.airLimit-6
    advance(950)
    check(actor.airLimit-actor.airUsed>3500 and hero.airLimit-hero.airUsed>3500 and player==me and not actor.dead,
        "long dives renew before the air reserve expires")
    actor.diving,actor.z=false,0
    vehicles={}
    advance(850)
    check(actor.airLimit==17 and not cases[h].swimming and actor.rate and not actor.warps,
        "back on land the walker restores its own air limit and land movement")
    actor.noBreath,actor.diving=true,true
    advance(1100)
    check(actor.airLimit==17 and not actor.flags[211],"a missing breath measurement leaves the timer alone and retains drowning protection")
    step(50,"0")
    check(hero.airLimit==22 and hero.flags[211] and actor.flags[211] and not next(Swim.boats),
        "ending the outbreak underwater restores normal breathing and clears tracked vessels")
    hero.diving,hero.z,hero.airUsed,hero.airClock,hero.airLimit=false,0,nil,nil,nil
    C.riseDead=true
    emptyStreet()
    local walker=corpse(9110,0,3)
    advance(7200)
    local ferry=vessel(9111,19,true)
    advance(3200)
    check(peds[walker].shoreApproach==ferry and not peds[walker].warps,
        "a path ending at the waterline tries a short approach toward a floating hull")
    peds[ferry].seats[-1]=me
    advance(750)
    check(not Swim.boats[ferry] and not cases[walker].boat,"the player's boat is left alone")
    peds[ferry].seats[-1]=nil
    advance(3200)
    hero.x=450
    step(50)
    check(not next(Swim.boats) and not peds[walker].warps,"a map jump drops stale boats without transporting their pursuers")
    hero.x=0
    step(50,"0")
end
waterTests()
check(not next(failed),"no native dispatch errors or state left after outbreak reset")
unloadFn("reload")
print(tests,"scenarios passed")
end
runTests()
