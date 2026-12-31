-- Run in a fresh VM. No command, reset or map initialization before startup.
-- Keep all production defaults. Supply the six icon and two filter hooks.
local function firstBite()
    local n=0
    local function add()
        n+=1
        return 1100+n
    end
    vise.gameui={map={row_add=add,sprite_add=add,style_add=add,
        row_remove=noop,sprite_remove=noop,style_remove=noop},text_key=add,text_key_release=noop}
    assert(C.mapBlips and C.spread and not player and not next(Radar.pins))
    local h=ped(9931,0,1.05)
    trigger,lStick=coldPad,coldPad
    step(coldStep,if coldPad then nil else "Z")
    assert(player==me)
    advance(410)
    trigger=coldPad
    step(coldStep,if coldPad then nil else "B")
    assert(cases[h] and cases[h].phase=="grab")
    local firstMarker=false
    for _=1,math.ceil(6000/coldStep) do
        step(coldStep)
        assert(player and cases[h] and not next(failed),"first grab lost the session")
        if cases[h].phase=="grab" and next(Radar.pins) then firstMarker=true end
    end
    assert(firstMarker and n>=15 and bites==1 and cases[h].phase=="hunt" and not attacks[me])
    local victim=ped(9932,peds[h].x,peds[h].y+0.7)
    for _=1,math.ceil(1500/coldStep) do step(coldStep) end
    assert(spread==1 and cases[victim] and cases[victim].phase=="turn" and not next(failed))
    assert(Radar.pins["z"..cases[victim].mapId])
    unloadFn("reload")
    assert(not next(Radar.pins) and not player and not next(failed))
    print("PASS",if coldPad then "Xbox first bite" else "Keyboard first bite",coldStep,"ms frames, first marker, turn, spread and reload")
end
firstBite()
