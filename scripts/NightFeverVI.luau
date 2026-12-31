-- Night Fever VI 1.13.1 | offline free roam, GTA VI 1.0.2.1 / VISE 1.2.2
-- Z starts zombie form. 0 returns to human. B bites.
-- H headbutts. Xbox RS bites, LB+RS scratches, RB+RS rams. LS+RS toggles.
-- Community edition. Original procedural bite motion. Optional custom WAVs are disabled.
-- L scratches (turns in 5 to 60 game minutes by default). Zombie form never tires and
-- runs faster; sprinting infected are faster too. Zombie state is session-local.
local World = require("world_helpers")
local hasMotion, motion = pcall(require, "nfvi_bite")
local bonePoseOk, bonePose = pcall(require, "pose_helpers")
if not bonePoseOk then bonePose = nil end

local C = {
    zombie = "Z", human = "0", bite = "B", scratch = "L", fastScratch = true, pad = true, bash = "H", cars = true, bleeding = true,
    reach = 1.75, biteReach = 2.0, cone = 0.16, impact = 0.50, hold = 1.72, recovery = 1.76, turn = 3.40,
    scan = 0.28, hunt = 40, release = 98, blood = true, tear = true, marks = true, collapse = true,
    remoteGrowth=24, police=true, dblHours=3, hourly=2000, outbreak=true, growHours=3,
    mapReserve=true, mapSites=true, mapPage=1,
    airRaids=true, warning=30, strikeGlow=true, bulletins=true,
    cap = 1000000000, spread = true, poses = true, sounds = false, hud = true, markers = true, mapBlips = true,
    sprint = true, sprintSpeed = 6.6, tackle = true, animals = true, riseDead = true, bodies = 110,
    headshots = true, reactions = true, dismember = true, dismemberAfter = 5,
}
local N, I, UI = vise.native, vise.input, vise.ui
local pose = vise.anim and vise.anim.pose
local failed = {}
local function report(key, message)
    if failed[key] then return end
    failed[key] = true
    vise.log("Night Fever VI | " .. key .. " | " .. tostring(message))
end

-- Read calls fail closed. Void calls return true on successful dispatch only.
local function call(name, sig, ...)
    local ok, a, b, c = pcall(N.call, name, sig, ...)
    if not ok then
        report(name, a)
        return nil
    end
    if string.sub(sig, -2) == "->" then return true end
    return a, b, c
end

-- Cosmetics added to the desktop copy are optional on older VISE maps.
-- Resolve them once rather than calling unavailable natives per hunter.
local optionalNames={}
local function optionalNative(name,sig,...)
    if optionalNames[name]==nil then
        local ok,id=pcall(N.resolve,name)
        optionalNames[name]=ok and id~=nil and id~=false
    end
    if optionalNames[name] and not failed[name] then return call(name,sig,...) end
    return nil
end
local now, nextScan, nextPose, ready, nextSound = 0, 0, 0, 0, 0
local player, playerModel, origin, aim, lastTimer
local exposed: {[string]:any}={}
local pinned, witnesses, incidents = {}, {}, {}
local cases: {[string]:any} = {}
local attacks: {[string]:any} = {}
local crowd: {[string]:any} = {}
local markers = {}
local pack, turning, bites, spread, serial = 0, 0, 0, 0, 0
local meals: {[string]:any} = {}
local rams: {[string]:any} = {}
local feedingOn, animals, permanent = {}, {}, {}
local Doors={claims={}}
local usingPad=false
local stopMeal
local severedTotal = 0
local pendingSever = {}
local message, untilTime, lastHint = "", 0, -10
local restore, toggle, inReach = false, false, false
local sounds = {}
local protected = { ["0X6B13B6B43F959856"] = true } -- vise-validate: model-hash
if vise.mm3_64 then
    for _, name in ipairs({"player_story000_00", "player_story000_01"}) do
        local ok, key = pcall(vise.mm3_64, name)
        if ok and type(key) == "string" then protected[string.upper(key)] = true end
    end
end

local function textBuf(text)
    local b = buffer.create(#text + 1)
    buffer.writestring(b, 0, text)
    return b
end

local function notice(text, force)
    message, untilTime = text, now + 1.65
    -- Native hints also work with the optional VISE menu plugin disabled.
    if force or (now - lastHint > 2 and (not UI or not UI.available() or not C.hud)) then
        lastHint = now
        call("VISE::_SHOW_HINT", "buf,buf,f32,u32,u32,u32,u32->i32",
            textBuf("Night Fever VI"), textBuf(text), 2.1, 0, 0, 0, 0)
    end
end

local function sound(name, pos, own)
    if not C.sounds or not vise.audio or not origin or not pos then return end
    if not own and (now < nextSound or now < ready) then return end
    nextSound = now + 1.3
    local path = "NightFeverVI/" .. name .. ".wav"
    local audio = vise.audio
    if audio.play_at and audio.listener then
        local hdg = call("ENTITY::GET_ENTITY_HEADING", "h->f32", player)
        if hdg then
            pcall(audio.listener, origin.x, origin.y, origin.z, hdg)
            local ok, id = pcall(audio.play_at, path, pos.x, pos.y, pos.z,
                {volume = if own then 0.60 else 0.38, near = 2, far = 23})
            if ok and type(id) == "number" then
                sounds[id] = now + 3
                return
            end
        end
    end
    if own and audio.play then pcall(audio.play, path) end
end

local function exists(h)
    return h ~= nil and N.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function model(h)
    return call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
end

local function pos(h): {x:number,y:number,z:number}?
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if type(x) == "number" and type(y) == "number" and type(z) == "number"
        and x == x and y == y and z == z then
        return {x = x, y = y, z = z}
    end
    return nil
end

local function dist2(a: any, b: any): number
    return (a.x-b.x)^2 + (a.y-b.y)^2 + (a.z-b.z)^2
end

local function walking(h)
    return call("PED::IS_PED_ON_FOOT", "h->b", h) == true
        and call("PED::IS_PED_RAGDOLL", "h->b", h) == false
        and call("PED::IS_PED_SWIMMING", "h->b", h) == false
end

-- Call only after checking existence. Never adopt mission peds or other players.
local function ambient(h, id)
    if h == player or call("PED::IS_PED_A_PLAYER", "h->b", h) ~= false
        or call("PED::IS_PED_HUMAN", "h->b", h) ~= true
        or (not pinned[h] and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) ~= false)
        or call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", h, true) ~= false then return nil end
    local m = model(h)
    if not m or (id and id ~= m) or protected[string.upper(tostring(m))] then return nil end
    return m
end

local function facing(from, to, cone)
    if not aim then return false end
    local dx, dy = to.x-from.x, to.y-from.y
    local len = math.sqrt((dx*dx + dy*dy) * (aim.x^2 + aim.y^2))
    return len > 0.0001 and dx*aim.x + dy*aim.y >= (cone or C.cone) * len
end

-- A target's physical component can disappear before its handle does.
-- Query a point in front of a loaded target, never pass a second actor
-- to the visibility test. Fail closed if the game rejects the call.
local function sight(who,target,from,to,edge,grip)
    if who==target or not from or not to or not origin or dist2(origin,from)>125^2
        or failed["ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD"] then return false end
    if not exists(who) or not exists(target)
        or call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",who)~=true
        or call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",who)~=true
        or call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",target)~=true
        or call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",target)~=true then return false end
    -- The ordinary ray can hit the other person's shoulder during a hold.
    -- Keep the already confirmed line while both actors remain on that
    -- short, clear segment. Always recheck streaming and actor identity.
    if grip and grip.clearFrom and dist2(from,to)<=C.biteReach^2 then
        local f,t=grip.clearFrom,grip.clearTo
        local length=math.sqrt(dist2(f,t))
        local extent=length+(if length<=1.08 then 0.38 else 0.14)
        if math.sqrt(dist2(f,from))+math.sqrt(dist2(from,t))<=extent
            and math.sqrt(dist2(f,to))+math.sqrt(dist2(to,t))<=extent then return true end
    end
    local dx,dy=from.x-to.x,from.y-to.y
    local k=math.min(0.35,(if edge then 0.12 else 0.31)/math.max(0.05,math.sqrt(dx*dx+dy*dy)))
    local clear=call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD","h,v3,b,b->b",who,
        to.x+dx*k,to.y+dy*k,to.z+(if edge then 0 else 0.28),false,false)
    if not grip or clear==nil then return clear==true end
    if not clear then
        -- Check both halves of the gap instead of aiming into the body.
        local x,y,z=(from.x+to.x)*0.5,(from.y+to.y)*0.5,(from.z+to.z)*0.5+0.46
        if call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD","h,v3,b,b->b",who,x,y,z,false,false)~=true
            or call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD","h,v3,b,b->b",target,x,y,z,false,false)~=true then return false end
    end
    grip.clearFrom,grip.clearTo=from,to
    return true
end

local function contact(who, from, target, to, reach, held)
    if not (from and to and math.abs(from.z-to.z) < 1.05
        and dist2(from, to) <= reach*reach
        and (held or who ~= player or facing(from, to))) then return false end
    return sight(who,target,from,to)
end

-- Additive joint rotations preserve the engine's walking, foot placement and balance.
local function rotation(x,y,z)
    local a=math.sqrt(x*x+y*y+z*z)
    local f=math.sin(math.rad(a)*0.5)/math.max(a,0.00001)
    return {x=x*f,y=y*f,z=z*f,w=math.cos(math.rad(a)*0.5)}
end

local function compose(a,b)
    return {w=a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z,
        x=a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,
        y=a.w*b.y-a.x*b.z+a.y*b.w+a.z*b.x,
        z=a.w*b.z+a.x*b.y-a.y*b.x+a.z*b.w}
end

local function sample(track, t)
    local f = math.clamp(t, 0, 1) * (#track/4 - 1)
    local i = math.min(math.floor(f), #track/4 - 2)
    local u = f - i
    local k = i*4 + 1
    local function component(j)
        return track[k+j]*(1-u) + track[k+j+4]*u
    end
    local x, y, z, w = component(0), component(1), component(2), component(3)
    local s = 1/math.sqrt(x*x+y*y+z*z+w*w)
    return {x=x*s, y=y*s, z=z*s, w=w*s}
end

local simpleRig = {}
-- Separate shoulder lift, elbow curl and hand flexion. The game still provides
-- foot contact, ankle roll, knee flexion and the base walk or run.
local function ramp(f)
    f=math.clamp(f,0,1)
    return f*f*(3-2*f)
end

local function animate(h,phase,offset)
    if not C.poses or not pose or not pose.set_many then return end
    local z=cases[h]
    if z and z.paused then return end
    local a=attacks[h]
    local age=if a then now-a.start else 0
    local biting=a~=nil and not a.scratch and age<C.hold
    local t=now*(3.18+0.25*math.sin(offset))+offset
    local sway=math.sin(t*0.73)
    local lurch=math.sin(t)+0.32*math.sin(t*2+0.5)
    local hitch=math.max(0,math.cos(t*0.87))^10
    local side=if math.sin(offset+1)>0 then 1 else -1
    local pitch=17+3*lurch+3*hitch
    local cant=side*3+2*sway
    local jaw=9+2*hitch
    local head=side*6+3*math.sin(t*0.57)+5*hitch
    local nod=-10+3*math.sin(t-0.55)
    -- Arms mostly hang loose so the engine locomotion keeps its own swing.
    -- Only a modest curl keeps them from clipping stiffly at the sides;
    -- locking the elbows at fixed angles was the old marionette look.
    local hook,loose=30+4*math.sin(t-0.6),10+3*sway
    local curlL,curlR=hook,loose
    local raiseL,raiseR=16+3*lurch,12-3*lurch
    local outL,outR=10,8
    local wristL,wristR=-18+3*sway,-6
    if side<0 then
        curlL,curlR=loose,hook
        raiseL,raiseR=raiseR,raiseL
        outL,outR=outR,outL
        wristL,wristR=wristR,wristL
    end
    local grip=0
    local meal=meals[h]
    if meal then
        local t0=now-meal.start
        local crouch=ramp((t0-0.16)/0.42)*ramp((meal.untilTime-now)/0.35)
        local chew=(1+math.cos((t0-0.79)*8.61))*0.5
        local dive=ramp(t0/0.12)*ramp((0.39-t0)/0.22)
        pitch+=dive*24+(43+15*chew)*crouch
        cant+=crouch*(6*side+3*math.sin(5*t0))
        head+=side*18*(1-chew)*crouch
        nod+=crouch*(8+22*chew)
        jaw=5+21*(1-chew)
        raiseL+=dive*52+crouch*22
        raiseR+=dive*47+crouch*29
        outL+=crouch*14
        outR+=crouch*16
        curlL+=crouch*24
        curlR+=crouch*20
    elseif a and a.scratch then
        local swipe=ramp((age-0.06)/0.25)*(1-ramp((age-0.37)/0.42))
        local arc=ramp((age-0.2)/0.27)
        pitch+=17*swipe
        cant-=10*swipe
        raiseR+=95*swipe
        outR+=(48-59*arc)*swipe
        curlR+=14*swipe
        wristR-=22*swipe
    elseif phase=="grab" or (z and z.held and z.phase=="hunt") then
        local u=ramp((now-z.atGrab+C.impact)/C.impact)
        -- The victim fights the hold instead of standing like a statue.
        local struggle=math.sin(now*13+z.phaseOffset)*2.2*(1-u*0.4)
        pitch,cant,head,nod,jaw=3+9*u,3*side+struggle,11*side+struggle,-9*u,8
        raiseL,raiseR=19+18*u,14+18*u
        outL,outR=14,13
        curlL,curlR=18+13*u,15+17*u
        wristL,wristR=-8,-6
    elseif phase=="turn" then
        local elapsed=now-z.hit
        local arch=ramp(elapsed/0.19)*(1-ramp((elapsed-0.47)/0.50))
        local flinch=arch*math.sin(16*elapsed)
        local shock=math.exp(-((elapsed-1.17)/0.38)^2)
        local change=ramp((elapsed-1.85)/math.max(C.turn-2.25,0.65))
        local fold=math.exp(-((elapsed-C.turn+0.81)/0.43)^2)
        local human=1-change
        pitch=pitch*change+human*(3+8*arch+20*shock)+19*fold
        cant=cant*change+side*(5*human+6*arch+9*fold)+2*flinch
        head=head*change+side*(11*human+15*arch+12*fold)
        local recoil=ramp((elapsed-0.26)/0.16)*(1-ramp((elapsed-0.56)/0.39))
        pitch-=18*recoil
        head-=side*19*recoil
        nod=nod*change-21*arch+12*shock+14*fold-11*recoil
        jaw=8+14*arch+6*change
        -- Fingers fly up briefly at contact, then one hand clutches the
        -- bleeding wound at the neck before the arms drop as the turn sets in.
        local clutch=1-ramp((elapsed-0.85)/0.55)
        raiseL=raiseL*change+human*(6+27*(1-ramp(elapsed/1.1))+27*arch+6*flinch+9*shock+34*clutch)
        raiseR=raiseR*change+human*(6+26*(1-ramp(elapsed/1.1))+20*arch-5*flinch+10*shock+30*clutch)
        outL=outL*change+human*(10+53*arch)
        outR=outR*change+human*(9+41*arch)
        curlL=curlL*change+human*(8+23*(1-ramp(elapsed/0.9))+18*arch+11*shock+38*clutch)
        curlR=curlR*change+human*(7+25*(1-ramp(elapsed/0.9))+23*arch+31*shock+34*clutch)
        wristL,wristR=wristL*change+9*arch,wristR*change+8*arch
    elseif biting then
        grip=ramp(age/0.36)*(1-ramp((age-1.05)/(C.hold-1.05)))
        local lean=ramp((age-0.14)/0.37)*(1-ramp((age-0.80)/0.52))
        pitch=pitch+(13+(a.bend or 0))*lean+3*grip
        cant=cant+side*9*lean
        head=head+side*18*grip
        nod=nod+10*lean
        jaw=jaw+19*grip-17*ramp((age-0.43)/0.12)*grip
        raiseL,raiseR=raiseL+(100-raiseL)*grip,raiseR+(94-raiseR)*grip
        outL,outR=outL+(26-outL)*grip,outR+(24-outR)*grip
        curlL,curlR=curlL+(29-curlL)*grip,curlR+(26-curlR)*grip
        wristL,wristR=wristL*(1-grip),wristR*(1-grip)
        if a.landed then
            local elapsed=now-a.landedAt
            local rip=ramp((elapsed-0.21)/0.20)*(1-ramp((elapsed-0.53)/0.48))
            pitch-=25*rip
            head-=side*36*rip
            nod-=15*rip
            cant-=side*12*rip
            curlL+=29*rip
            curlR+=19*rip
            jaw=3+12*ramp((elapsed-0.59)/0.16)
        end
    end
    if z and phase=="hunt" and not meal and not biting and not z.held then
        local running=(z.runUntil or 0)>now
        local twitch=math.max(0,math.sin(now*2.33+offset))^6
        pitch+=(if running then 6 else 2)+3*twitch
        head+=side*(10*twitch-5)
        nod-=6*twitch
        if running then
            -- Let the native sprint swing drive the shoulders and elbows.
            raiseL,raiseR=4+3*hitch,6
            curlL,curlR=5,8
            outL,outR=3,4
            cant*=0.55
        else
            -- Shamble: arms raised forward and hooked, swaying with the
            -- gait cycle; hunched spine, lolling head. Not a normal walk.
            local gait=math.sin(now*3.18+z.phaseOffset)
            raiseL,raiseR=58+10*gait+6*sway,52-8*gait-6*sway
            outL,outR=14+4*gait,12-4*gait
            curlL=32+8*math.sin(now*1.7+z.phaseOffset)
            curlR=26+8*math.cos(now*1.9+z.phaseOffset)
            wristL,wristR=-24,-18
            pitch+=3+3*math.sin(now*3.18+z.phaseOffset)
            cant+=4*gait
            head+=side*(7+5*gait)
        end
    end
    local ram=rams[h]
    if ram then
        -- Pull back, snap from the waist, then recoil. Keep the arms relaxed.
        local elapsed=now-ram.start
        local load=ramp(elapsed/0.28)*(1-ramp((elapsed-0.28)/0.14))
        local hit=ramp((elapsed-0.26)/0.16)*(1-ramp((elapsed-0.45)/0.23))
        local rebound=ramp((elapsed-0.47)/0.17)*(1-ramp((elapsed-0.65)/0.34))
        pitch=16-21*load+ram.lean*hit-17*rebound
        nod=-6-14*load+24*hit-12*rebound
        cant,head,jaw=side*3*(1-hit),head*(1-hit),4
        raiseL,raiseR=10+16*load-12*hit,12+10*load-14*hit
        curlL,curlR=13+8*load,13+8*load
        if ram.pull then
            -- Reach through the opening, brace, then pull back as the rider exits.
            local reach=ramp((now-ram.pull.at-0.10)/0.32)
            local tug=if ram.pull.open then ramp((now-ram.pull.open-0.32)/0.50) else 0
            pitch+=reach*(19-29*tug)
            cant+=reach*(5-11*tug)
            raiseL+=reach*(61-36*tug)
            raiseR+=reach*(55-32*tug)
            curlL+=reach*(9+45*tug)
            curlR+=reach*(13+40*tug)
            outL,outR=10,13
        end
    end
    local bones = {
        SKEL_Spine2={rot=rotation(0,cant*0.28,pitch*0.35)},
        SKEL_Spine3={rot=rotation(2*sway,cant*0.50,pitch*0.43)},
        SKEL_Spine5={rot=rotation(0,cant*0.22,pitch*0.22)},
        SKEL_Neck0={rot=rotation(-head*0.40,head*0.40,nod*0.54)},
        SKEL_Head={rot=rotation(head*0.50,head*0.52,nod*0.46)},
        SKEL_L_UpperArm={rot=rotation(0,outL,raiseL)},
        SKEL_R_UpperArm={rot=rotation(0,-outR,raiseR)},
        SKEL_L_Forearm={rot=rotation(-3,1,curlL)},
        SKEL_R_Forearm={rot=rotation(3,-1,curlR)},
        SKEL_L_Hand={rot=rotation(0,2,wristL)},
        SKEL_R_Hand={rot=rotation(0,-2,wristR)},
    }
    if biting and hasMotion then
        for name,track in pairs(motion) do
            if bones[name] then
                -- Fade the take out before resuming locomotion. VI's different arm
                -- axes need only a fraction of the original shoulder rotation.
                local q=sample(track,age/C.hold)
                local influence=grip*(if string.find(name,"Arm") or string.find(name,"Forearm") then 0.19 else 0.60)
                local x,y,w=q.x*influence,q.y*influence,q.z*influence
                local f=1+(q.w-1)*influence
                local s=1/math.sqrt(x*x+y*y+w*w+f*f)
                bones[name].rot=compose(bones[name].rot,{x=x*s,y=y*s,z=w*s,w=f*s})
            end
        end
    end
    local opts={weight=if ram or biting or meal or (a and a.scratch) or (z and z.held) then 0.96 else 0.78,additive=true,ttl=if h==player then 300 else 1600}
    local ok,applied,why
    if not simpleRig[h] then
        ok,applied,why=pcall(pose.set_many,h,bones,opts)
        if not ok or not applied then simpleRig[h]=true end
    end
    if simpleRig[h] then
        ok,applied,why=pcall(pose.set_many,h,{SKEL_Spine3=bones.SKEL_Spine3,SKEL_Head=bones.SKEL_Head,
            SKEL_L_UpperArm=bones.SKEL_L_UpperArm,SKEL_R_UpperArm=bones.SKEL_R_UpperArm},opts)
    end
    if not ok or not applied then report("pose",why or applied) end
    -- A few NPC rigs omit the facial joints. Keep a missing jaw independent of the body.
    if pose.set then
        pcall(pose.set,h,"FB_Jaw",{rot=rotation(0,0,-jaw),weight=opts.weight,additive=true,ttl=opts.ttl})
    end
end

-- Only this script's changes are reverted. Never wash unrelated dirt, wounds or clothing.
local FACE, CHEEK, CHEST_L, CHEST_R, HANDS = 0xCE0CA3B7, 0x34299488, 0xDF2265B3, 0xFCAB007B, 0xFA2CAD42
local stains = {}
local function stain(h, pack)
    if not C.blood then return end
    if not stains[h] then
        stains[h] = {id=model(h), packs={}, preexisting=call("PED::_IS_BLOODY","h->b",h) ~= false}
    end
    local row = stains[h]
    if (row.packs[pack] or 0) >= 2 then return end
    local blend=if pack==HANDS then 0.0 else 1.0
    if call("PED::APPLY_PED_DAMAGE_PACK","h,u32,f32,f32->",h,pack,blend,1.0) then
        row.packs[pack] = (row.packs[pack] or 0) + 1
    end
end

-- Emit only the game's wound effect. A ped can carry one at a time.
-- Check the actual skeleton instead of guessing a screen-space mouth position.
local function bleed(h,feeding)
    local row=stains[h]
    if not C.blood or not C.bleeding or not row or row.preexisting or not exists(h)
        or model(h)~=row.id or failed["PED::_SET_BLEEDING_WOUND_EFFECT_ON_PED"] then return end
    local tag=if feeding then 21030 else 14283
    local idx=call("PED::GET_PED_BONE_INDEX","h,i32->i32",h,tag)
    local name=if feeding then "SKEL_Head" else "SKEL_Neck0"
    if not idx or idx<0 or idx~=call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME","h,u32->i32",h,vise.joaat(name)) then return end
    if feeding then
        local jaw=vise.joaat("FB_Jaw")
        local j=call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME","h,u32->i32",h,jaw)
        if j and j>=0 and j==call("PED::GET_PED_BONE_INDEX","h,i32->i32",h,jaw) then tag=jaw end
    end
    local strength=if feeding then 0.39 else 0.98
    local x,y,k=if feeding then 0 else 0.042,if feeding then 0.079 else 0.049,if feeding then (if tag==21030 then -0.054 else -0.012) else 0.0
    if call("PED::_SET_BLEEDING_WOUND_EFFECT_ON_PED","h,i32,i32,v3,v3,f32->",
        h,0,tag,x,y,k,0.0,0.0,0.0,strength) then
        row.flow={start=now,duration=if feeding then 2.6 else 1.65,initial=strength,update=now+0.16}
    end
end
local function updateBlood()
    for h,row in pairs(stains) do
        local flow=row.flow
        if not flow or (C.blood and C.bleeding and now<flow.update) then continue end
        if not exists(h) or model(h)~=row.id then
            stains[h]=nil
            continue
        end
        local t=if C.blood and C.bleeding then (now-flow.start)/flow.duration else 1
        local amount=flow.initial*(1-ramp(t))
        call("PED::_UPDATE_BLEEDING_WOUND_EFFECT_ON_PED","h,f32->",h,amount)
        if t>=1 then row.flow=nil else flow.update=now+0.16 end
    end
end
local function cleanStains(h)
    local row = stains[h]
    stains[h] = nil
    if not row or not exists(h) or model(h) ~= row.id then return end
    if row.flow then call("PED::_UPDATE_BLEEDING_WOUND_EFFECT_ON_PED","h,f32->",h,0.0) end
    for _,id in ipairs(row.decals or {}) do
        call("GRAPHICS::REMOVE_DECAL","i32->",id)
    end
    if row.preexisting then return end
    for pack in pairs(row.packs) do
        call("PED::_CLEAR_PED_SPECIFIC_DAMAGE_PACK","h,u32,b->",h,pack,false)
    end
end

local function drip(p, size)
    if C.blood then
        call("GRAPHICS::_ADD_BLOOD_POOL_AT_COORDS_WITH_PARAMS",
            "v3,f32,f32,f32,b,f32,b->", p.x,p.y,p.z, size,size,0.0,true,1.0,false)
    end
end

-- The installed VI SDK exposes decal placement against an entity. Use a
-- small arc of paired tooth impressions, following its current neck basis,
-- and broader overlapping blood patches on the attacker's jaw.
local function printBlood(h,p,feeding)
    if not C.blood or not C.marks or not exists(h) then return end
    local row=stains[h]
    if not row then return end
    local key=if feeding then "mouthPrint" else "neckPrint"
    if row[key] then return end
    local i=call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME","h,u32->i32",h,vise.joaat(if feeding then "FB_Jaw" else "SKEL_Neck0"))
    if not i or i<0 then return end
    local x,y,k=call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE","h,i32->v3",h,i)
    if not k or k-p.z<0.12 or k-p.z>1.25 or (x-p.x)^2+(y-p.y)^2>1 then return end
    local fx,fy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
    if not fx or not fy then return end
    local nx,ny=fx,fy
    if not feeding then nx,ny=0.80*fx+0.60*fy,0.80*fy-0.60*fx end
    row.decals=row.decals or {}
    -- The signed 32-bit form of the engine blood decal hash 0xCA1D58F8.
    call("GRAPHICS::_REQUEST_SCRIPTED_DECAL_TEXTURES","i32->",-904046344)
    local attached=0
    local function dot(side,down,w,height)
        if failed["GRAPHICS::ADD_DECAL"] then return end
        local d=if feeding then 0.087 else 0.067
        local id=call("GRAPHICS::ADD_DECAL","i32,v3,h,v3,f32,f32,f32,f32,f32,f32,f32,f32,b,b,b,b->i32",
            -904046344,x+d*nx+side*ny,y+d*ny-side*nx,k-down,h,-nx,-ny,0.0,
            0.0,w,height,0.31,0.008,0.012,0.97,45.0,false,true,false,false)
        if type(id)=="number" and id>0 then
            table.insert(row.decals,id)
            attached+=1
        end
    end
    if feeding then
        dot(0,0.014,0.087,0.05)
        dot(0.019,0.040,0.043,0.056)
        dot(-0.028,0.031,0.035,0.042)
    else
        for j=-2,2 do
            local radius=if math.abs(j)==2 then 0.013 else 0.009
            local arc=0.019-0.0026*j*j
            dot(j*0.012,-arc,radius,0.015)
            dot(j*0.012,arc,radius,0.011)
        end
    end
    row[key]=attached>0
    return attached
end

local function bloodHit(src,h,z,from,p)
    if not C.blood then return end
    stain(src, FACE)
    stain(src, HANDS)
    stain(src, CHEEK)
    stain(src, CHEST_L)
    stain(src, CHEST_R)
    stain(src, 0x2222B503)
    stain(src, 0xD7D636E5)
    stain(src, 0xECDB5427)
    stain(h, FACE)
    stain(h, CHEEK)
    stain(h, CHEST_L)
    stain(h, CHEST_R)
    stain(h, 0xECDB5427)
    stain(h, 0xD7D636E5)
    local dx,dy = from.x-p.x, from.y-p.y
    local len = math.max(0.05,math.sqrt(dx*dx+dy*dy))
    dx,dy = dx/len,dy/len
    -- All wounds are game effects, independent of the menu or camera.
    printBlood(h,p,false)
    printBlood(src,from,true)
    z.stainAt=now+0.22
    z.mouth=src
    bleed(h,false)
    bleed(src,true)
    drip({x=p.x+0.18*dx,y=p.y+0.18*dy,z=p.z-0.65},0.25)
end

-- The simulation uses the game's day and minute, independent of frame rate.
-- Keep a small number of scratched civilians in the world while they incubate.

local exposedCount, gameMinute, lastClock, checkClock = 0,0,nil,0
local function advanceClock()
    if now<checkClock then return end
    checkClock=now+0.45
    local d=call("CLOCK::GET_CLOCK_DAY_OF_MONTH","->i32")
    local h=call("CLOCK::GET_CLOCK_HOURS","->i32")
    local m=call("CLOCK::GET_CLOCK_MINUTES","->i32")
    if not d or not h or not m or h<0 or h>23 or m<0 or m>59 then return end
    local minute=h*60+m
    if lastClock then
        local delta=minute-lastClock.minute
        if d~=lastClock.day then
            local days=d-lastClock.day
            if days<0 and lastClock.day>=28 and d<=3 then days=1 end
            if days>=1 then delta+=days*1440 end
        elseif delta < -720 then delta+=1440 end
        if delta>0 then gameMinute+=delta end
    end
    lastClock={day=d,minute=minute}
end

local function retain(h,id,row)
    if now<(row.keepUntil or 0) then return end
    row.keepUntil=now+2.5
    call("PED::_BLOCK_PED_CLEANUP_FOR_TIME","h,f32->",h,6.0)
    if pinned[h]==id and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false then
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,false)
    end
end
local function pin(h,id)
    if pinned[h] or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return end
    call("PED::_BLOCK_PED_CLEANUP_FOR_TIME","h,f32->",h,6.0)
    if call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,false)
        and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==true then
        pinned[h]=id
    end
end
local function unpin(h)
    local id=pinned[h]
    pinned[h]=nil
    if id and exists(h) and model(h)==id then
        local b=buffer.create(16)
        buffer.writestring(b,0,h,16)
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",b)
    end
end

-- Keep civilian behaviour off the infected only. Clear scenario and object
-- tasks on conversion, then intervene only if the engine starts one again.
local function stopActivity(h,z,force)
    local phone=call("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK","h,b->b",h,false)
    local scenario=call("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)
    local item=call("PED::_IS_PED_USING_HAND_ITEM","h->b",h)
    local armed=call("WEAPON::IS_PED_ARMED","h,i32->b",h,7)
    if not (force or phone or scenario or item or armed or call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)) then return end
    if not force and now<(z.nextInterrupt or 0) then return end
    z.nextInterrupt=now+0.48
    if phone or scenario or force or armed or not item then
        call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
        z.nextTask,z.target=0,nil
    end
    call("TASK::CLEAR_PED_SECONDARY_TASK","h->",h)
    if phone or item or force then
        call("TASK::_TASK_CLEAR_ITEM_INTERACTION_SECONDARY","h,b,b->h",h,true,true)
    end
    if armed then call("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,0x5595784F,true,0,false,false,0) end
    if force or phone or scenario then call("TASK::TASK_STAND_STILL","h,i32->",h,500) end
end

-- VISE 1.2.2 PedConfigFlag values. Save each actor's original bits once.
local Bite:any={following={},arm=1.08}
local Pack: any = {hero={}, nextMove=0, pending=0, regions={},history={},batch={},patrols={},alerts={},policeCooldown={}}
local Nation:any={fatal=0}
local City:any={units={}}
local Swim:any={boats={}}
local Air:any={model="0x6C0088BE0B1440A1"}

-- Release all the stale task timers together, including any parked-car target
-- that used to make prowl return without assigning a new movement task.
function Pack.resume(z)
    if not z then return end
    z.boat,z.waterCheck,z.waterAim,z.waterSide=nil,nil,nil,nil
    z.vehicle,z.roam,z.target,z.charge,z.approachX,z.approachY=nil,nil,nil,nil,nil,nil
    z.nextTask,z.runUntil,z.lookCar,z.progress,z.think=0,0,0,nil,0
    z.walkCheck=nil
end

-- Movement is serviced by the frequent health/position pass too, so a
-- queue of other hunters feeding or smashing windows cannot stop the pack.
function Pack.walk(h,z,blocked)
    if z.swimming or z.paused or z.held or meals[h] or attacks[h] or rams[h] then return end
    local p=z.pos
    z.route=(z.route or 0)+1
    local angle=z.phaseOffset+2.399963*z.route
    local sent=false
    -- Keep the requested circle entirely ahead of the walker. The old
    -- radius included the start, so even a fresh task could stand still.
    if not failed["TASK::TASK_WANDER_IN_AREA"] then
        local buf=buffer.create(64)
        if call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",
            p.x+math.cos(angle)*9,p.y+math.sin(angle)*9,p.z,true,buf,0) then
            local x,y,height=buffer.readf32(buf,0),buffer.readf32(buf,4),buffer.readf32(buf,8)
            local d=(x-p.x)^2+(y-p.y)^2
            if d>=2.5^2 and d<=14^2 and math.abs(height-p.z)<3.2 then
                local radius=math.min(3,math.sqrt(d)*0.4)
                sent=call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,x,y,height,radius,0.0,0.0,false)
                -- Repeatedly stuck on a walkable surface: take a short
                -- collision-aware step toward the new path, never warp.
                if blocked and (z.stalls or 0)>=2 and math.abs(height-p.z)<1.35 and walking(h) then
                    local dx,dy=x-p.x,y-p.y
                    local k=1.9/math.sqrt(d)
                    call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,math.deg(math.atan2(-dx,dy)))
                    call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,dx*k,dy*k,0)
                    z.strideUntil=now+0.85
                end
            end
        end
    end
    if not sent then
        call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,math.deg(angle)%360,0)
    end
    z.nextTask=now+3.5+math.sin(angle)*0.5
    z.walkCheck=z.walkCheck or {pos=p,at=now+1.45}
    z.roam={pos=p}
end

function Pack.checkWalk(h,z)
    if z.phase~="hunt" or z.held or z.swimming or z.paused
        or rams[h] or meals[h] or attacks[h] then
        z.walkCheck=nil
        return
    end
    local w=z.walkCheck
    if not w then
        z.walkCheck={pos=z.pos,at=now+1.45}
        if not z.target and not z.roam and not z.vehicle and now>=z.nextTask then Pack.walk(h,z,false) end
        return
    end
    if now<w.at then return end
    if dist2(z.pos,w.pos)>0.5^2 then
        z.stalls=0
        w.pos,w.at=z.pos,now+1.45
        return
    end
    if w.queued then return end
    w.queued=true
    local q=Pack.routes or {index=1}
    Pack.routes=q
    table.insert(q,{h=h,z=z,w=w})
end

function Pack.routeWaiting()
    local q=Pack.routes
    if not q then return end
    local sent=0
    -- Copy the tail occasionally so this first-in first-out queue also
    -- stays bounded when the game is continuously streaming new streets.
    if q.index>160 then
        local fresh={index=1}
        for i=q.index,#q do table.insert(fresh,q[i]) end
        q,Pack.routes=fresh,fresh
    end
    for _=1,6 do
        local job=q[q.index]
        if not job then
            Pack.routes=nil
            break
        end
        q.index+=1
        local h,z,w=job.h,job.z,job.w
        w.queued=nil
        if cases[h]~=z or z.walkCheck~=w or z.phase~="hunt" or z.paused or z.away or z.missing
            or z.swimming or z.held or rams[h] or meals[h] or attacks[h]
            or not exists(h) or model(h)~=z.id or not walking(h) then continue end
        local p=pos(h)
        if not p or dist2(origin,p)>150^2 then continue end
        if dist2(p,w.pos)>0.5^2 then
            z.stalls=0
            w.pos,w.at=p,now+1.45
            continue
        end
        z.pos=p
        z.stalls=math.min(5,(z.stalls or 0)+1)
        Bite.following[h]=nil
        -- Walking paths can terminate at a beach. Try one short approach
        -- toward the visible hull before giving up on this entry point.
        local boat=z.boat and Swim.boats[z.boat]
        if boat and not w.direct and exists(z.boat) and model(z.boat)==boat.id
            and math.abs(boat.p.z-p.z)<3.0 and dist2(boat.p,p)<46^2
            and call("ENTITY::IS_ENTITY_IN_WATER","h->b",z.boat) then
            local side=z.waterSide or 1
            if call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",
                h,z.boat,side*2.1,-0.9,0,2.6,1800,0) then
                w.direct,w.pos,w.at=true,p,now+1.7
                z.nextTask=now+1.85
                sent+=1
                if sent>=4 then break end
                continue
            end
        end
        if z.target then z.skip,z.skipUntil=z.target,now+1.45 end
        if z.vehicle then z.carAfter=now+2.4 end
        if z.boat then z.avoidBoat,z.avoidUntil=z.boat,now+3 end
        call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
        Pack.resume(z)
        Pack.walk(h,z,true)
        z.detourUntil=if z.skip or z.carAfter or z.avoidBoat then now+0.55 else nil
        Pack.redirects=(Pack.redirects or 0)+1
        if Pack.redirects==1 or Pack.redirects%100==0 then
            vise.log("Night Fever VI | stationary hunters rerouted "..Pack.redirects)
        end
        sent+=1
        if sent>=4 then break end
    end
end

-- VISE stops an entire callback if its instruction budget is exhausted.
-- Each subsystem owns a rotating queue. A new scan does not restart it.
function Pack.slice(name,limit,rebuild)
    local q=Pack.batch[name]
    if not q or q.index>#q then
        if not rebuild then return {} end
        q={index=1}
        for h,z in pairs(cases) do
            if name=="guard" or (not z.away and not z.missing and not z.paused) then table.insert(q,h) end
        end
        Pack.batch[name]=q
    end
    local result={}
    for _=1,limit do
        local h=q[q.index]
        if not h then break end
        q.index+=1
        if cases[h] then result[h]=cases[h] end
    end
    return result
end
local function configure(h,row,npc)
    if now<(row.checkFlags or 0) then return end
    row.checkFlags=now+(if row.wet then 0.28 else 1.0)
    row.flags=row.flags or {}
    local function flag(id,want)
        local current=call("PED::GET_PED_CONFIG_FLAG","h,i32->b",h,id)
        if current==nil then return end
        if row.flags[id]==nil then row.flags[id]=current end
        if current~=want then call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,id,want) end
    end
    flag(211,false) -- DrownsInWater
    if npc then
        flag(540,true) -- InfiniteStamina
        if C.headshots then flag(209,false) end -- NoCriticalHits
    end
end
-- Flag 211 is the main protection. Only extend the breath timer if the
-- game gives us a valid original duration we can put back on exit.
function Swim.restore(h,row)
    if row.breathLimit then
        call("PED::SET_PED_MAX_TIME_UNDERWATER","h,f32->",h,row.breathLimit)
    end
    row.wet,row.breathLimit,row.airCheck=nil,nil,nil
end

function Swim.protect(h,row,wet)
    if not wet then
        if row.wet then Swim.restore(h,row) end
        return
    end
    if not row.wet then
        row.wet,row.checkFlags=true,0
        configure(h,row,h~=player)
    end
    if now<(row.airCheck or 0) then return end
    row.airCheck=now+0.75
    local left=call("PED::_GET_PED_UNDERWATER_BREATH_REMAINING","h->f32",h)
    if not left or not (left>=0 and left<3600) or (row.breathLimit and left>45) then return end
    local used=call("PED::_GET_PED_UNDERWATER_BREATH_CONSUMED","h->f32",h)
    if not used or not (used>=0 and used<1e7) then return end
    local normal=row.breathLimit or (used+left)
    if normal>=1 and normal<3600 and call("PED::SET_PED_MAX_TIME_UNDERWATER","h,f32->",h,used+3600.0) then
        row.breathLimit=normal
    end
end

local function restoreFlags(h,row)
    Swim.restore(h,row)
    for id,old in pairs(row.flags or {}) do
        call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,id,old)
    end
    row.flags,row.checkFlags=nil,nil
end
local function hp(h)
    return call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
end
local function heal(h,value,instigator)
    if value<=0 then
        -- Damage needs a real instigator. Avoid the null handle used for healing.
        return call("ENTITY::SET_ENTITY_HEALTH","h,i32,h,b,b->",h,0,instigator or h,false,false)
    end
    return call("ENTITY::SET_ENTITY_HEALTH","h,i32,u64,u64,b,b->",h,value,
        "0x0000000000000000","0x0000000000000000",false,false)
end
local function rise(h,health)
    call("PED::RESURRECT_PED","h->",h)
    heal(h,health)
    call("PED::REVIVE_INJURED_PED","h->",h)
    if (hp(h) or 0)<=0 then heal(h,health) end
end
local function headshot(h,down)
    if down and call("PED::_PED_WAS_KILLED_BY_HEADSHOT","h->b",h) then return true end
    local b=buffer.create(8)
    if not call("PED::GET_PED_LAST_DAMAGE_BONE","h,buf->b",h,b) then return false end
    local tag=buffer.readu32(b,0)
    if tag~=21030 and tag~=31086 and tag~=0x34C53E77 then return false end
    if down then
        local cause=call("PED::GET_PED_CAUSE_OF_DEATH","h->u32",h)
        if cause and cause~=0 and call("WEAPON::IS_WEAPON_A_GUN","u32->b",cause) then return true end
    end
    local shooter=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)
    if not exists(shooter) or not call("ENTITY::IS_ENTITY_A_PED","h->b",shooter) then return false end
    if not call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",shooter,b,0,false) then return false end
    local gun=buffer.readu32(b,0)
    return gun~=0 and call("WEAPON::IS_WEAPON_A_GUN","u32->b",gun)
        and (call("PED::IS_PED_SHOOTING","h->b",shooter)
            or (call("ENTITY::_GET_LAST_DAMAGE_AMOUNT_BY_TYPE","h,u32,i32->f32",h,gun,500) or 0)>0),shooter
end

local function restoreHealth(h,z)
    if z.flags and z.flags[209]~=nil then
        call("PED::SET_PED_CONFIG_FLAG","h,i32,b->",h,209,z.flags[209])
        z.flags[209]=nil
        z.checkFlags=nil
    end
    if z.oldMax then
        local health=hp(h)
        call("ENTITY::SET_ENTITY_MAX_HEALTH","h,i32->",h,z.oldMax)
        if health and health>z.oldMax then heal(h,z.oldMax) end
        z.oldMax=nil
    end
end
local function survives(h,z)
    if z.phase=="grab" then return true end
    configure(h,z,true)
    if not C.headshots then restoreHealth(h,z)
        return true
    end
    local current=hp(h)
    if not current then return true end
    local down=current<=0 or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)
    if not z.oldMax then
        local original: any=call("ENTITY::GET_ENTITY_MAX_HEALTH","h,b->i32",h,false)
        if not original or original<=0 then return true end
        z.oldMax=original
        local cap=original*10
        call("ENTITY::SET_ENTITY_MAX_HEALTH","h,i32->",h,cap)
        z.health=call("ENTITY::GET_ENTITY_MAX_HEALTH","h,b->i32",h,false) or original
        if z.health<=0 then z.health=original end
        if not down then
            heal(h,z.health)
            local measured=hp(h)
            if measured and measured>=z.health-1 then z.health=measured end
            if not Pack.loggedHealth then
                Pack.loggedHealth=true
                vise.log("Night Fever VI | first infected | base "..tostring(original).." max "..tostring(z.health)
                    .." current "..tostring(measured).." drowns "..tostring(call("PED::GET_PED_CONFIG_FLAG","h,i32->b",h,211))
                    .." critical immunity "..tostring(call("PED::GET_PED_CONFIG_FLAG","h,i32->b",h,209)))
            end
            return true
        end
    end
    if not down then z.reviveCount,z.riseAt=nil,nil end
    if down or current<z.health then
        local lethal,shooter=headshot(h,down)
        if lethal then
            if not down then
                heal(h,0,shooter)
                if (hp(h) or 0)>0 and not call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true) then
                    z.guard=0
                    return true
                end
            end
            permanent[h]={id=z.id,at=now}
            vise.log("Night Fever VI | headshot")
            return false
        end
        if down then
            if now>=(z.riseAt or 0) then
                z.reviveCount=(z.reviveCount or 0)+1
                z.riseAt,z.nextTask=now+math.min(4,0.45+z.reviveCount*0.25),0
                rise(h,z.health)
            end
        else
            heal(h,z.health)
        end
    end
    return true
end

local function alarm(threat,p)
    if not C.reactions then return end
    if #incidents>=3 then table.remove(incidents,1) end
    table.insert(incidents,{who=threat,p=p,expires=now+2.2})
    nextScan=0
end
-- Only an attacking infected NPC is a suspect. Nearby uniformed officers
-- receive a combat task. A civilian witness can also call for backup.
function Pack.reportAttack(src,victim,p)
    if not C.police or src==player or not cases[src] or cases[src].phase~="hunt" then return end
    if #Pack.alerts>=6 then table.remove(Pack.alerts,1) end
    table.insert(Pack.alerts,{suspect=src,id=cases[src].id,victim=victim,p=p,untilTime=now+21})
    Pack.nextWitness=0
end

function Pack.respond()
    if not C.police or #Pack.alerts==0 or now<(Pack.nextWitness or 0) then return end
    Pack.nextWitness=now+0.55
    for i=#Pack.alerts,1,-1 do
        local a=Pack.alerts[i]
        local z=cases[a.suspect]
        if now>a.untilTime or not z or z.id~=a.id or z.away or z.missing or not exists(a.suspect)
            or model(a.suspect)~=a.id or dist2(z.pos,origin)>115^2 then table.remove(Pack.alerts,i) end
    end
    if #Pack.alerts==0 then return end
    local a=table.remove(Pack.alerts,1)
    table.insert(Pack.alerts,a)
    local suspect=a.suspect
    local p=cases[suspect].pos
    local police=0
    for h,v in pairs(Pack.patrols) do
        if h~=suspect and not cases[h] and dist2(p,v.pos)<65^2 and exists(h) and ambient(h,v.id)
            and walking(h) and now>=(v.respondAt or 0) and sight(h,suspect,v.pos,p) then
            witnesses[h]=nil
            call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,suspect,0,16,12500,0)
            Pack.policeCooldown[h]=now+3.5
            v.respondAt=now+3.5
            if not a.responded then vise.log("Night Fever VI | officer engaged attacking zombie") end
            a.responded=true
            police+=1
            if police>=2 then break end
        end
    end
    if a.called or now<(Pack.nextPolice or 0) then return end
    local attempts=0
    for h,v in pairs(crowd) do
        if h==suspect or h==a.victim or v.wet or cases[h] or Pack.patrols[h] or dist2(v.pos,a.p)>33^2 then continue end
        attempts+=1
        if attempts>4 then break end
        if not sight(h,suspect,v.pos,p) then continue end
        local dir=now*2.399963
        local b=buffer.create(64)
        if not call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",p.x+math.cos(dir)*36,p.y+math.sin(dir)*36,p.z,true,b,0) then return end
        local place={x=buffer.readf32(b,0),y=buffer.readf32(b,4),z=buffer.readf32(b,8)+0.85}
        if not (dist2(place,p)<60^2 and dist2(place,origin)>16^2 and math.abs(place.z-p.z)<7) then return end
        local accepted=call("LAW::_REQUEST_POLICE_SPAWN_AT_COORDS","v3,v3,u32,h,i32,b->b",
            place.x,place.y,place.z,p.x,p.y,p.z,1,suspect,0,false)
        a.called=true
        Pack.nextPolice=now+(if accepted then 28 else 12)
        vise.log("Night Fever VI | witness called police | dispatch accepted "..tostring(accepted))
        if accepted then notice("Witness called police") end
        break
    end
end

local function react()
    for h,r in pairs(witnesses) do
        if now>r.untilTime or cases[h] or not exists(h) or not ambient(h,r.id) then
            witnesses[h]=nil
        elseif r.leave and now>=r.leave and walking(h) then
            if exists(r.who) then
                call("TASK::TASK_FLEE_PED","h,h,i32,u64->",h,r.who,0,"0x0000000000000000")
            end
            r.leave=nil
        end
    end
    if #incidents==0 or not C.reactions then return end
    for _,e in ipairs(incidents) do
        if now>e.expires or not exists(e.who) then continue end
        local roster={}
        for h,v in pairs(crowd) do
            local d=dist2(e.p,v.pos)
            if h~=e.who and not v.wet and not cases[h] and not Pack.patrols[h] and not City.units[h] and not witnesses[h] and d<22^2 and math.abs(e.p.z-v.pos.z)<3.5 then
                table.insert(roster,{h=h,id=v.id,d=d})
            end
        end
        table.sort(roster,function(a,b) return a.d<b.d end)
        local watched,helped=false,false
        for i,v in ipairs(roster) do
            if i>(if Pack.ob and Pack.ob.panic then 10 else 5) then break end
            local h=v.h
            if not sight(h,e.who,crowd[h].pos,e.p) then continue end
            local r={id=v.id,who=e.who,untilTime=now+6}
            witnesses[h]=r
            if Pack.ob and Pack.ob.panic then
                call("TASK::TASK_FLEE_PED","h,h,i32,u64->",h,e.who,0,"0x0000000000000000")
            elseif v.d>6^2 and not watched then
                watched,r.leave=true,now+1.65
                call("TASK::TASK_TURN_PED_TO_FACE_ENTITY","h,h,i32,f32,f32,f32->",h,e.who,1500,0.0,0.0,0.0)
            elseif v.d>5^2 and not helped then
                helped,r.leave=true,now+1.25
                call("TASK::TASK_HANDS_UP","h,i32,h,i32,i32->",h,1150,e.who,0,0)
            else
                call("TASK::TASK_FLEE_PED","h,h,i32,u64->",h,e.who,0,"0x0000000000000000")
            end
        end
    end
    incidents={}
end

-- Repeated bites accumulate damage. Every C.dismemberAfter bites the next
-- limb comes off: the game fragment system detaches the real limb when it
-- can, and hiding the bone subtree is the fallback (the GTA V ASI trick).
local LIMBS = {
    {name="SKEL_L_Forearm", tag=61163, label="left forearm", hide={"SKEL_L_Forearm","SKEL_L_Hand"}},
    {name="SKEL_R_Forearm", tag=28252, label="right forearm", hide={"SKEL_R_Forearm","SKEL_R_Hand"}},
    {name="SKEL_L_Calf", tag=63931, label="left calf", hide={"SKEL_L_Calf","SKEL_L_Foot"}},
    {name="SKEL_R_Calf", tag=36864, label="right calf", hide={"SKEL_R_Calf","SKEL_R_Foot"}},
    {name="SKEL_L_UpperArm", tag=45509, label="left upper arm", hide={"SKEL_L_UpperArm","SKEL_L_Forearm","SKEL_L_Hand"}},
    {name="SKEL_R_UpperArm", tag=40269, label="right upper arm", hide={"SKEL_R_UpperArm","SKEL_R_Forearm","SKEL_R_Hand"}},
    {name="SKEL_L_Thigh", tag=58271, label="left thigh", hide={"SKEL_L_Thigh","SKEL_L_Calf","SKEL_L_Foot"}},
    {name="SKEL_R_Thigh", tag=51826, label="right thigh", hide={"SKEL_R_Thigh","SKEL_R_Calf","SKEL_R_Foot"}},
}
local LIMB_BY_NAME = {}
for _, limb in ipairs(LIMBS) do LIMB_BY_NAME[limb.name] = limb end
-- End bones that only appear inside hide subtrees still need their tags.
for name, tag in pairs({SKEL_L_Hand=18905, SKEL_R_Hand=57005, SKEL_L_Foot=14201, SKEL_R_Foot=52301}) do
    LIMB_BY_NAME[name] = {name=name, tag=tag}
end

local function boneIndexOf(h, limb)
    local idx
    local okJ, hash = pcall(vise.joaat, limb.name)
    if okJ and hash then
        idx = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", h, hash)
        if type(idx) == "number" and idx >= 0 then return idx end
    end
    return nil
end

local function severLimb(h, z, from, p, mine)
    z.severed = z.severed or {}
    local limb = nil
    for _, entry in ipairs(LIMBS) do
        if not z.severed[entry.name] then
            limb = entry
            break
        end
    end
    if not limb then return false end
    local idx = boneIndexOf(h, limb)
    if not idx then return false end
    z.severed[limb.name] = "pending"
    call("ENTITY::_BREAK_ENTITY_FRAGMENT_AT_BONE", "h,i32,b->", h, idx, true)
    table.insert(pendingSever, {h=h, actor=z, count=z.biteCount, idx=idx, limb=limb, at=now+0.55})
    local x, y, k = call("PED::GET_PED_BONE_COORDS", "h,i32,v3->v3", h, limb.tag, 0.0, 0.0, 0.0)
    if type(x) ~= "number" or math.abs(x-p.x) > 1.2 or math.abs(y-p.y) > 1.2 or math.abs(k-p.z) > 1.8 then
        x, y, k = p.x, p.y, p.z+0.7
    end
    if C.blood then
        bleed(h,false)
        drip({x=x, y=y, z=k-0.95}, 0.55)
    end
    return true
end

local function afterBite(h, z, from, p, mine)
    if C.dismember and z.biteCount and z.biteCount >= C.dismemberAfter
        and z.biteCount % C.dismemberAfter == 0 then
        severLimb(h, z, from, p, mine)
    end
end

local function processPendingSever()
    for i = #pendingSever, 1, -1 do
        local entry = pendingSever[i]
        if now >= entry.at then
            table.remove(pendingSever, i)
            local h, z = entry.h, cases[entry.h]
            if z and z==entry.actor and exists(h) and model(h)==z.id then
                local broken = call("ENTITY::_IS_FRAGMENT_BONE_BROKEN", "h,i32->b", h, entry.idx) == true
                if not broken and bonePose and bonePose.set_scale then
                    -- Fragment detach unavailable on this ped: hide the subtree.
                    for _, name in ipairs(entry.limb.hide) do
                        local sub = LIMB_BY_NAME[name]
                        local bi = sub and boneIndexOf(h, sub)
                        if bi then
                            local ok,applied=pcall(bonePose.set_scale,h,bi,0.001,0.001,0.001,1.0)
                            if name==entry.limb.name and ok and applied then entry.hidden=true end
                        end
                    end
                    z.hideFallback = z.hideFallback or entry.hidden
                end
                local method=if broken then "break" elseif entry.hidden then "hide" else nil
                z.severed[entry.limb.name]=method
                if method then
                    severedTotal+=1
                    vise.log("Night Fever VI | "..method.." | "..entry.limb.label.." | bites "..entry.count)
                    if vise.events and vise.events.emit then
                        pcall(vise.events.emit,"nightfever.limb_severed",{bone=entry.limb.name,bites=entry.count,method=method})
                    end
                end
            end
        end
    end
end

local function release(h,z)
    if exists(h) and model(h)==z.id then
        restoreHealth(h,z)
        restoreFlags(h,z)
        if z.rate then call("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE","h->",h) end
        if z.clip then optionalNative("PED::CLEAR_PED_MOVEMENT_CLIPSET","h->",h) end
        if z.blockedByUs then call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false) end
        if pose and pose.clear then pcall(pose.clear,h) end
    end
    cleanStains(h)
    rams[h]=nil
    simpleRig[h]=nil
    if z.hideFallback and exists(h) and model(h)==z.id and bonePose and bonePose.clear_all then
        pcall(bonePose.clear_all, h)
    end
    for i = #pendingSever, 1, -1 do
        if pendingSever[i].h == h then table.remove(pendingSever, i) end
    end
    if not exposed[h] then unpin(h) end
    -- Leave an active hold in the queue for one tick so handleAttacks can
    -- release the victim even if the attacker disappeared mid-lunge.
    cases[h]=nil
end

local function finishHit(h,z)
    z.released=true
    if C.blood then
        stain(h, FACE)
        stain(h, CHEST_L)
        stain(h, CHEST_R)
        stain(h, CHEEK)
        stain(h, 0x2222B503)
        stain(h, HANDS)
    end
    if not z.fall then return end
    -- A timed physics fall releases automatically. Never kill or respawn the victim.
    local req=buffer.create(128)
    buffer.writeu32(req,0,0x4349E22B)
    buffer.writei32(req,4,1050)
    buffer.writei32(req,8,1250)
    if pose and pose.clear then pcall(pose.clear,h) end
    z.ragdollAccepted=call("PED::_REQUEST_RAGDOLL_FOR_PED","h,buf->b",h,req)
end

function Pack.dead(h)
    if call("ENTITY::IS_ENTITY_DEAD","h->b",h)==true then return true end
    -- The fatal-health and dead flags can arrive in different frames.
    -- An injured or unconscious person with positive health is still alive.
    local life=hp(h)
    return life~=nil and life<=0 and call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)==true
end

-- Look up the current seat again after revival. A wreck can roll or the
-- body can be knocked out between death and the first exit task.
function Pack.seat(h,known)
    local v=known
    if not v or not exists(v) then v=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",h,false) end
    if not exists(v) or not call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)
        or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)~=false then return end
    local id=model(v)
    if not id or call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id)~=true then return end
    for seat=-1,2 do
        if call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,seat)==h then return v,seat+1 end
    end
    return nil
end

-- A zombie can be off its feet while falling or recovering. Preserve its infection
-- and check for transport entry separately, including between ordinary AI scans.
local function preventCar(h,z)
    local seated=call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h)==true
    if not seated and (z.foundInCar or z.leaving) then
        local onFoot=call("PED::IS_PED_ON_FOOT","h->b",h)==true
        seated=not onFoot and (call("PED::IS_PED_IN_ANY_VEHICLE","h,b,b,b->b",h,false,false,false)==true
            or (z.foundInCar and Pack.seat(h,z.foundInCar)~=nil))
    end
    if seated then
        if now<(z.exitAfter or 0) then return true end
        local v,door=Pack.seat(h,z.foundInCar)
        if v and (call("ENTITY::GET_ENTITY_SPEED","h->f32",v) or 100)<2.5 then
            call("VEHICLE::SET_VEHICLE_DOOR_OPEN","h,i32,b,b->",v,door,false,false)
            if z.natural and (z.exitTries or 0)>=2 and not z.exitReset then
                -- Recover a revived occupant still running the death task.
                z.exitReset=true
                call("TASK::CLEAR_PED_SECONDARY_TASK","h->",h)
                call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
                if call("PED::IS_PED_ON_FOOT","h->b",h) then return true end
            end
        end
        z.exitTries=(z.exitTries or 0)+1
        call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
        if not z.leaving and z.natural then vise.log("Night Fever VI | revived occupant leaving vehicle") end
        z.leaving,z.exitAfter,z.nextTask=true,now+2.35,0
        return true
    elseif z.leaving or z.foundInCar then
        if call("PED::IS_PED_ON_FOOT","h->b",h)~=true then return true end
        if z.natural then vise.log("Night Fever VI | revived occupant on foot") end
        z.leaving,z.foundInCar,z.exitAfter,z.exitTries,z.exitReset=nil,nil,nil,nil,nil
        Pack.resume(z)
    elseif now<(z.exitAfter or 0) then
        return true
    end
    if call("PED::IS_PED_GETTING_INTO_A_VEHICLE","h->b",h)
        or call("PED::IS_PED_ENTERING_ANY_TRANSPORT","h->b",h) then
        call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
        call("TASK::TASK_STAND_STILL","h,i32->",h,600)
        z.exitAfter, z.nextTask=now+0.35,0
        return true
    end
    return false
end

local Wave:any={}
local Radar:any={pins={},labels={},pageCount=1}
function Wave.reset()
    Wave.issued,Wave.reserve,Wave.recruits=0,0,0
    Wave.cells,Wave.known,Wave.index={}, {},1
    Wave.nextHour,Wave.interval,Wave.nextDouble=60,nil,nil
    Wave.nextTry,Wave.nextSpread,Wave.serial,Wave.model=0,0,0,nil
    Wave.live,Wave.near,Wave.here,Wave.born=0,0,0,0
end
Wave.reset()

local function countPack()
    pack, turning = Pack.pending+Wave.reserve, 0
    local live,near,here=0,0,0
    for _, z in pairs(cases) do
        pack += 1
        if z.phase ~= "hunt" then turning += 1 end
        if z.wave then live+=1 end
        if not z.missing and origin and z.pos and dist2(origin,z.pos)<110^2 then
            near+=1
            if z.wave then here+=1 end
        end
    end
    Wave.live,Wave.near,Wave.here=live,near,here
end

local function blockEvents(h,z)
    if call("PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",h)==false then
        z.blockedByUs=call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
    end
    if z.phase~="grab" then configure(h,z,true) end
end

-- A scratch reserves one outbreak slot, but civilians continue their lives
-- until the deadline. A bite takes precedence without duplicating the victim.
local function forget(h,transfer)
    local row=exposed[h]
    if not row then return end
    exposed[h]=nil
    exposedCount-=1
    if not transfer then
        if row.wake and not row.corpse and exists(h) and model(h)==row.id and pinned[h]==row.id then
            rise(h,row.health)
        end
        unpin(h)
    end
end

local function beginScratch(h,v)
    if attacks[player] or cases[h] or exposed[h] or pack+exposedCount>=C.cap then return false end
    if not exists(h) or not ambient(h,v.id) or not walking(h) then return false end
    local p=pos(h)
    if not contact(player,origin,h,p,C.reach) or math.abs(origin.z-p.z)>0.55 then return false end
    local r=math.sqrt((p.x-origin.x)^2+(p.y-origin.y)^2)
    if r<0.01 then return false end
    local dx,dy=(p.x-origin.x)/r,(p.y-origin.y)/r
    pin(h,v.id)
    witnesses[h]=nil
    call("TASK::TASK_STAND_STILL","h,i32->",h,580)
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",player,math.deg(math.atan2(-dx,dy)))
    attacks[player]={target=h,start=now,at=now+0.255,scratch=true,id=v.id,dx=dx,dy=dy,last=now,from=origin}
    ready=now+0.89
    return true
end
local function settleScratch(a)
    local h=a.target
    if not exists(h) or cases[h] or exposed[h] or not ambient(h,a.id) or not walking(h)
        or not walking(player) or dist2(origin,a.from)>1.15^2 then return false end
    local p=pos(h)
    if not contact(player,origin,h,p,C.reach+0.2,true) or math.abs(origin.z-p.z)>0.56 then return false end
    local dx,dy=a.dx,a.dy
    local dt=math.clamp(now-a.last,0,0.08)
    a.last=now
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",player,math.deg(math.atan2(-dx,dy)))
    local vx,vy=origin.x+0.76*dx-p.x,origin.y+0.76*dy-p.y
    local d=math.sqrt(vx*vx+vy*vy)
    if d>0.045 then
        local s=math.min(1/math.max(dt,0.035),3.2/d)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,s*vx,s*vy,0)
    end
    return d<0.33 and dist2(p,origin)<=1.12^2
end
local function landScratch(a)
    local h=a.target
    if not exists(h) or cases[h] or exposed[h] or pack+exposedCount>=C.cap
        or not ambient(h,a.id) or not walking(h) or not walking(player) then return end
    local p=pos(h)
    if not contact(player,origin,h,p,1.12,true) then return end
    advanceClock()
    if not lastClock then notice("Game clock unavailable.",true)
        return
    end
    local delay=if C.fastScratch then math.random(5,60) else math.random(120,240)
    pin(h,a.id)
    exposed[h]={id=a.id,deadline=gameMinute+delay,pos=p}
    exposedCount+=1
    stain(h,CHEST_R)
    drip({x=p.x,y=p.y,z=p.z-0.66},0.08)
    call("TASK::TASK_FLEE_PED","h,h,i32,u64->",h,player,0,"0x0000000000000000")
    witnesses[h]={id=a.id,untilTime=now+5}
    alarm(player,p)
    notice(string.format("Scratched. Turn in %d game minutes.",delay),true)
    vise.log("Night Fever VI | scratch | delay minutes "..delay)
end

local function incubate()
    if exposedCount==0 then return end
    advanceClock()
    local q=Pack.bodyBatch
    if not q or q.index>#q then
        q={index=1}
        for h in pairs(exposed) do table.insert(q,h) end
        Pack.bodyBatch=q
    end
    for _=1,10 do
        local h=q[q.index]
        if not h then break end
        q.index+=1
        local row=exposed[h]
        if not row then continue end
        if not exists(h) then
            -- Restore a confirmed, unloaded death through the same queue
            -- as a missing hunter. Never replace a still-seated actor.
            if row.corpse and row.pos and C.riseDead and now>=row.wake+2.5 and (not row.car or not exists(row.car)) then
                forget(h,true)
                serial+=1
                cases[h]={id=row.id,phase="hunt",pos=row.pos,hit=row.wake,released=true,
                    phaseOffset=serial*1.17,nextTask=0,nextBite=0,biteCount=0,severed={},
                    missing=now-2.5,paused=true,natural=true}
            end
            continue
        end
        if model(h)~=row.id or h==player or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
            or (not pinned[h] and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false) then
            forget(h,false)
            cleanStains(h)
        elseif Pack.dead(h) and headshot(h,true) then
            if not row.corpse and not row.counted then Pack.noteDeath() end
            permanent[h]={id=row.id,at=now}
            forget(h,false)
        elseif row.wake then
            if row.corpse and not C.riseDead and not row.raised then
                forget(h,false)
                continue
            end
            retain(h,row.id,row)
            if row.corpse then row.pos=pos(h) or row.pos end
            if now<row.wake then continue end
            if not row.raised then
                row.raised=true
                rise(h,row.health)
                row.wake=now+0.45
                continue
            end
            local p=pos(h)
            if not p or not ambient(h,row.id) then
                if p and (Pack.dead(h) or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true))
                    and call("PED::IS_PED_HUMAN","h->b",h)==true then
                    row.tries=(row.tries or 0)+1
                    rise(h,row.health)
                    if row.tries==1 then vise.log("Night Fever VI | retrying civilian revival") end
                    row.wake=now+math.min(4,0.5+row.tries*0.45)
                end
                continue
            end
            forget(h,true)
            serial+=1
            local z={id=row.id,phase="turn",pos=p,hit=now,at=now+1.3,released=true,from=p,natural=row.corpse,foundInCar=row.car,counted=true,
                phaseOffset=serial*1.17,nextTask=0,nextBite=0,biteCount=0,severed={},fromScratch=not row.corpse}
            cases[h]=z
            blockEvents(h,z)
            if row.corpse then z.paused=preventCar(h,z) end
            stain(h,FACE)
            stain(h,CHEEK)
            stain(h,CHEST_L)
            alarm(h,p)
            vise.log(if row.corpse then "Night Fever VI | civilian reanimated" else "Night Fever VI | scratch victim reanimated")
        elseif C.riseDead and Pack.dead(h) then
            row.corpse,row.health,row.wake,row.pos=true,math.max(100,hp(h) or 100),now+3.4,pos(h)
            Pack.noteDeath()
            if call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h) then row.car=Pack.seat(h,nil) end
        elseif not ambient(h,row.id) then
            forget(h,false)
            cleanStains(h)
        elseif gameMinute<row.deadline then
            if C.mapBlips then row.pos=pos(h) or row.pos end
            retain(h,row.id,row)
        else
            if call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h) then
                if now>=(row.exit or 0) then
                    call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
                    row.exit=now+2
                end
                continue
            end
            row.health=math.max(hp(h) or 100,100)
            Pack.noteDeath()
            row.counted=true
            row.wake=now+2.35
            local p=pos(h)
            if p then alarm(h,p) end
            heal(h,0)
            vise.log("Night Fever VI | scratch fever expired")
        end
    end
end

local lastDraw = 0
local function joint(h,name,p)
    local i=call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME","h,u32->i32",h,vise.joaat(name))
    if not i or i<0 then return nil end
    local x,y,z=call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE","h,i32->v3",h,i)
    if not x or not y or not z then return nil end
    local q={x=x,y=y,z=z}
    if dist2(q,p)>1.6^2 or q.z<p.z+0.12 then return nil end
    return q
end
-- A small, native meat strip follows the mouth as the two bodies
-- separate. Keep the effect local to this bite and never touch world props.
local stripModel="0xBAFF145FB9690614" -- prop_am_food_bacon_01a, VI 1.0.2.1 -- vise-validate: model-hash
local pieces={}
local function retire(t)
    if t.req then
        call("VISE::_CREATE_RELEASE","u32->b",t.req)
        t.req=nil
    end
    local h=t.obj
    if h and exists(h) and string.upper(tostring(model(h)))==string.upper(stripModel) then
        call("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(h))
    end
    t.obj=nil
end
local function preparePiece(src,a,from)
    if not C.blood or not C.tear or #pieces>=4 or dist2(from,origin)>18^2 then return end
    if call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",stripModel)~=true then return end
    local req=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",stripModel,from.x,from.y,from.z-2.8,false)
    if req and req>0 then table.insert(pieces,{src=src,a=a,req=req}) end
end
local function readyPiece(t)
    if not t.req then return t.obj~=nil end
    local status,h=call("VISE::_CREATE_RESULT","u32->i32,h",t.req)
    if status==1 then return false end
    retire(t)
    if status==2 and exists(h) and string.upper(tostring(model(h)))==string.upper(stripModel) then
        t.obj=h
        call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
        call("OBJECT::_SET_OBJECT_SCALE","h,f32->",h,0.56)
        return true
    end
    return false
end
local function pullPiece(t)
    local a,src,h=t.a,t.src,t.obj
    if not exists(h) or string.upper(tostring(model(h)))~=string.upper(stripModel) then return false end
    if not C.blood or not C.tear or attacks[src]~=a or not exists(src) or cases[a.target]~=a.actor then return false end
    if not a.landed then return true end
    local age=now-a.landedAt
    if age>0.96 then return false end
    if age<0.17 then return true end
    local from=pos(src)
    if not from then return false end
    local j=joint(src,"FB_Jaw",from) or joint(src,"SKEL_Head",from)
    if not j then return false end
    local dx,dy=a.dx,a.dy
    local pull=ramp((age-0.20)/0.26)
    local x,y,k=j.x+dx*0.091+dy*0.026,j.y+dy*0.091-dx*0.026,j.z-0.016
    if pull<1 and exists(a.target) then
        local neck=joint(a.target,"SKEL_Neck0",a.actor.pos)
        if neck then
            local w=0.63*(1-pull)
            x+=(neck.x-x)*w
            y+=(neck.y-y)*w
            k+=(neck.z-k)*w
        end
    end
    if age>=0.64 then
        if not t.drop then t.drop={x=x,y=y,z=k,at=age} end
        local dt=age-t.drop.at
        x,y,k=t.drop.x+dx*dt*0.28,t.drop.y+dy*dt*0.28,t.drop.z-0.25*dt-4.905*dt*dt
    end
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,x,y,k,true,true,false,0.0)
    call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,8+pull*55+math.max(0,age-0.64)*348,
        -15+pull*22,math.deg(math.atan2(-dx,dy))+19,2,false)
    return true
end
local function movePieces(clear)
    for i=#pieces,1,-1 do
        local t=pieces[i]
        local ok=readyPiece(t)
        if clear or (not ok and (not t.req or now-t.a.start>5)) or (ok and not pullPiece(t)) then
            retire(t)
            table.remove(pieces,i)
        end
    end
end

local pendingKey
local function reset(stop, reason)
    pendingKey=nil
    Bite.tap,Bite.stats,Bite.following=nil,{},{}
    if N.available() then
        if Pack.job then call("VISE::_CREATE_RELEASE","u32->b",Pack.job.req) end
        if Pack.ob then
            for _,r in ipairs(Pack.ob.polls or {}) do call("VISE::_CREATE_RELEASE","u32->b",r.req) end
            if Pack.ob.qz then
                for _,r in ipairs(Pack.ob.qz.polls or {}) do call("VISE::_CREATE_RELEASE","u32->b",r.req) end
            end
        end
        if stop and exists(player) and model(player)==playerModel then
            restoreFlags(player,Pack.hero)
            call("PED::_SET_STAMINA_DEPLETION_MULTIPLIER","h,f32->",player,1.0)
            call("PED::_SET_STAMINA_RECHARGE_MULTIPLIER","h,f32->",player,1.0)
            call("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE","h->",player)
        end
        for src in pairs(meals) do stopMeal(src) end
        movePieces(true)
        for h,z in pairs(cases) do release(h,z) end
        for h in pairs(pinned) do if not exposed[h] then unpin(h) end end
        for h in pairs(exposed) do forget(h,false) end
        for h in pairs(stains) do cleanStains(h) end
    end
    Pack.hero,Pack.last,Pack.job,Pack.nextMove={},nil,nil,0
    Swim.boats={}
    Wave.reset()
    Air.stop(Pack.ob)
    City.reset(Pack.ob)
    Nation.fatal=0
    Pack.ob,Pack.obStage,Pack.nextBlips=nil,nil,0
    Pack.obMil=nil
    Radar.clear()
    Pack.regions,Pack.history,Pack.pending,Pack.batch,Pack.alerts,Pack.patrols={},{},0,{},{},{}
    Pack.pulse,Pack.nextPolice,Pack.page,Pack.nextBirth,Pack.nextWitness=0,0,0,0,0
    Pack.pool,Pack.poolIndex,Pack.policeCooldown=nil,1,{}
    Pack.redirects,Pack.seatIndex,Pack.seatNext,Pack.bodyBatch,Pack.routes=0,0,0,nil,nil
    Doors.claims={}
    Pack.loggedHealth=nil
    pieces={}
    meals,feedingOn,animals,rams={},{},{},{}
    exposed,pinned,witnesses,incidents={},{},{},{}
    exposedCount,gameMinute,lastClock,checkClock=0,0,nil,0
    stains,simpleRig={},{}
    if pose and pose.clear_all then pcall(pose.clear_all) end
    if vise.audio and vise.audio.stop then
        for id in pairs(sounds) do pcall(vise.audio.stop, id) end
    end
    cases, attacks, crowd, markers, sounds = {}, {}, {}, {}, {}
    pack, turning, bites, spread, serial = 0, 0, 0, 0, 0
    severedTotal, pendingSever = 0, {}
    nextScan, nextPose, ready, nextSound, inReach = 0, 0, 0, 0, false
    if stop then player, playerModel, origin, aim, lastTimer = nil, nil, nil, nil, nil end
    if reason then
        vise.log("Night Fever VI | " .. reason)
        if N.available() then notice(reason, true) end
    end
end

-- Use a wider forward arc at arm's length. A locked hold doesn't require
-- either character to keep facing exactly forward as the animation plays.
function Bite.reachable(src,from,h,p)
    if not from or not p or math.abs(from.z-p.z)>0.55 then return false end
    if src==player and not facing(from,p,if dist2(from,p)<=1.15^2 then -0.18 else 0.02) then return false end
    return contact(src,from,h,p,C.biteReach,true)
end

-- Share the closing movement. If the victim's stand task resists the pull,
-- the attacker still steps into the bite. Only change horizontal velocity on
-- foot, never place either actor at new coordinates.
function Bite.close(src,h,x,y,dt)
    local d=math.sqrt(x*x+y*y)
    local k=if d<=0.022 then 0 else math.min(2.85/d,0.48/math.clamp(dt,0.05,0.14))
    call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",src,x*k,y*k,0)
    call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,-x*k,-y*k,0)
end

local function beginBite(src,h,id,p)
    local z=cases[h]
    if attacks[player] and attacks[player].scratch and not attacks[player].done and attacks[player].target==h then return false end
    if rams[src] or rams[h] or meals[h] or feedingOn[h] or meals[src] or attacks[src] or attacks[h] or (z and (z.held or z.phase=="grab" or z.paused)) then return false end
    if not z and not exposed[h] and pack+exposedCount>=C.cap then return false end
    local from=if src==player then origin else pos(src)
    if not Bite.reachable(src,from,h,p) or not walking(src) then return false end
    local r=math.sqrt((p.x-from.x)^2+(p.y-from.y)^2)
    if r<0.01 or (src~=player and r>Bite.arm) then return false end
    if not exists(h) or not ambient(h,id) or not walking(h) then return false end
    if C.blood then call("GRAPHICS::_REQUEST_SCRIPTED_DECAL_TEXTURES","i32->",-904046344) end
    local rebite=z~=nil
    if not z then
        serial+=1
        z={phase="grab",source=src,id=id,pos=p,phaseOffset=serial*1.17,
            nextTask=0,nextBite=0,biteCount=0,severed={}}
        pin(h,id)
        cases[h]=z
        pack+=1
        turning+=1
        blockEvents(h,z)
    end
    local a={start=now,target=h,at=now+C.impact,rebite=rebite,actor=z,closest=r,
        dx=(p.x-from.x)/r,dy=(p.y-from.y)/r,startPos=from,lock=now+C.impact+0.70}
    if src~=player then a.at=now+0.29 end
    -- Acquisition just verified the unobstructed path. That permits the
    -- approach only. Actual contact still needs to be in arm's reach.
    a.clearFrom,a.clearTo=from,p
    if r<=Bite.arm then a.secured=now end
    attacks[src]=a
    preparePiece(src,a,from)
    z.held,z.atGrab=src,a.at
    witnesses[h]=nil
    stopActivity(h,z,true)
    local dir=math.deg(math.atan2(from.x-p.x,p.y-from.y))
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,dir)
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,dir+180)
    call("TASK::TASK_STAND_STILL","h,i32->",h,1350)
    if src==player then
        Bite.tap=nil
        ready,inReach=now+C.recovery,false
        message,untilTime="Grabbing...",a.at
    else
        Bite.following[src]=nil
        call("TASK::TASK_STAND_STILL","h,i32->",src,1350)
        cases[src].nextBite,cases[src].nextTask=now+2.1,now+C.hold
    end
    Bite.close(src,h,a.dx*(r-0.36),a.dy*(r-0.36),0.06)
    return true
end

local function align(src,a,h,z)
    if not exists(h) or not ambient(h,z.id) then
        a.reason="target unavailable"
        return
    end
    if not walking(h) or not walking(src) then
        a.reason="off foot"
        return
    end
    local from=if src==player then origin else pos(src)
    local p=pos(h)
    if not p or not from or math.abs(p.z-from.z)>0.60 or dist2(from,a.startPos)>2.1^2
        or dist2(from,p)>(C.biteReach+0.30)^2 then
        a.reason="separated"
        return
    end
    if not sight(src,h,from,p,nil,a) then
        a.reason="visibility"
        return
    end
    a.reason="gap"
    -- Hold a fixed axis. Rotating to chase a walking target every frame
    -- can reverse both people as soon as they pass each other.
    call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY","h,h,b->",h,src,true)
    call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY","h,h,b->",src,h,true)
    local dx,dy=a.dx,a.dy
    local px,py=p.x-from.x,p.y-from.y
    local gap=math.sqrt(px*px+py*py)
    a.closest=math.min(a.closest,gap)
    -- A grab that started farther away still needs real close contact.
    if not a.secured and math.abs(p.z-from.z)<=0.55 and gap<=Bite.arm then
        a.secured=now
    end
    -- If the engine resists the initial pull, give its own walking task
    -- a few frames to move both bodies. Don't overwrite it with velocity
    -- or heading commands until contact or the short task timeout.
    if src==player and not a.secured and not a.landed then
        if not a.walkUntil and now-a.start>=0.34 and gap<=C.biteReach then
            a.walkUntil=now+0.42
            a.stepped=true
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,h,420,0.43,3.2)
        end
        if a.walkUntil and now<a.walkUntil then
            a.last,z.pos=now,p
            return from,p,false
        end
    end
    local dir=math.deg(math.atan2(-dx,dy))
    local dt=math.clamp(now-(a.last or a.start),0,0.14)
    local pull=if a.landed then ramp((now-a.landedAt-0.23)/0.29) else 0
    if pull<0.85 then
        call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,dir)
        call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,dir+164)
    end
    local spacing,lateral=0.315,0.0
    local touch=a.secured~=nil
    if touch and not a.landed and gap>a.closest+0.10 then
        a.at,z.atGrab=now,now
    end
    if now>=a.at-0.27 then
        a.separation,a.surface=nil,nil
        local jaw=joint(src,"FB_Jaw",from) or joint(src,"SKEL_Head",from)
        local throat=joint(h,"SKEL_Neck0",p) or joint(h,"SKEL_Head",p)
        if jaw and throat then
            local tip={x=jaw.x+0.085*dx,y=jaw.y+0.085*dy,z=jaw.z+0.014}
            local height=tip.z-throat.z
            if not a.landed then a.bend=math.clamp((a.bend or 0)+dt*290*height,-24,26) end
            local along=(throat.x-tip.x)*dx+(throat.y-tip.y)*dy
            local side=(throat.x-tip.x)*dy-(throat.y-tip.y)*dx
            local up=height-math.clamp(height,-0.125,0.07)
            a.separation=math.sqrt(dist2(tip,throat))
            a.surface=math.sqrt(along^2+math.max(0,math.abs(side)-0.055)^2+up^2)
            spacing=math.clamp(px*dx+py*dy-along+0.052,0.22,0.45)
            lateral=math.clamp(px*dy-py*dx-side-0.052,-0.165,0.165)
            touch=touch or (a.surface<=0.18 and a.separation<=0.28 and gap<=0.68)
        end
        -- Resolve a moving grab on the close pass. At a sprint the pair may
        -- have crossed the original axis before the jaw animation peaks.
        local forward=px*dx+py*dy
        local level=math.abs(p.z-from.z)<=0.55
        local close=level and gap<=Bite.arm
        if not a.landed and close and now<a.at and (forward<=0.12 or gap>a.closest+0.08
            or math.abs(px*dy-py*dx)>0.28 or now-a.start>=0.36) then
            a.at=now
            z.atGrab=now
        end
        touch=touch or close
    end
    -- Physical pull into the clinch only. Leave position and gravity to
    -- the engine as soon as the bite lands, including during recoil.
    if not a.landed and (gap<=1.34 or not a.secured) then
        if touch and now>=a.at then
            Bite.close(src,h,0,0,dt)
            if a.stepped then
                call("TASK::TASK_STAND_STILL","h,i32->",h,720)
                if src~=player then call("TASK::TASK_STAND_STILL","h,i32->",src,720) end
            end
        else
            -- If stand-still tasks absorb the pull, ask the engine to close
            -- the remaining distance during this same grab. Never warp.
            if not a.stepped and now-a.start>=0.18 and gap>0.94 then
                a.stepped=true
                call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,src,480,0.35,2.6)
                if src~=player then
                    call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,h,480,0.35,2.6)
                end
            end
            Bite.close(src,h,px-dx*spacing-dy*lateral,py-dy*spacing+dx*lateral,dt)
        end
    end
    a.last=now
    z.pos=p
    return from,p,touch
end
local function takeBite(src,a,h,z,from,p)
    local mine=src==player
    a.landed=true
    a.landedAt=now
    a.lock=now+0.62
    z.biteCount+=1
    z.lastBite=now
    if not a.rebite then
        forget(h,true)
        z.phase,z.at,z.hit,z.mine,z.fall="turn",now+C.turn,now,mine,C.collapse
        z.site=p
        z.from=from
        z.guard=0
        survives(h,z)
        if not mine then spread+=1 end
    end
    bloodHit(src,h,z,from,p)
    afterBite(h,z,from,p,mine)
    alarm(src,p)
    Pack.reportAttack(src,h,p)
    if mine then
        bites+=1
        call("PED::CHANGE_PED_STAMINA","h,f32->",player,28.0)
        message,untilTime="Bite "..z.biteCount.." landed",now+1.5
    end
    sound("bite_nZ"..tostring(1+(bites+spread-1)%3),p,mine)
end

-- Ground attacks are separate from the standing bite. A tackled person
-- is reserved until the first feeding contact. Animals never enter cases.
stopMeal=function(src)
    local m=meals[src]
    if not m then return end
    local h,z=m.target,cases[src]
    if exists(src) and model(src)==m.ownerId and m.crouch then
        call("TASK::TASK_SET_CROUCH_MOVEMENT","h,i32,b->",src,0,false)
    end
    if m.mine then
        ready=now+0.24
        pendingKey=nil
    elseif z and z==m.owner then
        Pack.resume(z)
        z.nextBite=now+0.16
        z.tackleAfter=now+2.1
    end
    if not m.animal and cases[h]==m.actor then
        m.actor.held=nil
        if not m.landed then release(h,m.actor) end
    elseif m.animal then
        cleanStains(h)
    end
    feedingOn[h],meals[src]=nil,nil
end
local function startMeal(src,h,v,drag)
    local z=cases[src]
    local mine=src==player
    if (mine and not drag) or (not mine and (not z or z.phase~="hunt")) then return false end
    if meals[src] or feedingOn[h] or cases[h] or attacks[src] or not exists(h)
        or h==player or model(h)~=v.id or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
        or not walking(h) or not walking(src) or not contact(src,if mine then origin else z.pos,h,v.pos,if drag then 1.55 else 1.37,drag~=nil) then return false end
    local animal=v.animal==true
    if animal then
        if not C.animals or call("PED::IS_PED_HUMAN","h->b",h)~=false
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return false end
    elseif (not drag and not C.tackle) or not ambient(h,v.id) or (pack+exposedCount>=C.cap and not exposed[h])
        or (attacks[player] and attacks[player].target==h) then return false end
    local m={target=h,id=v.id,animal=animal,start=now,untilTime=now+2.93,owner=z,mine=mine,ownerId=if mine then playerModel else z.id,
        nextChew=now+0.79,chews=0,rebite=false}
    local req=buffer.create(128)
    buffer.writeu32(req,0,0x4349E22B)
    buffer.writei32(req,4,3100)
    buffer.writei32(req,8,3400)
    if not call("PED::_REQUEST_RAGDOLL_FOR_PED","h,buf->b",h,req) and not animal then
        if z then z.tackleAfter=now+2 end
        return false
    end
    if drag then
        -- The engine has already placed the occupant outside the door.
        -- A short outward pull on the falling body leaves collision enabled.
        local from=pos(src)
        if from then
            local dx,dy=from.x-v.pos.x,from.y-v.pos.y
            local d=math.max(0.01,math.sqrt(dx*dx+dy*dy))
            local power=math.clamp((d-0.48)*2.4,0,2.2)
            call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,dx/d*power-drag.tx*0.42,dy/d*power-drag.ty*0.42,-0.32)
        end
    end
    if not animal then
        serial+=1
        local victim={id=v.id,phase="grab",pos=v.pos,held=src,atGrab=now+0.15,source=src,
            phaseOffset=serial*1.17,biteCount=0,severed={},nextTask=0,nextBite=0,paused=true}
        m.actor=victim
        pin(h,v.id)
        cases[h]=victim
        pack+=1
        turning+=1
        blockEvents(h,victim)
        call("PED::_BLOCK_PED_GETUP_FOR_TIME","h,i32->",h,3050)
    end
    meals[src],feedingOn[h],witnesses[h]=m,src,nil
    if mine then
        ready=m.untilTime
        pendingKey=nil
    else
        z.runUntil,z.nextTask,z.nextBite=0,m.untilTime,m.untilTime
        call("TASK::TASK_STAND_STILL","h,i32->",src,3000)
    end
    alarm(src,v.pos)
    return true
end
local function chew(src,m,from,p)
    local h=m.target
    m.chews+=1
    m.nextChew=now+0.73
    if not m.animal and not m.landed then
        takeBite(src,m,h,m.actor,from,p)
        m.actor.fall,m.actor.released=false,true
    else
        if m.animal and not m.landed then
            m.landed=true
            local life=hp(h)
            if life and life>0 and call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)==false then
                call("PED::APPLY_DAMAGE_TO_PED","h,i32,i32,h,b,u32->",h,life+1,0,src,false,0)
            end
            vise.log("Night Fever VI | animal feeding")
        elseif not m.animal then
            m.actor.biteCount+=1
            m.actor.lastBite=now
            afterBite(h,m.actor,from,p,false)
        end
        sound("bite_nZ"..tostring(1+m.chews%3),p,false)
        stain(src,FACE)
        stain(src,CHEEK)
        stain(src,HANDS)
        printBlood(src,from,true)
        if not m.animal then stain(h,CHEST_L) end
    end
    if m.animal or m.chews>1 then bleed(src,true) end
    drip({x=p.x,y=p.y,z=p.z-0.12},0.23+0.07*m.chews)
end
local function feedGround()
    for src,m in pairs(meals) do
        local h=m.target
        if now>=m.untilTime or (m.mine and src~=player) or (not m.mine and (cases[src]~=m.owner or m.owner.paused)) or not exists(src)
            or model(src)~=m.ownerId or not walking(src) or (not m.mine and not ambient(src,m.ownerId))
            or not exists(h) or model(h)~=m.id or (not m.animal and cases[h]~=m.actor)
            or (m.animal and (not C.animals or call("PED::IS_PED_HUMAN","h->b",h)~=false
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false)) then
            stopMeal(src)
            continue
        end
        local from,p=pos(src),pos(h)
        if not from or not p or dist2(from,p)>2.2^2 or math.abs(from.z-p.z)>1.55
            or (not m.animal and not ambient(h,m.id)) then
            stopMeal(src)
            continue
        end
        local down=call("PED::IS_PED_RAGDOLL","h->b",h) or call("ENTITY::IS_ENTITY_DEAD","h->b",h)
        if not down and not m.animal and now-m.start>0.57 then
            stopMeal(src)
            continue
        end
        local breast=if m.animal then p else joint(h,"SKEL_Spine3",p) or p
        local dx,dy=breast.x-from.x,breast.y-from.y
        local d=math.sqrt(dx*dx+dy*dy)
        if now>=(m.alignAt or 0) then
            m.alignAt=now+0.15
            if d>0.04 then
                call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(-dx,dy)))
            end
            if not m.mine and d>0.84 and not m.crouch and now>=(m.step or 0) then
                call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,h,650,0.51,2.30)
                m.step=now+0.55
            elseif d<=(if m.mine then 1.02 else 0.84) and not m.crouch and now-m.start>0.24 then
                if not m.mine then call("TASK::TASK_STAND_STILL","h,i32->",src,2550) end
                m.crouch=call("TASK::TASK_SET_CROUCH_MOVEMENT","h,i32,b->",src,1,true)
            end
        end
        if now>=m.nextChew and d<=(if m.mine then 1.04 else 0.91) and (m.animal or down)
            and ((m.animal and m.landed) or sight(src,h,from,p)) then
            chew(src,m,from,p)
        end
    end
end

local function endHold(src,a)
    local h,z=a.target,a.actor
    local actor=if src==player then "player" else "NPC"
    Bite.stats=Bite.stats or {}
    local stats=Bite.stats[actor] or {attempts=0,hits=0}
    Bite.stats[actor]=stats
    stats.attempts+=1
    if a.landed then stats.hits+=1 end
    if stats.attempts<=3 or stats.attempts%10==0 or (not a.landed and stats.attempts<=10) then
        local detail=if a.landed then "" else string.format(" | %s | closest %.2f m",a.reason or "interrupted",a.closest)
        vise.log("Night Fever VI | "..actor.." standing bites landed "..stats.hits.."/"..stats.attempts..detail)
    end
    if cases[src] then
        Pack.resume(cases[src])
        cases[src].nextBite=now+(if a.landed then 0.40 else 0.15)
    end
    if cases[h]~=z then return end
    z.held=nil
    if not a.landed then
        if not a.rebite then release(h,z) end
        if src==player then ready=now end
        return
    end
    if not exists(h) or not ambient(h,z.id) or not walking(h) then return end
    if z.phase=="turn" and z.fall and not z.released then
        finishHit(h,z)
    elseif z.phase=="turn" and not z.fall and exists(src) then
        local p,from=pos(h),pos(src)
        if not p or not from then return end
        z.stepOrigin,z.stepTime=p,now
        call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,math.deg(math.atan2(from.x-p.x,p.y-from.y)))
        call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",
            h,src,0.38*math.sin(z.phaseOffset),4.1,0.0,1.0,2400,0)
    else
        z.nextTask=0
    end
end
local function handleAttacks()
    for src,a in pairs(attacks) do
        if a.scratch then
            if not a.done then
                local touch=settleScratch(a)
                if now>=a.at and (touch or now>=a.at+0.21) then
                    a.done=true
                    if touch then landScratch(a) end
                    if not exposed[a.target] and not cases[a.target] then
                        unpin(a.target)
                        ready=now
                        attacks[src]=nil
                    end
                end
            end
            if now-a.start>0.84 then attacks[src]=nil end
        elseif not a.done then
            local h,z=a.target,a.actor
            local valid=cases[h]==z and (src==player or
                (cases[src] and cases[src].phase=="hunt" and exists(src) and ambient(src,cases[src].id)))
            local from,p,touch
            if valid then from,p,touch=align(src,a,h,z) end
            if valid and not a.landed then
                if from and now>=a.at and touch then
                    takeBite(src,a,h,z,from,p)
                elseif not from and a.secured and a.last and (a.reason=="off foot" or a.reason=="visibility")
                    and exists(h) and ambient(h,z.id) then
                    -- The collision or a shoulder crossing the ray after
                    -- confirmed contact cannot undo that bite. Recheck that
                    -- both actors are loaded, without pulling on a ragdoll.
                    local here,there=pos(src),pos(h)
                    if here and there and dist2(here,there)<=1.35^2
                        and (a.reason=="visibility" or call("PED::IS_PED_RAGDOLL","h->b",h))
                        and call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",src)
                        and call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",src)
                        and call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",h)
                        and call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",h) then
                        takeBite(src,a,h,z,here,there)
                    end
                end
            end
            if from and a.landed and not a.ripped and now-a.landedAt>=0.33 then
                a.ripped=true
                stain(h,CHEST_L)
                stain(h,FACE)
                stain(src,CHEEK)
                drip({x=p.x-a.dx*0.17,y=p.y-a.dy*0.17,z=p.z-0.69},0.41)
            end
            if from then a.lostAt=nil elseif not a.lostAt then a.lostAt=now end
            local lost=a.lostAt and now-a.lostAt>=0.32
            if not valid or lost or (not a.landed and now>=a.at+0.59) or now>=a.lock then
                a.done=true
                endHold(src,a)
                if not a.landed then attacks[src]=nil end
            end
        end
        if now-a.start>=C.hold then attacks[src]=nil end
    end
end

-- Keep a separate population for each outbreak. Distant infections are
-- simulated from local population samples, without touching unloaded actors.
function Pack.depart(last)
    if dist2(last,origin)<150^2 then return end
    local homes={}
    for _,z in pairs(cases) do
        if z.phase~="grab" and not z.swimming and dist2(last,z.pos)<125^2 then table.insert(homes,z) end
    end
    if #homes==0 then return end
    local area
    for _,v in ipairs(Pack.regions) do
        if dist2(v.pos,last)<130^2 then
            area=v
            break
        end
    end
    if not area then
        area={pos=last,records={},stock={},created=0,nextWave=now+4}
        table.insert(Pack.regions,area)
    end
    for _,z in ipairs(homes) do z.area=area end
    area.nextWave=now+4
    area.stock={}
    for h,v in pairs(Pack.history) do
        if not cases[h] and not exposed[h] and not permanent[h] and not Pack.patrols[h] and now-v.seen<12
            and dist2(last,v.pos)<95^2 and #area.stock<C.remoteGrowth then
            table.insert(area.stock,{id=v.id,pos=v.pos,h=h})
        end
    end
    -- After the sampled bystanders, model incoming civilians using a local
    -- character model. Keep the additional population bounded per area.
    area.samples=homes
    vise.log("Night Fever VI | district saved | infected "..#homes.." | bystanders "..#area.stock)
end

function Pack.noteDeath(n)
    Nation.fatal+=n or 1
end

Nation.bounds={1,50,500,2500,10000,50000,100000,500000,1000000,5000000}
Nation.names={"Isolated incidents","Local reports","Public health watch","Emergency declarations",
    "Guard mobilization","Evacuation orders","Federal intervention","National emergency",
    "Containment crisis","Government collapse"}
Nation.military={"Local police","State police liaison","Medical logistics","Quarantine support",
    "National Guard","Evacuation checkpoints","Federal forces","Safe zone command",
    "Fallback perimeter","Isolated remnants"}
Nation.regions={"Leonida","Gulf Coast","Southeast","Mid-Atlantic","Great Lakes",
    "New England","Great Plains","Southwest","Mountain West","Pacific"}
-- Fictional relative travel weights and delays, in hours from the first case.
Nation.traffic={13,10,14,13,12,6,6,9,5,12}
Nation.delays={0,1,1.5,3,4,5,6,7,8,9}
Nation.order={98,95,89,80,66,52,38,25,12,3}
Nation.public={1,9,24,41,60,73,84,92,97,99}
Nation.feeds={
    {"Dispatch|Another welfare check at a locked apartment. Send a second unit.",
     "County desk|Two unattended deaths are awaiting review by the medical examiner."},
    {"Channel 8|A video outside a clinic shows patients lunging at staff. The source is unverified.",
     "@nightshift|Three ambulances on my block since sundown. Anyone know why?",
     "Local desk|Detectives are comparing reports of assaults near emergency rooms."},
    {"Hospital desk|Emergency departments have opened separate entrances for patients with a fever.",
     "@triageRN|Our waiting room is full. Families are asking where the transfers went."},
    {"CDC field team|Investigators are comparing admission records across county lines.",
     "County alert|A temporary cordon is in place. Schools inside it are holding students for pickup."},
    {"Emergency alert|Schools are closed. Guard units are escorting ambulances between counties.",
     "@riverroad|Buses are leaving the school gym. They ran out of wristbands an hour ago."},
    {"State radio|Evacuation lanes are open. Bring identification to staffed crossings.",
     "Channel 8|Hospitals are reviewing security footage after attacks in two locked wards."},
    {"National desk|Power cuts have interrupted dialysis services. Two hospitals are running on generators.",
     "@southbound|A crowd tipped the barriers outside the depot. My last bus never arrived."},
    {"Emergency alert|The Army has moved reception centers inland. Some shelters have stopped admitting arrivals.",
     "National desk|Interstate rail service is suspended. Families are camping outside military screening points."},
    {"Command relay|Two more perimeter units have lost contact. Civilian corridors remain unconfirmed.",
     "@coastwatch|No lights on the causeway. The last radio station is repeating yesterday's bulletin."},
    {"Relay 6|County dispatch has gone silent. Volunteers are running a radio check at the top of each hour.",
     "Field report|Downtown is empty. A handful of Guard units are still escorting families out."}
}
function Nation.num(x)
    local a=tostring(math.floor(x))
    local b=""
    while #a>3 do b=","..string.sub(a,-3)..b; a=string.sub(a,1,-4) end
    return a..b
end
function Nation.start()
    local ob={stage=-1,active=0,stab=98,awr=0,peak=0,feed=0,nextFeed=now+18,next=0,
        fired={},history={},queue={},samples={},region={},nextNews=0,first=nil,last=gameMinute,
        nextPost=0,line1="",line2="",line3="",clock="",mil="Local police",airIndex=0,
        lost=0,failed=false,regional=false,national=false,cobalt=false,collapse=false,
        sectors={},scorched=0,posts=0,deaths=Nation.fatal,travel=0}
    Pack.ob=ob
    return ob
end
function Nation.active()
    local n=Wave.reserve+Pack.pending
    for _,z in pairs(cases) do
        if z.phase=="turn" or z.phase=="hunt" then n+=1 end
    end
    return n
end
function Nation.clock(ob)
    local year=call("CLOCK::GET_CLOCK_YEAR","->i32")
    local month=call("CLOCK::GET_CLOCK_MONTH","->i32")
    local day=call("CLOCK::GET_CLOCK_DAY_OF_MONTH","->i32")
    local h=call("CLOCK::GET_CLOCK_HOURS","->i32")
    local m=call("CLOCK::GET_CLOCK_MINUTES","->i32")
    ob.day=1+math.floor((gameMinute-(ob.first or gameMinute))/1440)
    ob.clock=string.format("%04d-%02d-%02d  %02d:%02d",year or 2026,(month or 0)+1,day or 1,h or 0,m or 0)
end
function Nation.log(ob,source,text,priority)
    local a={source=source,text=text,date=ob.clock,stage=ob.stage}
    table.insert(ob.history,1,a)
    if #ob.history>24 then table.remove(ob.history) end
    if priority or #ob.queue<3 then table.insert(ob.queue,a) end
    if #ob.queue>12 then table.remove(ob.queue,1) end
    vise.log("Night Fever VI | outbreak | "..source.." | "..text)
end
function Nation.once(ob,id,eligible,source,text)
    if not eligible or ob.fired[id] then return end
    ob.fired[id]=true
    Nation.log(ob,source,text,true)
end

-- A national distribution of the same active population, never an extra
-- pool of zombies. Arrival delays and growth change how concentrated it is.
function Nation.geography(ob,n,dt)
    local samples=ob.samples
    if n>0 and not ob.first then ob.first=gameMinute end
    if #samples==0 or gameMinute-samples[#samples].at>=5 then
        table.insert(samples,{at=gameMinute,n=n})
    end
    while #samples>1 and samples[2].at<=gameMinute-60 do table.remove(samples,1) end
    local base=samples[1].n
    ob.growth=n-base
    ob.rate=math.clamp(ob.growth/math.max(n,50),-1,1)
    if n>=50 and ob.first and gameMinute>ob.first then
        local travel=if ob.national then 0.38 elseif ob.regional then 0.62 else 1
        ob.travel+=math.min(dt,gameMinute-ob.first)/60*travel*(1+math.min(#Pack.regions,6)*0.08+math.max(0,ob.rate)*0.3)
    end
    local weights,sum={},0
    for i,w in ipairs(Nation.traffic) do
        local v=if i==1 then w else w*math.clamp((ob.travel-Nation.delays[i])/5,0,1)
            *math.clamp((n-50)/5000,0,1)
        weights[i]=v
        sum+=v
    end
    local left=n
    for i=2,#weights do
        ob.region[i]=math.floor(n*weights[i]/sum)
        left-=ob.region[i]
    end
    ob.region[1]=left
    ob.reach,ob.share,ob.hot=0,0,1
    for i,value in ipairs(ob.region) do
        if value>=math.max(1,n*0.01) then ob.reach+=1 end
        if value/math.max(1,n)>ob.share then ob.share=value/math.max(1,n); ob.hot=i end
    end
end

function Nation.advance(ob,n)
    local dt=math.max(0,gameMinute-ob.last)
    ob.last=gameMinute
    Nation.geography(ob,n,dt)
    Nation.clock(ob)
    ob.active,ob.deaths,ob.peak=n,Nation.fatal,math.max(n,ob.peak)
    local st=-1
    for i,b in ipairs(Nation.bounds) do if n>=b then st=i-1 end end
    local step=st+1
    ob.stage,Pack.obStage=st,st
    local target=if st<0 then 98 else Nation.order[step]
    local pressure=math.clamp((ob.reach-1)/9,0,1)
    target=math.clamp(target+(1-pressure)*math.min(16,math.max(0,st)*3)-math.max(0,ob.rate)*10,2,98)
    local change=1-math.exp(-dt/(if ob.stab>target then 42 else 240))
    ob.stab+=(target-ob.stab)*change
    local aware=if st<0 then 0 else Nation.public[step]
    ob.awr+=(aware-ob.awr)*(1-math.exp(-dt/(if aware>ob.awr then 24 else 360)))
    ob.regional=n>=75000
    ob.national=n>=500000 and (ob.national or (ob.reach>=5 and ob.share<0.60
        and (ob.stab<=35 or (ob.stab<=52 and ob.rate>=0.3))))
    -- Only completed minutes under documented strain count as a breach.
    if ob.strain then ob.lost+=dt else ob.lost=math.max(0,ob.lost-dt*2) end
    ob.strain=n>=1000000 and ob.national and ob.reach>=6 and ob.stab<=22 and (ob.rate>0.04 or ob.stab<=15)
    ob.failed=ob.strain and ob.lost>=30
    ob.collapse=n>=5000000
    ob.cobalt=n>=2000000 and ob.national and (ob.failed or (ob.cobalt and ob.stab<30))
    ob.panic=n>=100000 or (n>=10000 and ob.awr>55)
    ob.mil=if ob.collapse then "Military remnants" elseif ob.cobalt then "Cobalt authorized"
        elseif ob.national then "Nationwide martial law" elseif ob.regional then "Regional martial law"
        elseif st<0 then "Standby" else Nation.military[step]
    Pack.obMil=ob.mil
    local stageName=if ob.collapse then "Government collapse" elseif ob.cobalt then "Operation Cobalt"
        elseif n>=1000000 then "Containment crisis" elseif ob.national then "Nationwide martial law"
        elseif st==5 and ob.regional then "Regional martial law" elseif st>=0 then Nation.names[step] else "Monitoring"
    ob.line1=string.upper(stageName).."   /   DAY "..ob.day
    if st<0 and C.hourly>0 then ob.line1=string.format("NEXT WAVE +%d IN %d GAME MIN",C.hourly,math.max(0,Wave.nextHour-gameMinute)) end
    ob.line2=ob.clock.."    ACTIVE "..Nation.num(n).."   DEAD "..Nation.num(ob.deaths)
    ob.line3=string.format("STABILITY %d%%    AWARENESS %d%%    REGIONS %d/10",math.floor(ob.stab+0.5),math.floor(ob.awr+0.5),ob.reach)
    Nation.once(ob,1,n>=1,"Dispatch","Units requested at an unexplained death. Witnesses report an assault. Cause unknown.")
    Nation.once(ob,50,n>=50,"Channel 8","Clips of similar assaults are circulating online. Local hospitals are checking for a common illness.")
    Nation.once(ob,500,n>=500,"Health advisory","Hospitals are separating fever patients. The cause of this cluster is still under investigation.")
    Nation.once(ob,1000,n>=1000,"U.S. health bulletin","Federal officials confirm an outbreak of flu-like illness. No common source has been identified.")
    Nation.once(ob,2500,n>=2500,"Governor","A state of emergency is in effect. CDC teams are assisting with local quarantine orders.")
    Nation.once(ob,10000,n>=10000,"Emergency alert","Guard units report to staging areas. Schools will close as hospitals divert patients.")
    Nation.once(ob,50000,n>=50000,"Governor","Mandatory evacuation orders cover the coastal corridor. Checkpoints open on outbound roads.")
    Nation.once(ob,75000,ob.regional,"President","I have authorized regional martial law. The military will enforce a curfew from 8 p.m. to 6 a.m.")
    Nation.once(ob,100000,n>=100000,"National desk","Federal forces have deployed. Several power grids are down and emergency rooms have closed.")
    Nation.once(ob,"reveal",n>=100000 and ob.awr>=60 and ob.first and gameMinute-ob.first>=180,
        "CDC briefing","Doctors have documented movement after confirmed death, including in patients with no recorded bite.")
    Nation.once(ob,500000,n>=500000,"Civil defense","Leonida grid failure. Intersections are dark. Guard patrols are covering outbound traffic and reception centers.")
    Nation.once(ob,"national",ob.national,"President","Nationwide martial law is now in force. Regional commanders will coordinate shelter and transit.")
    Nation.once(ob,1000000,n>=1000000,"Joint command","Fallback plans are under review. Remaining units are holding evacuation corridors.")
    Nation.once(ob,2000000,ob.cobalt,"Emergency relay","Conventional containment has failed. Operation Cobalt is authorized over Leonida. Watch for sector warnings.")
    Nation.once(ob,5000000,ob.collapse,"Continuity relay","Federal command is offline. Surviving units are operating independently. Most cities have gone quiet.")
    return st
end

-- Only publish information the corresponding response has established.
function Nation.publish(ob,item)
    local gui=vise.gameui
    if not ob.feedDisabled and gui and gui.phone and type(gui.phone.feed_post)=="function" then
        local ok,id=pcall(gui.phone.feed_post,item.source,item.text,nil)
        if not ok or not id then ob.feedDisabled=true end
    end
    if not Pack.snap then
        local sf=require("social_feed")
        sf.configure({title="Snapmatic",accent={0.93,0.22,0.48,1},card_style="photo",max_visible_comments=2,
            persist=false,mod_id="nightfever",open_key="F8",player={id="player",handle="you",name="You"},
            tabs={{id="for_you",label="For You",kind="all"},{id="outbreak",label="Outbreak",tag="outbreak"}}})
        sf.mount()
        Pack.snap=sf
    end
    local personal=string.sub(item.source,1,1)=="@"
    local handle=string.lower((string.gsub(item.source,"[^%w]","")))
    ob.profiles=ob.profiles or {}
    if not ob.profiles[handle] then
        ob.profiles[handle]=Pack.snap.profile({id="nf_"..handle,handle=handle,name=item.source,verified=not personal,
            bio=if personal then "Leonida" else "Public information",followers=if personal then 430 else 245000,following=12})
    end
    local prof=ob.profiles[handle]
    if not prof then return end
    ob.posts+=1
    local t=if vise.time and vise.time.now then vise.time.now() else now
    local response=if item.stage<3 then "Was there a statement from the hospital?" elseif item.stage<6 then "Does anyone know which roads are open?" else "Checking in from the shelter. We have no power."
    local result=prof:post({id="nf_"..ob.posts.."_"..math.floor(t),caption=item.text,timestamp=t,
        location=if personal then "Leonida" else "United States",likes=math.max(6,item.stage*225+ob.posts*3),
        tags={"outbreak"},comments={{author_handle="mia.wav",author_name="Mia",text=response}},
        reply_choices={"Are you safe?","Please post an update","Checking in"}})
    if result then vise.log("Night Fever VI | bulletin posted | "..item.source) end
end

function Nation.news(ob)
    if now>=ob.nextFeed and ob.stage>=0 and #ob.queue==0 then
        ob.feed+=1
        local pool=Nation.feeds[ob.stage+1]
        local line=pool[1+(ob.feed-1)%#pool]
        local source,body=string.match(line,"^([^|]+)|(.+)$")
        if ob.stage>=2 and ob.feed%4==0 then
            source="National desk"
            body=Nation.regions[ob.hot].." has the largest cluster. "..ob.reach.." regions now report sustained activity."
        elseif ob.stage>=1 and ob.feed%3==0 then
            source="@harborbus"
            body=if ob.collapse then "The road north is empty. We left our bags at the checkpoint."
                elseif ob.active>=500000 then "Traffic hasn't moved since the lights went out. Soldiers are walking up the line."
                elseif ob.panic then "They closed the crossing. The queue is backed up past our street."
                elseif ob.active>=10000 then "Class is canceled again. The gym is a shelter now."
                else "The video going around is from my street. People are saying it's a fever."
        end
        Nation.log(ob,source,body,false)
        ob.nextFeed=now+34+ob.feed%4*4
    end
    if now<ob.nextNews then return end
    while #ob.queue>0 do
        local item=table.remove(ob.queue,1)
        if item.stage>ob.stage or (item.source=="President" and item.text:find("Nationwide") and not ob.national)
            or (item.source=="Emergency relay" and not ob.cobalt) then continue end
        ob.latest=item
        ob.hide=now+9
        ob.nextNews=now+10
        if item.stage>=1 and item.source~="Dispatch" and not ob.noSocial then
            local ok,err=pcall(Nation.publish,ob,item)
            if not ok then
                ob.noSocial=true
                vise.log("Night Fever VI | using HUD news only | "..tostring(err))
            end
        end
        break
    end
end

function Nation.density(ob)
    if not C.outbreak or not ob then return 1 end
    if ob.collapse then return 0.025 end
    if ob.cobalt then return 0.045 end
    if ob.active>=500000 then return 0.085 end
    if ob.regional then
        local hr=if lastClock then math.floor(lastClock.minute/60) else 12
        if hr>=20 or hr<6 then return 0.12 end
        return if ob.active>=100000 then 0.24 else 0.37
    end
    if ob.active>=50000 then return 0.56 end
    if ob.active>=10000 then return 0.78 end
    return 1
end

-- Cobalt is a fictional in-game event. Only the loaded sector gets game
-- entities. Every sortie has its own fixed warning and requires a live jet.
function Air.ours(h)
    return exists(h) and string.upper(tostring(model(h)))==string.upper(Air.model)
end
function Air.stop(ob)
    local s=ob and ob.strike
    if not s then return end
    ob.strike=nil
    if N.available() then
        for _,a in ipairs(s.jets) do
            if a.req then call("VISE::_CREATE_RELEASE","u32->b",a.req) end
            if a.h and Air.ours(a.h) then
                call("ENTITY::DELETE_ENTITY","buf->",buffer.fromstring(a.h))
            end
        end
    end
end

function Air.ground(x,y,z)
    local b,v=buffer.create(4),buffer.create(16)
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+130,b,v) then
        local level=buffer.readf32(b,0)
        if level==level and math.abs(level-z)<100 then return level+0.4 end
    end
    return nil
end

function Air.schedule(ob)
    if not UI or not UI.available() or not lastDraw or now-lastDraw>1 then return end
    if Air.available==nil then
        Air.available=call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",Air.model)==true
            and call("VEHICLE::IS_THIS_MODEL_A_PLANE","u64->b",Air.model)==true
    end
    if not Air.available then
        ob.nextRaid=now+60
        Air.available=nil
        return
    end
    local x,y,z
    local best=math.huge
    for _,c in pairs(cases) do
        if c.pos and not c.missing and c.phase=="hunt" and not c.swimming then
            local d=dist2(origin,c.pos)
            if d>110^2 and d<245^2 and d<best then
                x,y,z=c.pos.x,c.pos.y,c.pos.z
                best=d
            end
        end
    end
    if z then z=Air.ground(x,y,z) end
    if not z then
        local ang=if aim then math.atan2(aim.y,aim.x) else 0
        for i=0,5 do
            local a=ang+i*1.047
            x,y=origin.x+math.cos(a)*155,origin.y+math.sin(a)*155
            z=Air.ground(x,y,origin.z)
            if z then break end
        end
    end
    if not z then ob.nextRaid=now+8; return end
    ob.airIndex+=1
    local theta=ob.airIndex*2.4
    local s={target={x=x,y=y,z=z},ux=math.cos(theta),uy=math.sin(theta),jets={},bombs={},launch=false,
        start=now,due=now+C.warning,seconds=C.warning,arrivals=0,cell=Wave.tile({x=x,y=y}),impacts=0,
        cursor=1,glow=0,lights={},last=now,rendered=false}
    ob.strike=s
    for i=1,11 do
        local along=(i-6)*10
        local side=if i%2==0 then 17 else -17
        local px,py=x+s.ux*along-s.uy*side,y+s.uy*along+s.ux*side
        local gz=Air.ground(px,py,z)
        if gz then
            table.insert(s.bombs,{x=px,y=py,z=gz,when=s.due+(i-1)*0.23,jet=if i%2==0 then 2 else 1,
                big=i==5 or i==6 or i==7})
        end
    end
    if #s.bombs==0 then Air.stop(ob); ob.nextRaid=now+8; return end
    vise.log(string.format("Night Fever VI | Cobalt warning | sector %d | %d seconds",s.cell,C.warning))
end

function Air.jet(s,a,t)
    -- Position in the scene is evaluated from elapsed game time, even
    -- at low frame rates. The model follows the pass between explosions.
    local u=t*93+82
    local side=if a==1 then -18 else 18
    return s.target.x+s.ux*u-s.uy*side,s.target.y+s.uy*u+s.ux*side,s.target.z+133+(a-1)*13
end
function Air.fly(s,t)
    if not s.launch then
        s.launch=true
        local heading=math.deg(math.atan2(-s.ux,s.uy))%360
        for i=1,2 do
            local x,y,z=Air.jet(s,i,-5)
            local req=call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",Air.model,x,y,z,heading)
            s.jets[i]={req=if req and req>0 then req else nil,heading=heading}
        end
    end
    local live=0
    for i,a in ipairs(s.jets) do
        if a.req then
            local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",a.req)
            if state==2 or state==3 or t>=-2.4 then
                call("VISE::_CREATE_RELEASE","u32->b",a.req)
                a.req=nil
                if state==2 and Air.ours(h) then
                    a.h=h
                    call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
                    call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
                    call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,3)
                    call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,true,true,false)
                end
            end
        end
        if a.h and Air.ours(a.h) then
            local x,y,z=Air.jet(s,i,math.max(-5,t))
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",a.h,x,y,z,true,true,false,0.0)
            call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",a.h,1.5,4*math.sin(t+i),a.heading,2,true)
            live+=1
        else
            a.h=nil
        end
    end
    return live
end

function Air.trace(s,x,y,z)
    local bx,by=buffer.create(4),buffer.create(4)
    if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",x,y,z,bx,by) then
        table.insert(s.lights,{x=buffer.readf32(bx,0),y=buffer.readf32(by,0)})
    end
end
function Air.impact(ob,s,b)
    if s.impacts==0 then
        -- Resolve a five-sector sweep per pass, rotating across all 25
        -- regions in five runs without spawning anything on unloaded streets.
        ob.sweeps=(ob.sweeps or 0)+1
        local start=Radar.block(s.cell)-1
        ob.firstBlock=ob.firstBlock or start
        for i=0,4 do
            local region=1+(ob.firstBlock+((ob.sweeps-1)*5+i)*7)%25
            if not ob.sectors[region] then ob.scorched+=1 end
            ob.sectors[region]=gameMinute
        end
        Nation.log(ob,"Civil defense","Cobalt airstrikes reported across Leonida. "..ob.scorched.." of 25 sectors affected.",true)
        vise.log("Night Fever VI | Cobalt impact | sector "..s.cell.." | warning elapsed "..math.floor(now-s.start))
    end
    s.impacts+=1
    -- Use the installed build's float camera-shake argument. Stagger bursts
    -- to avoid a single-frame particle storm on lower-end renderers.
    call("FIRE::ADD_EXPLOSION","v3,i32,f32,b,b,f32->",b.x,b.y,b.z,12,if b.big then 12 else 5,true,false,if b.big then 1.1 else 0.4)
    if s.impacts%2==1 then
        call("FIRE::START_SCRIPT_FIRE","v3,f32,i32,f32,i32->i32",b.x,b.y,b.z,4.0,0,1.0,0)
    end
    s.flash=now
    s.burst=b
end

function Air.update(ob)
    if not ob then return end
    if not C.outbreak or not C.airRaids or not ob.cobalt or ob.active<2000000 or not player then
        Air.stop(ob)
        return
    end
    local s=ob.strike
    if not s then
        if now>=(ob.nextRaid or 0) then Air.schedule(ob) end
        return
    end
    local t=now-s.due
    local gap=now-s.last
    s.last=now
    if dist2(origin,s.target)>520^2 or gap>2 or not UI or not UI.available() or now-lastDraw>1.5
        or (t>=-2 and not s.rendered) then
        Air.stop(ob)
        ob.nextRaid=now+15
        vise.log("Night Fever VI | air pass cancelled | position or warning unavailable")
        return
    end
    local dx,dy=s.target.x-origin.x,s.target.y-origin.y
    local directions={"E","NE","N","NW","W","SW","S","SE"}
    s.bearing=directions[math.floor(math.atan2(dy,dx)*4/math.pi+0.5)%8+1]
    s.distance=math.floor(math.sqrt(dx*dx+dy*dy))
    s.left=math.max(0,math.ceil(-t))
    s.lights={}
    if t< -9 then return end
    local flying=Air.fly(s,t)
    if t>=-2.4 and flying==0 then
        Air.stop(ob)
        ob.nextRaid=now+90
        Nation.log(ob,"Air command","Local pass called off. Aircraft could not reach the sector.",false)
        return
    end
    if t>=-2 and t<5 then
        for i=s.cursor,#s.bombs do
            local b=s.bombs[i]
            local f=(now-b.when+2)/2
            if f<0 then break end
            if f<1 and s.jets[b.jet] and s.jets[b.jet].h then
                local x,y,z=Air.jet(s,b.jet,b.when-s.due-2)
                Air.trace(s,x+(b.x-x)*f,y+(b.y-y)*f,z+(b.z-z)*f*f)
            end
        end
        local b=s.bombs[s.cursor]
        if b and now>=b.when and s.rendered and now>=(s.nextBurst or 0) then
            if Nation.active()<2000000 then Air.stop(ob); return end
            s.cursor+=1
            if s.jets[b.jet] and s.jets[b.jet].h then
                Air.impact(ob,s,b)
                s.nextBurst=now+0.16
            end
        end
    end
    if C.strikeGlow and s.flash and now-s.flash<0.42 then
        local b=s.burst
        call("GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",b.x,b.y,b.z+8,255,126,42,130.0,8*(1-(now-s.flash)/0.42))
    end
    if t>=5 then
        ob.nextRaid=now+(if ob.collapse then 210 else 115)
        Air.stop(ob)
    end
end

function Air.run()
    local ob=Pack.ob
    if not ob or (not ob.cobalt and not ob.strike) then return end
    local ok,why=pcall(Air.update,ob)
    if not ok then
        report("air response paused",why)
        C.airRaids=false
        Air.stop(ob)
    end
end

-- A sector has one shared exit, so drivers queue along the same route.
-- Keep the crowd and vehicle densities independent throughout evacuation.
function City.traffic(ob,base)
    if not C.outbreak or not ob or ob.active<500000 then return base end
    if ob.collapse then return 0.12 end
    if ob.cobalt then return 0.65 end
    return 2
end

function City.release(h,u)
    if pinned[h]==u.id and not cases[h] and not exposed[h] then
        if exists(h) and model(h)==u.id then call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false) end
        unpin(h)
        City.units[h]=nil
        return
    end
    if not cases[h] and not exposed[h] and not pinned[h] and exists(h) and model(h)==u.id then
        call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false)
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h))
    end
    City.units[h]=nil
end

function City.restore(h,r)
    if exists(h) and model(h)==r.id then
        call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,1.0)
    end
end

function City.reset(_ob)
    if N.available() then
        if City.live then
            call("GRAPHICS::DISABLE_LODLIGHTS","b->",false)
            for h,r in pairs(City.dark) do City.restore(h,r) end
            if City.req then call("VISE::_CREATE_RELEASE","u32->b",City.req.id) end
            for h,u in pairs(City.units) do City.release(h,u) end
        end
    end
    City.live,City.req,City.exit,City.units,City.dark,City.routes=false,nil,nil,{},{},{}
    City.officer=nil
end

-- Only lights on nearby, non-mission objects. Keep car headlights and
-- script effects. Bound work per tick and restore when leaving a sector.
function City.lights()
    call("GRAPHICS::DISABLE_LODLIGHTS","b->",true)
    if now<City.nextLight or not World.POOL_OBJECT then return end
    City.nextLight=now+0.09
    local kind=World.POOL_OBJECT
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",kind) or 0
    local cursor=if City.cursor<total then City.cursor else 0
    for i=cursor,math.min(cursor+13,total-1) do
        if City.dim>=160 then break end
        local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",kind,i)
        if not exists(h) or City.dark[h] or not call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",h)
            or not call("ENTITY::_GET_ARE_ANY_ENTITY_LIGHTS_ON","h->b",h)
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
        local p=pos(h)
        if not p or dist2(p,origin)>140^2 then continue end
        local id=model(h)
        if id and call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,0.0) then
            City.dark[h]={id=id,p=p}
            City.dim+=1
        end
    end
    City.cursor=cursor+14
    if now>=City.sweep then
        City.sweep=now+2.5
        for h,r in pairs(City.dark) do
            if dist2(origin,r.p)>165^2 or not exists(h) or model(h)~=r.id then
                City.restore(h,r)
                City.dark[h]=nil
                City.dim-=1
            end
        end
        for v,r in pairs(City.routes) do if now>=r.untilTime then City.routes[v]=nil end end
    end
end

function City.evacuate(v,p,h)
    if not City.live or not Pack.ob or Pack.ob.collapse or Pack.ob.cobalt or now<City.nextCar then return end
    local r=City.routes[v]
    if r and r.h==h and now<r.untilTime then return end
    if not ambient(h) or City.units[h] or exposed[h] or call("PED::_IS_PED_A_COP","h->b",h)
        or call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",player,false)==v then return end
    if not City.exit or dist2(p,City.exit.base)>375^2 then
        -- Use the flow of a real road to pick the corridor, directed away
        -- from the local concentration of walkers. Keep it when the player moves.
        local x,y=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
        if not x or not y or x*x+y*y<0.35 then return end
        local dx,dy=0,0
        for _,z in pairs(cases) do
            if z.phase=="hunt" and not z.away and z.pos and dist2(p,z.pos)<100^2 then
                dx+=p.x-z.pos.x; dy+=p.y-z.pos.y
            end
        end
        if x*dx+y*dy<0 then x,y=-x,-y end
        City.exit={base=p,x=p.x+600*x,y=p.y+600*y,z=p.z}
    end
    local t=City.exit
    City.nextCar=now+0.08
    if call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",v,
        t.x,t.y,t.z,11.0,0,0x104083,5.0,8.0) then
        City.routes[v]={h=h,untilTime=now+32}
    end
end

function City.uniform(asset)
    if City.style==nil then
        City.style=false
        for _,name in ipairs({"s_m_y_marine_01","s_m_y_marine_02","s_m_y_armymech_01",
            "s_m_y_swat_01","s_m_y_soldier_01","s_m_y_cop_01","s_m_y_sheriff_01"}) do
            local id=asset(name)
            if id and call("STREAMING::IS_MODEL_A_PED","u64->b",id) then City.style=id; break end
        end
    end
    return City.style or City.officer or Wave.model
end

function City.request(asset)
    local modelId=City.uniform(asset)
    if not modelId then return end
    City.serial+=1
    local a=City.serial*2.4
    local buf=buffer.create(64)
    local x,y=origin.x+math.cos(a)*36,origin.y+math.sin(a)*36
    if not call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",x,y,origin.z,true,buf,0) then return end
    x,y=buffer.readf32(buf,0),buffer.readf32(buf,4)
    local z=buffer.readf32(buf,8)
    local d=(x-origin.x)^2+(y-origin.y)^2
    if d<18^2 or d>60^2 or math.abs(origin.z-z)>6 then return end
    local req=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",modelId,x,y,z+0.2,math.deg(a))
    if req and req>0 then City.req={id=req,at=now} end
end

function City.arrivals()
    local req=City.req
    if not req then return end
    local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",req.id)
    if state~=2 and state~=3 and now-req.at<6 then return end
    call("VISE::_CREATE_RELEASE","u32->b",req.id)
    City.req=nil
    if state~=2 or not exists(h) or h==player or cases[h] or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
        or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
    local id=model(h)
    if not id then return end
    City.units[h]={id=id,next=0}
    if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=id end
    witnesses[h],Pack.patrols[h]=nil,nil
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
    call("PED::SET_PED_ARMOUR","h,i32->",h,100)
    call("PED::SET_PED_ACCURACY","h,i32->",h,54)
    call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2)
    call("PED::SET_PED_COMBAT_MOVEMENT","h,i32->",h,2)
    call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
end

function City.engage(h,u,p)
    local nearest,best,second,other=nil,78^2,nil,78^2
    for target,z in pairs(cases) do
        if target~=player and z.phase=="hunt" and z.pos and not z.missing and not z.away and not z.paused then
            local d=dist2(p,z.pos)
            if d<best then
                second,other=nearest,best
                nearest,best=target,d
            elseif d<other then second,other=target,d end
        end
    end
    local function visible(t)
        return t and exists(t) and model(t)==cases[t].id and not Pack.dead(t) and sight(h,t,p,cases[t].pos)
    end
    local enemy=if visible(nearest) then nearest elseif visible(second) then second else nil
    if u.target==enemy and now<u.next then return end
    if enemy then
        call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,enemy,0,16,6000,0)
        u.next=now+4
    else
        call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,p.x,p.y,p.z,22.0,0.0,0.0,false)
        u.next=now+7
    end
    u.target=enemy
end

function City.patrol(ob,asset)
    if not City.live or ob.active<500000 then return end
    City.arrivals()
    local count,limit=0,if ob.collapse then 2 else 6
    for h,u in pairs(City.units) do
        if not exists(h) or model(h)~=u.id or cases[h] or exposed[h] then
            if not cases[h] and not exposed[h] and pinned[h]==u.id then pinned[h]=nil end
            City.units[h]=nil
            continue
        end
        if Pack.dead(h) then City.release(h,u); continue end
        local p=pos(h)
        if not p or dist2(p,origin)>130^2 or count>=limit then City.release(h,u); continue end
        count+=1
        if walking(h) then City.engage(h,u,p) end
    end
    City.count=count
    if count<limit and not City.req and now>=City.nextUnit then
        City.nextUnit=now+(if ob.collapse then 22 elseif ob.cobalt then 8 else 1.2)
        City.request(asset)
    end
end

function City.update(ob)
    if not C.outbreak or not ob or ob.active<500000 or not player or ob.cityError then
        if City.live then City.reset(nil) end
        return
    end
    if not City.live then
        City.dark,City.units,City.routes={},{},{}
        City.cursor,City.sweep,City.dim,City.nextLight=0,0,0,0
        City.serial,City.nextCar,City.nextUnit,City.count=0,0,0,0
        City.live=true
        vise.log("Night Fever VI | grid offline | Guard and evacuation active")
    end
    City.lights()
end

function City.run(ob)
    local ok,err=pcall(City.update,ob)
    if not ok then
        report("grid response",err)
        if ob then ob.cityError=true end
        City.reset(nil)
    end
end

function Pack.outbreak()
    if not C.outbreak then return end
    local ob=Pack.ob or Nation.start()
    if now<ob.next then return end
    ob.next=now+0.5
    local st=Nation.advance(ob,Nation.active())
    Nation.news(ob)
    local function broadcast(text,_duration)
        Nation.log(ob,"Field report",text,false)
    end
    -- Ambient names must use this game's 64-bit model IDs. Skip missing props.
    local function asset(name)
        if not Nation.catalog then
            Nation.catalog={ambulance="0x3B0670BEA7102573",apc="0x3E44C05A19E2EBBD",riot="0x0BB9FDEFC4BDE3DB",
                burrito="0x6D2E53BDC0867BE1",emperor="0x8DB3B5E206EACA67",stanierg2="0xBF0A70C52349C98F",
                buffalo6="0x006FB8715D528CAE"}
        end
        if Nation.catalog[name]~=nil then return Nation.catalog[name] or nil end
        local ok,helpers=pcall(require,"vise_helpers")
        local key=ok and helpers.model_hash64(name)
        if key and call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",key)==true then
            Nation.catalog[name]=key
            return key
        end
        Nation.catalog[name]=false
        return nil
    end
    local function safePoint(p)
        local buf=buffer.create(64)
        local ok=call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",p.x,p.y,p.z,true,buf,0)
        if ok then
            local q={x=buffer.readf32(buf,0),y=buffer.readf32(buf,4),z=buffer.readf32(buf,8)+0.4}
            local dx=q.x-p.x
            local dy=q.y-p.y
            if dx*dx+dy*dy<900 and math.abs(q.z-p.z)<4 then return q end
        end
        return p
    end
    local function trackReq(req,ped)
        if req then
            ob.polls=ob.polls or {}
            table.insert(ob.polls,{req=req,ped=ped==true,tries=0})
        end
    end
    local function spawnObj(mname,x,y,z,_heading)
        local m=asset(mname)
        if m then trackReq(call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",m,x,y,z,false)) end
    end
    local function spawnVeh(mname,x,y,z,hd)
        local m=asset(mname)
        if m then trackReq(call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",m,x,y,z,hd)) end
    end
    local function spawnStaticPed(x,y,z,hd,lastHeading)
        if not player then return end
        local pm=Wave.model
        if type(x)=="string" then
            pm=asset(x) or Wave.model
            x,y,z,hd=y,z,hd,lastHeading
        end
        if pm then trackReq(call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",pm,x,y,z,hd),true) end
    end
    local function anchorPoint(dist)
        local pp=pos(player)
        if type(pp)~="table" or not pp.x then return nil end
        local tx,ty=nil,nil
        local best=math.huge
        for _,a in ipairs(Pack.regions or {}) do
            if a.pos then
                local dx=a.pos.x-pp.x
                local dy=a.pos.y-pp.y
                local d=dx*dx+dy*dy
                if d<best then best=d; tx,ty=a.pos.x,a.pos.y end
            end
        end
        local ux,uy
        if tx and best>1600 then
            local len=math.sqrt(best)
            ux,uy=(tx-pp.x)/len,(ty-pp.y)/len
        else
            local hd=call("ENTITY::GET_ENTITY_HEADING","h->f32",player) or 0
            local hr=math.rad(hd)
            ux,uy=-math.sin(hr),math.cos(hr)
        end
        return safePoint({x=pp.x+ux*dist,y=pp.y+uy*dist,z=pp.z}),ux,uy
    end
    if ob.polls then
        for i=#ob.polls,1,-1 do
            local r=ob.polls[i]
            local stt,h=call("VISE::_CREATE_RESULT","u32->i32,h",r.req)
            if stt and stt>=2 then
                table.remove(ob.polls,i)
                call("VISE::_CREATE_RELEASE","u32->b",r.req)
                if stt==2 and exists(h) and r.ped then
                    call("PED::SET_PED_KEEP_TASK","h,b->",h,true)
                    ob.statics=ob.statics or {}
                    table.insert(ob.statics,h)
                end
            else
                r.tries+=1
                if r.tries>40 then
                    call("VISE::_CREATE_RELEASE","u32->b",r.req)
                    table.remove(ob.polls,i)
                end
            end
        end
    end
    if ob.statics then
        for _,h in ipairs(ob.statics) do
            if not cases[h] and not exposed[h] and not City.units[h] and not ob.panic and exists(h) then
                call("TASK::TASK_STAND_STILL","h,i32->",h,900)
            end
        end
    end
    local function playerHeading()
        return call("ENTITY::GET_ENTITY_HEADING","h->f32",player) or 0
    end
    if ob.active>=500000 and City.live and not ob.patrolError then
        local ok,err=pcall(City.patrol,ob,asset)
        if not ok then ob.patrolError=true; report("street patrol",err) end
        if not ob.convoy and not ob.collapse then
            local c,ux,uy=anchorPoint(48)
            if c then
                ob.convoy=true
                spawnVeh("apc",c.x,c.y,c.z,playerHeading())
                spawnVeh("riot",c.x-ux*11,c.y-uy*11,c.z,playerHeading())
            end
        end
    end
    -- Stage 3+: field hospital with ambulance and medics.
    if st>=2 and not ob.medDone then
        local c,ux,uy=anchorPoint(55)
        if c then
            ob.medDone=true
            local hd=playerHeading()
            spawnVeh("ambulance",c.x,c.y,c.z,hd)
            spawnObj("prop_tent_military_02",c.x-uy*7,c.y+ux*7,c.z)
            spawnObj("prop_barrier_work06a",c.x+ux*9,c.y+uy*9,c.z)
            spawnObj("prop_barrier_work06a",c.x+ux*9-uy*4,c.y+uy*9+ux*4,c.z)
            spawnStaticPed(c.x-uy*4,c.y+ux*4-2,c.z,hd+180)
            spawnStaticPed(c.x-uy*7,c.y+ux*7-2,c.z,hd+180)
            spawnStaticPed(c.x+ux*5,c.y+uy*5,c.z,hd)
            broadcast("Field hospital established - medics triage the sick roadside.",14)
            vise.log("Night Fever VI | world | field hospital deployed | stage "..(st+1))
        end
    end
    -- Stage 5+: refugee camp - tents, barriers, police vehicle, people.
    if st>=4 and not ob.campDone then
        local c,ux,uy=anchorPoint(75)
        if c then
            ob.campDone=true
            local hd=playerHeading()
            spawnVeh("police",c.x+ux*10,c.y+uy*10,c.z,hd+90)
            for i=-1,1 do
                spawnObj("prop_tent_military_02",c.x-uy*(i*9),c.y+ux*(i*9),c.z)
                spawnStaticPed(c.x-uy*(i*9)-2,c.y+ux*(i*9)+3,c.z,hd+180)
                spawnStaticPed(c.x-uy*(i*9)+2,c.y+ux*(i*9)+5,c.z,hd+180)
            end
            spawnObj("prop_barrier_work06a",c.x+ux*11-uy*5,c.y+uy*11+ux*5,c.z)
            spawnObj("prop_barrier_work06a",c.x+ux*11,c.y+uy*11,c.z)
            spawnObj("prop_barrier_work06a",c.x+ux*11+uy*5,c.y+uy*11-ux*5,c.z)
            spawnStaticPed(c.x+ux*9,c.y+uy*9,c.z,hd)
            broadcast("Refugee camp rising outside the city - families queue behind barriers.",14)
            vise.log("Night Fever VI | world | refugee camp established | stage "..(st+1))
        end
    end
    -- Stage 6+: military checkpoint sealing the road toward the outbreak.
    if st>=5 and not ob.checkDone then
        local c,ux,uy=anchorPoint(45)
        if c then
            ob.checkDone=true
            local hd=playerHeading()
            spawnVeh("apc",c.x-uy*6,c.y+ux*6,c.z,hd+90)
            spawnObj("prop_barrier_work06a",c.x-uy*4,c.y+ux*4,c.z)
            spawnObj("prop_barrier_work06a",c.x,c.y,c.z)
            spawnObj("prop_barrier_work06a",c.x+uy*4,c.y-ux*4,c.z)
            spawnStaticPed(c.x-uy*2,c.y+ux*2,c.z,hd)
            spawnStaticPed(c.x+uy*2,c.y-ux*2,c.z,hd)
            broadcast("Military checkpoint in place. Papers checked. Nobody passes sick.",14)
            vise.log("Night Fever VI | world | checkpoint deployed | stage "..(st+1))
        end
    end
    -- Traffic gridlock: at 40k infected the roads seize up with abandoned
    -- cars nose-to-tail toward the outbreak; a second jam at 250k.
    local function buildJam(dist,count,label)
        local c,ux,uy=anchorPoint(dist)
        if not c then return false end
        local models={"burrito","buffalo6","stanierg2","emperor"}
        local hd=playerHeading()
        local placed=0
        for i=1,count do
            if ((i*7)%5)~=0 then
                local along=(i-(count/2))*6.5
                local lane=if i%2==0 then 2.3 else -2.3
                local yaw=hd+(if lane>0 then 0 else 180)+(((i*13)%10)-5)*0.03
                if ((i*11)%6)==0 then yaw+=((i%3)-1)*0.45 end
                spawnVeh(models[((i*5)%#models)+1],c.x+ux*along-uy*lane,c.y+uy*along+ux*lane,c.z,yaw)
                placed+=1
            end
        end
        vise.log("Night Fever VI | world | traffic jam gridlock | "..label.." cars="..placed)
        broadcast("Highways seized up - mile-long traffic jams of abandoned cars.",14)
        return placed>0
    end
    if ob.active>=40000 and not ob.jamDone and not ob.collapse then
        if buildJam(60,10,"40k gridlock") then ob.jamDone=true end
    end
    if ob.active>=250000 and not ob.jam2Done and not ob.collapse then
        if buildJam(90,12,"250k gridlock") then ob.jam2Done=true end
    end
    -- First screening point at the county emergency, then military relief.
    local function buildQZ(dist)
        local c,ux,uy=anchorPoint(dist)
        if not c then return false end
        local q={people={},polls={},slots={},nextArrive=now+6}
        for i=1,6 do
            q.slots[i]={x=c.x-ux*(2+i*1.4),y=c.y-uy*(2+i*1.4),z=c.z}
        end
        q.gate={x=c.x,y=c.y,z=c.z}
        q.inside={x=c.x+ux*7,y=c.y+uy*7,z=c.z}
        q.arrive={x=c.x-ux*26,y=c.y-uy*26,z=c.z}
        for i=-3,3 do
            if i~=0 then spawnObj("prop_barrier_work06a",c.x-uy*(i*3.2),c.y+ux*(i*3.2),c.z,playerHeading()+90) end
        end
        spawnObj("prop_barrier_work06a",c.x+ux*13-uy*6,c.y+uy*13+ux*6,c.z,playerHeading()+90)
        spawnObj("prop_barrier_work06a",c.x+ux*13+uy*6,c.y+uy*13-ux*6,c.z,playerHeading()+90)
        spawnObj("prop_tent_military_02",c.x+ux*8-uy*5,c.y+uy*8+ux*5,c.z)
        spawnObj("prop_tent_military_02",c.x+ux*8+uy*5,c.y+uy*8-ux*5,c.z)
        spawnStaticPed("a_m_y_soucent_03",c.x-uy*1.6,c.y+ux*1.6,c.z,playerHeading()+180)
        spawnStaticPed("a_m_y_soucent_03",c.x+uy*1.6,c.y-ux*1.6,c.z,playerHeading()+180)
        spawnStaticPed("s_m_m_doctor_01",q.inside.x,q.inside.y,q.inside.z,playerHeading()+180)
        ob.qz=q
        vise.log("Night Fever VI | world | quarantine zone open | screening civilians")
        broadcast("QUARANTINE ZONE OPEN - report for screening and entry.",14)
        return true
    end
    if ob.active>=2500 and not ob.qzDone and not ob.collapse then
        if buildQZ(70) then ob.qzDone=true end
    end
    if ob.active>=500000 and not ob.qz2Done and ob.qzDone and not ob.collapse then
        ob.qz2Done=true
        local c,ux,uy=anchorPoint(110)
        if c then
            spawnObj("prop_tent_military_02",c.x,c.y,c.z)
            spawnObj("prop_tent_military_02",c.x-uy*8,c.y+ux*8,c.z)
            spawnObj("prop_barrier_work06a",c.x+ux*10,c.y+uy*10,c.z,playerHeading()+90)
            spawnStaticPed("a_m_y_soucent_03",c.x+ux*6,c.y+uy*6,c.z,playerHeading()+180)
            vise.log("Night Fever VI | world | second quarantine zone open")
            broadcast("SECOND QUARANTINE ZONE OPEN - screening points now citywide.",14)
        end
    end
    local q=ob.qz
    if q then
        for i=#q.polls,1,-1 do
            local r=q.polls[i]
            local status,h=call("VISE::_CREATE_RESULT","u32->i32,h",r.req)
            if status==2 then
                table.remove(q.polls,i)
                call("VISE::_CREATE_RELEASE","u32->b",r.req)
                if exists(h) and q.slots[r.slot] then
                    local s=q.slots[r.slot]
                    table.insert(q.people,{h=h,state="walk",slot=r.slot,at=now,tx=s.x,ty=s.y,tz=s.z})
                end
            elseif (status and status>2) or (r.tries or 0)>40 then
                call("VISE::_CREATE_RELEASE","u32->b",r.req)
                table.remove(q.polls,i)
            else
                r.tries=(r.tries or 0)+1
            end
        end
        local queued=0
        for _,p in ipairs(q.people) do if p.state=="walk" or p.state=="queue" then queued+=1 end end
        if not ob.collapse and queued<6 and now>=q.nextArrive and #q.polls<2 then
            q.nextArrive=now+9+(math.floor(now)%5)
            local models={"a_f_y_business_01","a_m_y_business_01","a_f_y_tourist_01","a_m_y_tourist_01","a_f_y_beach_01","a_m_y_beach_01"}
            local pm=asset(models[(math.floor(now)%6)+1]) or Wave.model
            local req=pm and call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",pm,q.arrive.x,q.arrive.y,q.arrive.z,playerHeading())
            if req then table.insert(q.polls,{req=req,slot=queued+1,tries=0}) end
        end
        for i=#q.people,1,-1 do
            local p=q.people[i]
            if cases[p.h] or exposed[p.h] or not exists(p.h) or Pack.dead(p.h) then
                table.remove(q.people,i)
            else
                local pp=pos(p.h)
                local near=(pp and (pp.x-p.tx)*(pp.x-p.tx)+(pp.y-p.ty)*(pp.y-p.ty)<2.25) or false
                if p.state=="walk" then
                    if near then
                        p.state="queue"
                        p.at=now
                    else
                        call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",p.h,p.tx,p.ty,p.tz,0.9,0.0,0.0,false)
                    end
                elseif p.state=="queue" then
                    call("TASK::TASK_STAND_STILL","h,i32->",p.h,600)
                    if p.slot==1 and now-p.at>18 then
                        p.state="check"
                        p.at=now
                    end
                elseif p.state=="check" then
                    call("TASK::TASK_STAND_STILL","h,i32->",p.h,600)
                    if now-p.at>6 then
                        p.state="enter"
                        p.at=now
                        p.tx,p.ty,p.tz=q.inside.x,q.inside.y,q.inside.z
                        vise.log("Night Fever VI | world | civilian cleared screening | entered quarantine")
                        for _,o in ipairs(q.people) do
                            if o~=p and (o.state=="walk" or o.state=="queue") and o.slot>1 then
                                o.slot-=1
                                local s=q.slots[o.slot]
                                if s then o.tx,o.ty,o.tz=s.x,s.y,s.z end
                                o.state="walk"
                                o.at=now
                            end
                        end
                    end
                elseif p.state=="enter" then
                    if near then
                        p.state="inside"
                        p.at=now
                        call("TASK::TASK_STAND_STILL","h,i32->",p.h,600)
                    else
                        call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",p.h,p.tx,p.ty,p.tz,1.2,0.0,0.0,false)
                    end
                elseif p.state=="inside" then
                    call("TASK::TASK_STAND_STILL","h,i32->",p.h,600)
                    if now-p.at>15 then
                        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(p.h))
                        table.remove(q.people,i)
                    end
                end
            end
        end
    end
    -- Zombies grow: +10% scale every C.growHours in-game hours (cap x2.5).
    -- Applies to real zombie peds (not the player); new cases pick up the
    -- current scale automatically via the applied-set sweep below.
    if C.growHours and C.growHours>0 then
        if ob.growCfg~=C.growHours then
            ob.growCfg=C.growHours
            ob.nextGrow=gameMinute+C.growHours*60
        end
        if gameMinute>=ob.nextGrow then
            ob.nextGrow=gameMinute+C.growHours*60
            ob.growStep=(ob.growStep or 0)+1
            local sc=math.min(2.5,1+ob.growStep*0.1)
            vise.log("Night Fever VI | outbreak | zombies growing | scale x"..string.format("%.1f",sc))
            broadcast("Reports: the infected are getting bigger. Much bigger.",12)
        end
    end
    local zscale=math.min(2.5,1+(ob.growStep or 0)*0.1)
    ob.zscale=zscale
    if zscale>1 and optionalNames["ENTITY::SET_ENTITY_SCALE"]~=false then
        ob.scaled=ob.scaled or {}
        for h,z in pairs(cases) do
            if h~=player and ob.scaled[h]~=zscale and exists(h) then
                if optionalNative("ENTITY::SET_ENTITY_SCALE","h,f32->",h,zscale) then ob.scaled[h]=zscale end
            end
        end
        if math.floor(now)%20==0 then
            for h in pairs(ob.scaled) do if not cases[h] then ob.scaled[h]=nil end end
        end
    end
end

-- Logical population across the same Leonida bounds as the original
-- map-wide scatter. Each of 400 cells gets five of every 2,000. Use an
-- integer quotient and a rotating remainder, never a list of millions.
function Wave.tile(p)
    local col=math.clamp(math.floor((p.x+5600)/560),0,19)
    local row=math.clamp(math.floor((p.y+4000)/500),0,19)
    return 1+col+20*row
end
function Wave.available(key)
    local cell=Wave.cells[key]
    local extra=if ((key-1)*137)%400<Wave.issued%400 then 1 else 0
    return math.floor(Wave.issued/400)+extra+(if cell then cell.gained+cell.returned-cell.used else 0)
end
function Wave.visit(p,id)
    local key=Wave.tile(p)
    local cell=Wave.cells[key]
    if not cell then
        cell={key=key,gained=0,used=0,returned=0,pos=p}
        Wave.cells[key]=cell
        table.insert(Wave.known,cell)
    end
    if id then
        if not cell.model then cell.pos=p end
        cell.model,Wave.model=id,id
    end
    return cell
end
function Wave.issue(amount)
    local added=math.min(amount,math.max(0,C.cap-pack-exposedCount))
    Wave.issued+=added
    Pack.noteDeath(added)
    Wave.reserve+=added
    pack+=added
    return added
end
function Wave.clock()
    if Wave.interval~=C.dblHours then
        local start=if Wave.interval==nil then 0 else gameMinute
        Wave.interval=C.dblHours
        Wave.nextDouble=if C.dblHours>0 then start+C.dblHours*60 else math.huge
    end
    if gameMinute<math.min(Wave.nextHour,Wave.nextDouble) then return end
    countPack()
    local seeded,doubled,hours,cycles=0,0,0,0
    -- Ties always apply the hourly wave before doubling. Limit catch-up
    -- work after long sleeps and keep the original deadlines across jumps.
    for _=1,24 do
        local deadline=math.min(Wave.nextHour,Wave.nextDouble)
        if gameMinute<deadline then break end
        if deadline==Wave.nextHour then
            seeded+=Wave.issue(C.hourly)
            hours+=1
            Wave.nextHour+=60
        end
        if deadline==Wave.nextDouble then
            doubled+=Wave.issue(pack)
            cycles+=1
            Wave.nextDouble+=C.dblHours*60
        end
    end
    if seeded+doubled>0 then
        vise.log(string.format("Night Fever VI | hourly waves %d +%d | doublings %d +%d | pack %d | reserve %d",
            hours,seeded,cycles,doubled,pack,Wave.reserve))
    end
end
-- Simulate secondary infections in previously populated districts only.
-- The existing local infection system handles each loaded pedestrian.
function Wave.spreadAway()
    local total=#Wave.known
    if not C.spread or Wave.reserve==0 or total==0 or now<Wave.nextSpread then return end
    Wave.nextSpread=now+4
    local active=Wave.tile(origin)
    for _=1,math.min(6,total) do
        if Wave.index>total then Wave.index=1 end
        local cell=Wave.known[Wave.index]
        Wave.index+=1
        -- Shelter and evacuation suppress new offscreen encounters for
        -- one game hour after a sweep. Existing infected remain in place.
        local hit=C.outbreak and Pack.ob and Pack.ob.sectors and Pack.ob.sectors[Radar.block(cell.key)]
        if hit and gameMinute-hit<60 then continue end
        local n=Wave.available(cell.key)
        if cell.key~=active and cell.model and n>0 and cell.gained<C.remoteGrowth
            and dist2(origin,cell.pos)>160^2 and pack+exposedCount<C.cap then
            local extra=math.min(3,math.ceil(n/5),C.remoteGrowth-cell.gained,C.cap-pack-exposedCount)
            cell.gained+=extra
            Wave.reserve+=extra
            Wave.recruits+=extra
            Pack.noteDeath(extra)
            spread+=extra
            pack+=extra
        end
    end
end
-- Only request an actor on loaded, walkable ground. A failed creation
-- leaves the same unit in its district. Existing NPCs remain untouched.
function Wave.spawn()
    if Wave.reserve==0 or Pack.job or now<Wave.nextTry or now<Pack.nextMove
        or Wave.here>=24 or Wave.near>=96 or Wave.live>=160 then return end
    Wave.nextTry=now+0.92
    local key=Wave.tile(origin)
    if Wave.available(key)<=0 then return end
    local cell=Wave.cells[key]
    local id=(cell and cell.model) or Wave.model
    if not id then
        for _,z in pairs(cases) do
            if z.phase=="hunt" and not z.missing then
                id=z.id
                break
            end
        end
    end
    if not id then return end
    if not cell then cell=Wave.visit(origin,nil) end
    Wave.serial+=1
    for i=1,3 do
        local angle=(Wave.serial+i*17)*2.399963
        local radius=22+(Wave.serial*11+i*7)%39
        local x,y=origin.x+math.cos(angle)*radius,origin.y+math.sin(angle)*radius
        local b=buffer.create(64)
        if not call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",x,y,origin.z,true,b,0) then continue end
        local q={x=buffer.readf32(b,0),y=buffer.readf32(b,4),z=buffer.readf32(b,8)+0.9}
        local d=dist2(q,origin)
        if not (d>17^2 and d<76^2 and math.abs(q.z-origin.z)<14 and Wave.tile(q)==key) then continue end
        local req=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",id,q.x,q.y,q.z,math.deg(angle)%360)
        if req and req>0 then
            Pack.job={req=req,area=cell,record={wave=true,id=id,pos=q},start=now}
            Pack.nextMove=now+0.22
        end
        return
    end
end

function Pack.remote()
    if now<(Pack.pulse or 0) then return end
    Pack.pulse=now+0.46
    for h,v in pairs(Pack.history) do
        if now-v.seen>12 then Pack.history[h]=nil end
    end
    Wave.spreadAway()
    -- Outbreak escalation simulation (stages, broadcasts, stats).
    if C.outbreak then
        local ok,why=pcall(Pack.outbreak)
        if not ok then
            report("outbreak paused",why)
            C.outbreak=false
        end
    end
    if #Pack.regions==0 then return end
    local counts={}
    for _,z in pairs(cases) do
        if z.area and not z.swimming and z.phase~="grab" and dist2(z.area.pos,z.pos)<210^2 then
            counts[z.area]=(counts[z.area] or 0)+1
        end
    end
    for _,area in ipairs(Pack.regions) do
        local distance=dist2(area.pos,origin)
        if distance<160^2 or now<area.nextWave or not C.spread or area.created>=C.remoteGrowth then continue end
        area.nextWave=now+4
        local infected=(counts[area] or 0)+#area.records
        if infected==0 then continue end
        local n=math.min(5,math.ceil(infected/3),C.remoteGrowth-area.created,C.cap-pack-exposedCount)
        for _=1,n do
            local record=table.remove(area.stock)
            if not record then
                local seed=area.samples[1+area.created%#area.samples]
                local angle=area.created*2.399963
                local radius=4+area.created%12
                local base=seed.pos
                if dist2(area.pos,seed.pos)>125^2 then base=area.pos end
                record={id=seed.id,pos={x=base.x+radius*math.cos(angle),y=base.y+radius*math.sin(angle),z=base.z},synthetic=true}
            end
            record.infectedAt=now
            table.insert(area.records,record)
            area.created+=1
            Pack.pending+=1
            Pack.noteDeath()
            spread+=1
            pack+=1
        end
        if n>0 then vise.log("Night Fever VI | offscreen infections +"..n.." | awaiting return "..Pack.pending) end
    end
end

-- Teleporting affects only the player's active hold. NPCs stay in their own
-- part of the world, including any hunt or meal already in progress there.
function Pack.track()
    local last=Pack.last
    Pack.last=origin
    if not last or dist2(last,origin)<45^2 then return end
    Pack.depart(last)
    Swim.boats={}
    Bite.tap,Bite.following=nil,{}
    crowd,animals,Pack.history,Pack.patrols,Pack.alerts={},{},{},{},{}
    Pack.pool,Pack.poolIndex,Pack.batch=nil,1,{}
    Pack.seatIndex,Pack.seatNext=0,0
    local a=attacks[player]
    if a then
        if not a.scratch then endHold(player,a)
        elseif not exposed[a.target] and not cases[a.target] then unpin(a.target) end
    end
    if meals[player] then stopMeal(player) end
    attacks[player],rams[player],pendingKey,nextScan=nil,nil,nil,0
    Pack.nextMove=now+0.65
    vise.log("Night Fever VI | teleport | pack stays in place "..pack)
end

-- An unloaded character retains the last valid world position, never an
-- offset from the player. Wait for that area to be streamed back in first.
function Pack.spot(z)
    local p=z.pos
    if not p or now<Pack.nextMove or Pack.job or dist2(p,origin)>95^2 or dist2(p,origin)<1.45^2 then return nil end
    Pack.nextMove=now+0.22
    if z.swimming then return p end
    local buf=buffer.create(64)
    local ok=call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",p.x,p.y,p.z,true,buf,0)
    local q={x=buffer.readf32(buf,0),y=buffer.readf32(buf,4),z=buffer.readf32(buf,8)+0.9}
    if ok and dist2(q,p)<(if z.synthetic then 8^2 else 3^2) and math.abs(q.z-p.z)<2.1 and dist2(q,origin)>1.6^2 then
        return q
    end
    -- The saved position is a fallback only for a previously observed actor.
    z.navMiss=(z.navMiss or 0)+1
    if not z.synthetic and z.navMiss>=8 and dist2(p,origin)<52^2 then return p end
    return nil
end

function Pack.arrive(h,z,p)
    z.pos,z.from,z.stepOrigin,z.source=p,p,nil,nil
    z.boat,z.waterCheck,z.waterAim,z.waterSide=nil,nil,nil,nil
    z.target,z.charge,z.roam,z.vehicle,z.riseAt=nil,nil,nil,nil,nil
    z.guard,z.nextTask,z.lookCar,z.runUntil=0,0,0,0
    z.missing,z.retry,z.paused=nil,nil,true
    if not z.swimming then stopActivity(h,z,true) end
end

-- Allow streaming to recover the original first. Hold exactly one tracked
-- creation request and keep the original case until its replacement is valid.
function Pack.missing(h,z)
    z.paused=true
    if z.phase=="grab" then return end
    z.missing=z.missing or now
    if now-z.missing<2.5 or now<(z.retry or 0) or z.held or attacks[h] or meals[h] then return end
    local q=Pack.spot(z)
    if not q then return end
    local id=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",z.id,q.x,q.y,q.z,0.0)
    z.retry=now+3.5
    if id and id>0 then Pack.job={req=id,old=h,row=z,start=now} end
end

function Pack.addRemote(h,area,r)
    if not exists(h) or model(h)~=r.id or cases[h] or exposed[h] or permanent[h] or h==player
        or call("PED::IS_PED_HUMAN","h->b",h)~=true or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
        or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)~=false then return false end
    local p=pos(h)
    if not p or dist2(p,r.pos)>15^2 then return false end
    if r.wave then
        if Wave.cells[area.key]~=area or Wave.available(area.key)<1 or Wave.reserve<1
            or Wave.tile(p)~=area.key or dist2(p,origin)>95^2 then return false end
        area.used+=1
        Wave.reserve-=1
        Wave.born+=1
    else
        local at=table.find(area.records,r)
        if not at then return false end
        table.remove(area.records,at)
        Pack.pending-=1
    end
    serial+=1
    local z={id=r.id,pos=p,phase="hunt",released=true,turned=now,phaseOffset=serial*1.17,nextTask=0,nextBite=now+0.45,
        biteCount=1,severed={},area=area,hit=now-C.turn,wave=r.wave,site=p}
    cases[h]=z
    if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=z.id else pin(h,z.id) end
    blockEvents(h,z)
    survives(h,z)
    Pack.arrive(h,z,p)
    stain(h,FACE)
    stain(h,CHEST_L)
    if r.wave then
        if Wave.born<=3 or Wave.born%10==0 then
            vise.log("Night Fever VI | wave zombie hunting | cell "..area.key.." | active arrivals "..Wave.born)
        end
    else
        vise.log("Night Fever VI | remote case active | waiting "..Pack.pending)
    end
    return true
end

function Pack.restoreRemote()
    if Pack.pending==0 or Pack.job or now<Pack.nextMove or now<(Pack.nextBirth or 0) then return end
    Pack.nextBirth=now+0.36
    for _,area in ipairs(Pack.regions) do
        if dist2(origin,area.pos)>205^2 then continue end
        for _,r in ipairs(area.records) do
            if now<(r.retry or 0) or dist2(origin,r.pos)>95^2 then continue end
            r.retry=now+2.1
            if r.h and exists(r.h) and ambient(r.h,r.id) and walking(r.h)
                and Pack.addRemote(r.h,area,r) then return end
            local q=Pack.spot(r)
            if not q then return end
            local req=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",r.id,q.x,q.y,q.z,0.0)
            if req and req>0 then Pack.job={req=req,area=area,record=r,start=now} end
            return
        end
    end
end

-- One pin per located case. Hourly reserves have an area but no physical
-- pedestrian yet. Keep these separate from infection and last-seen pins.
Radar.limit=192
Radar.life=45
Radar.designs={
    new={size=0.82,color=0xFFBE39,stock=0x96085F9C},
    hunt={size=0.60,color=0xFF424F,stock=0x333FC632},
    last={size=0.62,color=0xFF6771,stock=0x333FC632},
    site={size=0.64,color=0xFFBE39,stock=0x96085F9C},
    group={size=0.84,color=0xFF5463,stock=0x333FC632},
    reserve={size=0.68,color=0xAE95FF,stock=0x41DD2EAF}
}

function Radar.bridge(f,...)
    if type(f)~="function" then return nil end
    local ok,v=pcall(f,...)
    if ok and type(v)=="number" and v~=0 then return v end
    return nil
end

-- Small, original high-contrast symbols. Shapes distinguish spawns even
-- when the game's colour overrides are unavailable or the map is dark.
function Radar.icon(kind,color)
    local pixels=buffer.create(24*24*4)
    local ink=0xFF000000+color%256*65536+bit32.band(color,0xFF00)+math.floor(color/65536)
    for j=0,23 do
        for i=0,23 do
            local x,y=math.abs(i-11.5),math.abs(j-11.5)
            local r=math.sqrt(x*x+y*y)
            local d=r-7
            if kind=="new" then d=(x+y-9)*0.71
            elseif kind=="site" then d=math.max(math.min(x,y)-1.5,math.max(x,y)-8)
            elseif kind=="last" then d=math.abs(r-6.3)-1.6
            elseif kind=="reserve" then d=math.abs(math.max(x,y)-7)-1.4
            elseif kind=="group" then d=math.min(math.abs(r-8)-1.4,r-3) end
            if d<=1.75 then
                buffer.writeu32(pixels,4*(24*j+i),if d<=0 then ink else 0xFF19111A)
            end
        end
    end
    return buffer.tostring(pixels)
end

function Radar.prepare()
    if Radar.styles then return end
    local game:any=vise.gameui
    local api=game and game.map or {}
    Radar.styles,Radar.rows={},{}
    local row=Radar.bridge(api.row_add,"nfvi_cases",{label="Night Fever"})
    local wave=Radar.bridge(api.row_add,"nfvi_waves",{label="Wave reserves"})
    Radar.rows={cases=row,wave=wave}
    local made=0
    for kind,d in pairs(Radar.designs) do
        local name="nfvi_"..kind
        local sprite=nil
        if api.sprite_add then
            local rgba=Radar.icon(kind,d.color)
            sprite=Radar.bridge(api.sprite_add,name,{width=24,height=24,rgba=rgba,shape="square"})
                or Radar.bridge(api.sprite_add,name,{width=24,height=24,rgba=rgba})
        end
        local category=if kind=="reserve" then wave else row
        local stock=if kind=="group" or kind=="reserve" then 0x001C0047 else 0x00100023
        local style=Radar.bridge(api.style_add,name,{sprite=sprite or stock,
            category=category,size=d.size,sprite_color=if sprite then 0xFFFFFF else d.color,frame_color=0x1A1119})
        if sprite and style then made+=1 end
        Radar.styles[kind]={id=style,sprite=sprite,stock=stock}
    end
    vise.log(string.format("Night Fever VI | map icons %d/6 | filter rows %d",made,(if row then 1 else 0)+(if wave then 1 else 0)))
end

function Radar.rename(pin,words)
    if pin.words==words then return end
    local game:any=vise.gameui
    local old=Radar.labels[pin.words]
    if words and game and game.text_key and game.text_key_release then
        local label=Radar.labels[words]
        if not label then
            local hash=Radar.bridge(game.text_key,words)
            if hash then
                label={hash=hash,refs=0}
                Radar.labels[words]=label
            end
        end
        if label then
            label.refs+=1
            call("MAP::_BLIP_SET_TEXT_BY_HASH","i32,u32->",pin.id,label.hash)
        end
    end
    if old then
        old.refs-=1
        if old.refs==0 then
            if game then pcall(game.text_key_release,old.hash) end
            Radar.labels[pin.words]=nil
        end
    end
    pin.words=words
end

function Radar.remove(k,pin,alreadyGone)
    if not pin then return end
    if not alreadyGone and N.available() then
        local b=buffer.create(4)
        buffer.writei32(b,0,pin.id)
        call("MAP::REMOVE_BLIP","buf->",b)
    end
    Radar.rename(pin,nil)
    Radar.pins[k]=nil
end

function Radar.clear()
    -- A broken pin must never prevent the rest of a session from resetting.
    for k,pin in pairs(Radar.pins) do
        local ok,why=pcall(Radar.remove,k,pin)
        if not ok then
            Radar.pins[k]=nil
            report("marker cleanup",why)
        end
    end
    for _,label in pairs(Radar.labels) do
        if vise.gameui then pcall(vise.gameui.text_key_release,label.hash) end
    end
    Radar.labels={}
    Radar.queue,Radar.cursor,Radar.stats,Radar.pageCount=nil,1,nil,1
    C.mapPage=1
    Radar.reportAt=0
    Pack.nextBlips=0
end

function Radar.unload()
    local api=vise.gameui and vise.gameui.map or {}
    for _,s in pairs(Radar.styles or {}) do
        if s.id and api.style_remove then pcall(api.style_remove,s.id) end
        if s.sprite and api.sprite_remove then pcall(api.sprite_remove,s.sprite) end
    end
    for _,r in pairs(Radar.rows or {}) do
        if api.row_remove then pcall(api.row_remove,r) end
    end
    Radar.styles,Radar.rows=nil,nil
end

-- 20 x 20 wave cells. A square represents a reserve area, never a
-- guessed person. The block under a waypoint expands into its 16 cells.
function Radar.block(k)
    return 1+math.floor((k-1)%20/4)+5*math.floor((k-1)/80)
end

function Radar.center(n,width)
    local cols=20/width
    return {x=-5600+((n-1)%cols+0.5)*560*width,
        y=-4000+(math.floor((n-1)/cols)+0.5)*500*width,z=0}
end

function Radar.focus()
    if call("MAP::IS_WAYPOINT_ACTIVE","->b") then
        local x,y,z=call("MAP::_GET_WAYPOINT_COORDS","->v3")
        if x and y and (x~=0 or y~=0) then return {x=x,y=y,z=z or 0},true end
    end
    return origin,false
end

function Radar.reserves(list,focus)
    local total,blocks=0,{}
    if not C.mapReserve or Wave.reserve<=0 then return 0 end
    local detail=Radar.block(Wave.tile(focus))
    for k=1,400 do
        local n=Wave.available(k)
        if n<=0 then continue end
        total+=n
        local region=Radar.block(k)
        if region==detail then
            local cell=Wave.cells[k]
            local p=if cell and cell.model then cell.pos else Radar.center(k,1)
            table.insert(list,{key="c"..k,p=p,kind="reserve",n=n,
                words="Wave area "..k.."  /  "..n.." in reserve"})
        else
            blocks[region]=(blocks[region] or 0)+n
        end
    end
    for region,n in pairs(blocks) do
        table.insert(list,{key="b"..region,p=Radar.center(region,4),kind="reserve",n=n,
            words="Wave region "..region.."  /  "..n.." in reserve"})
    end
    return total
end

function Radar.identify(record)
    if not record.mapId then
        Radar.nextKey=(Radar.nextKey or 0)+1
        record.mapId=Radar.nextKey
    end
    return record.mapId
end

function Radar.snapshot()
    local focus,waypoint=Radar.focus()
    local ranked,list,overflow,sites={},{},{},{}
    local recent,total=0,0
    local function locate(z,p,h,kind,words,t)
        if not p then return end
        local id=Radar.identify(z)
        local fresh=t and t<=now and now-t<Radar.life
        if fresh then recent+=1 end
        total+=1
        local row={key="z"..id,index=id,p=p,h=h,model=z.id,kind=kind,words=words,n=1,
            d=dist2(p,focus),fresh=fresh or false}
        if fresh and kind~="last" then row.kind="new" end
        table.insert(ranked,row)
        if fresh and C.mapSites and z.site and dist2(z.site,p)>14^2 then
            table.insert(sites,{key="s"..id,kind="site",p=z.site,n=0,t=t,words="Recent infection site"})
        end
    end
    for h,z in pairs(cases) do
        if not z.pos then continue end
        local t=z.turned or z.hit
        local words=if z.phase=="grab" then "Bite in progress"
            elseif z.phase=="turn" then "Turning"
            elseif t and now-t<Radar.life then (if z.wave then "New wave zombie" else "Newly infected")
            else "Zombie"
        if z.missing or z.away then
            locate(z,z.pos,nil,"last","Zombie  /  last seen",nil)
        else
            if not z.site and t then z.site=z.pos end
            locate(z,z.pos,h,if z.phase=="hunt" then "hunt" else "new",words,t)
        end
    end
    for h,z in pairs(exposed) do
        if not cases[h] then
            locate(z,z.pos,h,"new",if z.corpse then "Reviving" else "Scratched  /  incubating",nil)
        end
    end
    for _,area in ipairs(Pack.regions) do
        for _,r in ipairs(area.records) do
            local t=r.infectedAt
            local fresh=t and now-t<Radar.life
            locate(r,r.pos,nil,if fresh then "new" else "last",
                if fresh then "New offscreen infection" else "Offscreen infection",t)
        end
    end
    -- The first page promotes recent cases. A waypoint instead prioritizes
    -- the street being inspected. Stable ties stop map pins flickering.
    Radar.pageCount=math.max(1,math.ceil(total/Radar.limit))
    C.mapPage=math.clamp(C.mapPage,1,Radar.pageCount)
    if Radar.pageCount>1 then
        table.sort(ranked,function(a,b)
            if not waypoint and a.fresh~=b.fresh then return a.fresh end
            if a.d~=b.d then return a.d<b.d end
            return a.index<b.index
        end)
    end
    local first=1+(C.mapPage-1)*Radar.limit
    local exact=0
    for i,row in ipairs(ranked) do
        if i>=first and i<first+Radar.limit then
            table.insert(list,row)
            exact+=1
        else
            local k=Radar.block(Wave.tile(row.p))
            local g=overflow[k]
            if not g then
                g={key="g"..k,p=row.p,kind="group",n=0,oldest=row.index}
                overflow[k]=g
            end
            if row.index<g.oldest then g.p,g.oldest=row.p,row.index end
            g.n+=1
        end
    end
    for _,g in pairs(overflow) do
        g.words=g.n.." more infected in this area"
        table.insert(list,g)
    end
    table.sort(sites,function(a,b) return a.t>b.t end)
    for i=1,math.min(16,#sites) do table.insert(list,sites[i]) end
    local reserves=Radar.reserves(list,focus)
    Radar.stats={total=total,exact=exact,recent=recent,reserves=reserves,waypoint=waypoint}
    return list
end

-- Limit native calls per frame even if a whole city has just changed.
function Radar.place(row)
    local pin=Radar.pins[row.key]
    local h=row.h
    if h and (not exists(h) or model(h)~=row.model) then
        h=nil
        row.kind,row.words="last","Infected  /  last seen"
    end
    if pin and (pin.h~=h or pin.kind~=row.kind) then
        Radar.remove(row.key,pin)
        pin=nil
    end
    if pin and not h and dist2(pin.p,row.p)>1 then
        if call("MAP::SET_BLIP_COORDS","i32,v3->b",pin.id,row.p.x,row.p.y,row.p.z) then
            pin.p=row.p
        else
            Radar.remove(row.key,pin)
            pin=nil
        end
    end
    if pin and now>=pin.check then
        pin.check=now+8
        local x,y,z=call("MAP::GET_BLIP_COORDS","i32->v3",pin.id)
        if x==0 and y==0 and z==0 and (row.p.x~=0 or row.p.y~=0)
            and call("MAP::DOES_BLIP_EXIST","i32->b",pin.id)==false then
            Radar.remove(row.key,pin,true)
            pin=nil
        end
    end
    if not pin then
        local kind=row.kind
        local s=Radar.styles[kind]
        local d=Radar.designs[kind]
        local style=s.id or 0x85C4987B
        local id=nil
        if h then
            id=call("MAP::BLIP_ADD_FOR_ENTITY","u32,h,u32,i32,v3,b->i32",style,h,0,0,0,0,0,false)
        end
        if type(id)~="number" or id<=0 then
            h=nil
            id=call("MAP::BLIP_ADD_FOR_COORDS","u32,v3->i32",style,row.p.x,row.p.y,row.p.z)
        end
        if type(id)~="number" or id<=0 then
            if now>=(Radar.warn or 0) then
                vise.log("Night Fever VI | map waiting for a marker slot")
                Radar.warn=now+30
            end
            return
        end
        if not s.id then
            call("MAP::SET_BLIP_SPRITE","i32,u32,b->",id,s.sprite or s.stock,true)
            call("HUD::SET_BLIP_SCALE","i32,f32->b",id,d.size)
        end
        if not s.sprite then
            call("MAP::_BLIP_OVERRIDE_COLOUR","i32,b,u32->b",id,true,d.stock)
        end
        pin={id=id,h=h,p=row.p,kind=kind,check=now+5+id%5}
        Radar.pins[row.key]=pin
    end
    pin.n=row.n
    Radar.rename(pin,row.words)
end

function Radar.refresh()
    if not C.mapBlips then
        if Radar.queue or next(Radar.pins) or Radar.stats then Radar.clear() end
        return
    end
    if not origin then return end
    if not Radar.queue then
        if now<(Pack.nextBlips or 0) then return end
        Pack.nextBlips=now+0.55
        local list=Radar.snapshot()
        local keep,work={},{}
        if #list>0 then Radar.prepare() end
        for _,row in ipairs(list) do keep[row.key]=true end
        for key in pairs(Radar.pins) do
            if not keep[key] then table.insert(work,{key=key,remove=true}) end
        end
        for _,row in ipairs(list) do
            local pin=Radar.pins[row.key]
            if not pin or pin.kind~=row.kind or pin.h~=row.h or pin.words~=row.words
                or now>=pin.check or (not row.h and dist2(pin.p,row.p)>1) then
                table.insert(work,row)
            end
        end
        Radar.queue,Radar.cursor=work,1
    end
    local work=Radar.queue
    for i=Radar.cursor,math.min(#work,Radar.cursor+9) do
        local row=work[i]
        if row.remove then
            Radar.remove(row.key,Radar.pins[row.key])
        else
            Radar.place(row)
        end
        Radar.cursor+=1
    end
    if Radar.cursor>#work then
        Radar.queue=nil
        local s=Radar.stats
        if s.total+s.reserves>0 and now>=(Radar.reportAt or 0) then
            Radar.reportAt=now+25
            local pins=0
            for _ in pairs(Radar.pins) do pins+=1 end
            vise.log(string.format("Night Fever VI | map %d pins | %d located | %d recent | %d in reserve",
                pins,s.total,s.recent,s.reserves))
        end
    end
end

-- Map updates are optional. Keep advancing bite holds, turns and AI even
-- when VISE cannot draw the current set of markers. Rebuild on the next pass.
function Pack.blips()
    if not Radar.queue and C.mapBlips and now<(Pack.nextBlips or 0) then return end
    local ok,why=pcall(Radar.refresh)
    if not ok then
        Radar.queue,Radar.cursor=nil,1
        Pack.nextBlips=now+2
        report("map retry",why)
    end
end

function Pack.finish()
    local job=Pack.job
    if not job then return end
    local status,h=call("VISE::_CREATE_RESULT","u32->i32,h",job.req)
    if status==1 and now-job.start<12 then return end
    call("VISE::_CREATE_RELEASE","u32->b",job.req)
    Pack.job=nil
    if job.area then
        if status==2 and exists(h) and not Pack.addRemote(h,job.area,job.record) and not cases[h] and h~=player then
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h))
        end
        return
    end
    local old,z=job.old,job.row
    if status~=2 or not exists(h) or h==player or model(h)~=z.id or cases[h] or exposed[h]
        or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
    local p=pos(h)
    if not p or cases[old]~=z or not z.missing or (exists(old) and model(old)==z.id)
        or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)~=false then
        -- A late result never takes the original's place.
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h))
        return
    end
    release(old,z)
    z.wet,z.breathLimit,z.airCheck=nil,nil,nil
    z.flags,z.checkFlags,z.oldMax,z.health,z.blockedByUs,z.rate=nil,nil,nil,nil,nil,nil
    z.keepUntil,z.nextInterrupt,z.exitAfter,z.hideFallback=nil,nil,nil,nil
    cases[h]=z
    if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=z.id else pin(h,z.id) end
    blockEvents(h,z)
    survives(h,z)
    Pack.arrive(h,z,p)
    if C.blood then
        stain(h,FACE)
        stain(h,CHEEK)
        stain(h,CHEST_L)
    end
    vise.log("Night Fever VI | restored at last known location")
end

local function updateCases(scan)
    -- The simulation clock MUST advance every tick: doubling, zombie
    -- growth, outbreak date and incubation all key off gameMinute.
    -- (Previously advanceClock only ran on scratch/incubation paths, so
    -- gameMinute froze at 0 and the pack never grew.)
    advanceClock()
    processPendingSever()
    handleAttacks()
    movePieces(false)
    feedGround()
    if scan then incubate() end
    local batch=Pack.slice("guard",7,true)
    for h,z in pairs(cases) do
        if z.away and dist2(origin,z.pos)>110^2 and now<(z.horizonCheck or 0) then
            if not batch[h] or not z.health or z.missing or not exists(h) or (hp(h) or z.health)>=z.health then continue end
            z.horizonCheck=0
        end
        local far=dist2(origin,z.pos)>150^2
        if far and z.phase~="grab" and not z.held and not attacks[h] and not meals[h] then
            z.away,z.paused=true,true
            if not batch[h] or now<(z.horizonCheck or 0) then continue end
            z.horizonCheck=now+1.8
            if exists(h) and model(h)==z.id and call("PED::IS_PED_A_PLAYER","h->b",h)==false then
                z.missing=nil
                if ((hp(h) or 1)<=0 and not C.headshots) or not survives(h,z) then
                    permanent[h]={id=z.id,at=now}
                    release(h,z)
                elseif z.wave and dist2(origin,z.pos)>250^2 and Wave.live>=64 then
                    -- Only generated wave actors may be streamed out at
                    -- high load. Keep the case until the engine unloads it.
                    unpin(h)
                else
                    retain(h,z.id,z)
                end
            else
                z.missing=z.missing or now
                if z.wave and now-z.missing>=3 and not exists(h) then
                    local district=Wave.visit(z.pos,z.id)
                    district.returned+=1
                    Wave.reserve+=1
                    release(h,z)
                    continue
                end
                z.horizonCheck=now+0.85
            end
            continue
        end
        if z.away then
            if not batch[h] then continue end
            z.away,z.returned,z.guard,z.keepUntil=nil,true,0,nil
            if z.wave and not pinned[h] and exists(h) and ambient(h,z.id) then pin(h,z.id) end
            Pack.resume(z)
        end
        local due=z.phase=="turn" and not z.released and now>=z.hit+0.88
        if not due and not z.held and (not batch[h] or (not scan and now<(z.guard or 0))) then
            -- Check health on every frame while the zombie is loaded.
            if not C.headshots or z.missing or not z.health or (not batch[h] and dist2(origin,z.pos)>40^2)
                or not exists(h) or (hp(h) or z.health)>=z.health then continue end
        end
        z.guard=now+0.12
        if not exists(h) then
            Pack.missing(h,z)
            continue
        end
        local currentModel=model(h)
        if not currentModel then
            z.paused=true
            continue
        end
        if currentModel~=z.id and (z.missing or z.returned or dist2(origin,z.pos)>68^2) then
            Pack.missing(h,z)
            continue
        end
        if z.missing or z.returned then
            z.returned=nil
            z.missing,z.checkFlags,z.keepUntil,z.nextTask=nil,nil,nil,0
            if z.oldMax and z.health and call("ENTITY::GET_ENTITY_MAX_HEALTH","h,b->i32",h,false)==z.oldMax then
                call("ENTITY::SET_ENTITY_MAX_HEALTH","h,i32->",h,z.health)
            end
            blockEvents(h,z)
        end
        if currentModel~=z.id or h==player or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
            or (not pinned[h] and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false)
            or not survives(h,z) then
            release(h,z)
            continue
        end
        if not ambient(h,z.id) then
            if z.riseAt and now<z.riseAt then z.paused=true
            else release(h,z) end
            continue
        end
        local p=pos(h)
        retain(h,z.id,z)
        if not p or (p.x==0 and p.y==0 and p.z==0 and dist2(origin,p)>100^2) then
            z.paused=true
            continue
        end
        z.pos=p
        if z.phase=="grab" then continue end
        local riding=preventCar(h,z)
        if not riding and due and not z.held then finishHit(h,z) end
        local limp=call("PED::IS_PED_RAGDOLL","h->b",h)
        local rising=call("TASK::IS_PED_GETTING_UP","h->b",h)
        local swimming=not riding and (call("PED::IS_PED_SWIMMING","h->b",h)==true or
            call("PED::IS_PED_SWIMMING_UNDER_WATER","h->b",h)==true)
        Swim.protect(h,z,swimming)
        if swimming~=(z.swimming or false) then
            Bite.following[h]=nil
            z.waterAim,z.waterCheck,z.walkCheck,z.detourUntil=nil,nil,nil,nil
            z.roam,z.target,z.vehicle,z.charge,z.runUntil,z.nextTask=nil,nil,nil,nil,0,0
            if swimming and pose and pose.clear then pcall(pose.clear,h) end
            if swimming and not z.loggedSwim then
                z.loggedSwim=true
                vise.log("Night Fever VI | swimmer active")
            end
        end
        z.swimming=swimming
        z.paused=riding or limp or rising or (not swimming and call("PED::IS_PED_ON_FOOT","h->b",h)~=true)
        if not swimming and not z.paused and not z.held and not meals[h] and not rams[h] and not attacks[h] then
            stopActivity(h,z,false)
        end
        Pack.checkWalk(h,z)
        if z.stainAt and now>=z.stainAt then
            z.stainAt=nil
            local src=z.mouth
            if src and (src==player or cases[src]) and exists(src) then
                stain(src,FACE)
                stain(src,CHEEK)
                stain(src,0x2222B503)
            end
            z.mouth=nil
            stain(h,FACE)
            stain(h,CHEST_L)
        end
        if not z.paused and not swimming and (z.phase=="hunt" or z.stepOrigin) then
            local cycle=now*(3.18+0.25*math.sin(z.phaseOffset))+z.phaseOffset
            -- Keep the uneven shuffle above the movement floor. At very
            -- low rates the game stalls and repeatedly requests new routes.
            local rate=math.max(0.62,0.93+0.10*math.sin(cycle)-0.32*math.max(0,math.cos(cycle))^6)
            if C.sprint and (z.runUntil or 0)>now and not attacks[h] and not meals[h] then
                rate=1.55+0.10*math.sin(2*cycle)-0.25*math.max(0,math.cos(2*cycle))^4
            end
            if now<(z.strideUntil or 0) then rate=math.max(rate,1.15) end
            z.rate=call("PED::SET_PED_MOVE_RATE_OVERRIDE","h,f32->",h,rate)
        elseif z.rate then
            call("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE","h->",h)
            z.rate=nil
        end
        -- Zombie flavor: drunk-shamble movement clipset (applied once per
        -- zombie) and periodic groans while hunting near the player.
        -- pcall-wrapped: flavor cosmetics must never kill the main tick
        -- (bare `joaat` is nil in this scope - it is vise.joaat here).
        local flavorOk,flavorErr=pcall(function()
            if not z.clip then
                z.clip=optionalNative("PED::SET_PED_MOVEMENT_CLIPSET","h,u64->",h,vise.joaat("move_m@drunk@a")) or true
            end
            if z.phase=="hunt" and not swimming and now>=(z.nextGroan or 0) then
                z.nextGroan=now+5+(math.floor((z.phaseOffset or 0)*7)%9)
                local gp=pos(player)
                if type(gp)=="table" and gp.x and dist2(gp,p)<16900 then
                    if not Pack.groanBank then Pack.groanBank=optionalNative("AUDIO::REQUEST_SCRIPT_AUDIO_BANK","u64->",vise.joaat("SPEECH")) or true end
                    local names={"GENERIC_PAIN_MED","GENERIC_PAIN_HIGH","GENERIC_DIE_MED","GENERIC_DIE_HIGH"}
                    optionalNative("AUDIO::PLAY_SOUND_FROM_ENTITY","u64,u64,h->",vise.joaat(names[(math.floor(now)+math.floor(z.phaseOffset or 0))%4+1]),vise.joaat("SPEECH"),h)
                end
            end
        end)
        if not flavorOk and not Pack.flavorLogged then
            Pack.flavorLogged=true
            vise.log("Night Fever VI | zombie flavor error | "..tostring(flavorErr))
        end
        if z.phase=="turn" then
            if not z.pooled and now-z.hit>=1.18 then
                z.pooled=true
                drip({x=p.x,y=p.y,z=p.z-0.61},0.54)
            end
            if not z.pooled2 and now-z.hit>=C.turn*0.62 then
                z.pooled2=true
                drip({x=p.x,y=p.y,z=p.z-0.61},0.40)
            end
            if z.paused or z.held then
                z.at=math.max(z.at,now+0.74)
            elseif now>=z.at then
                z.phase="hunt"
                if not z.natural and not z.counted then Pack.noteDeath() end
                z.counted=true
                z.stepOrigin=nil
                z.source=nil
                z.from=nil
                z.turned=now
                z.nextTask=0
                z.nextBite=now+0.35
                nextScan=0
                if not swimming then stopActivity(h,z,true) end
                survives(h,z)
                alarm(h,p)
                sound("idle_short_1",p,false)
                if z.mine then
                    message,untilTime="Turned. Your zombie is hunting.",now+2
                end
            elseif z.stepOrigin and not swimming then
                local d=dist2(p,z.stepOrigin)
                if now-z.stepTime>1.26 and not z.retried and d<0.28^2 and now+1.0<z.at then
                    -- A wall or table can block a straight retreat. Try one
                    -- short sidestep, then let the turn finish in place.
                    z.retried=true
                    if exists(z.source) and (z.source==player or cases[z.source]) then
                        local side=if math.sin(z.phaseOffset)>0 then -1 else 1
                        call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",
                            h,z.source,2.2*side,1.8,0.0,0.95,1550,0)
                    end
                end
                if not z.drip1 and d>0.63^2 then
                    z.drip1=true
                    drip({x=p.x,y=p.y,z=p.z-0.70},0.16)
                elseif not z.drip2 and d>1.52^2 then
                    z.drip2=true
                    drip({x=p.x,y=p.y,z=p.z-0.70},0.11)
                end
            end
        end
    end
    Pack.routeWaiting()
    Pack.finish()
    Wave.clock()
    Pack.remote()
    Pack.blips()
    Pack.restoreRemote()
    countPack()
    Wave.spawn()
end

-- A single shared snapshot per scan. Filter distant peds before running AI
-- checks. In a very crowded pool, also ask VISE for the closest local ped.
-- A human who dies in free roam occupies one outbreak slot while down.
-- Headshot deaths of already infected peds stay final for this ped's lifetime.
local function noticeBody(h,p,vehicle)
    if exposed[h] and exposed[h].corpse and vehicle then
        exposed[h].car=vehicle
        return
    end
    if not C.riseDead or exposed[h] or cases[h] or pack+exposedCount>=C.cap
        or dist2(origin,p)>C.bodies^2 or not exists(h) or h==player
        or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
        or call("PED::IS_PED_HUMAN","h->b",h)~=true
        or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then return end
    local id=model(h)
    if not id or protected[string.upper(tostring(id))] or (permanent[h] and permanent[h].id==id) then return end
    Pack.noteDeath()
    if headshot(h,true) then
        permanent[h]={id=id,at=now}
        return
    end
    pin(h,id)
    if not vehicle and call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h) then vehicle=Pack.seat(h,nil) end
    exposed[h]={id=id,corpse=true,pos=p,car=vehicle,health=math.max(100,call("ENTITY::GET_ENTITY_MAX_HEALTH","h,b->i32",h,false) or 100),
        wake=now+3.4}
    exposedCount+=1
end

-- Collect vessels from the existing vehicle page. No extra world snapshots,
-- no interaction tasks on passengers and no attempt to enter a seat.
function Swim.observe(v,id,p)
    if not call("ENTITY::IS_ENTITY_IN_WATER","h->b",v) or call("ENTITY::IS_ENTITY_DEAD","h->b",v)~=false then
        Swim.boats[v]=nil
        return
    end
    local occupied=false
    local seats=math.clamp(call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS","h->i32",v) or 3,0,8)
    for i=-1,seats-1 do
        local person=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,i)
        if exists(person) then
            if person==player or call("PED::IS_PED_A_PLAYER","h->b",person)
                or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",person) then
                Swim.boats[v]=nil
                return
            end
            if not cases[person] and not Pack.dead(person) and call("PED::IS_PED_HUMAN","h->b",person) then occupied=true end
        end
    end
    Swim.boats[v]={id=id,p=p,occupied=occupied,seen=now}
end

function Swim.refresh()
    for v,b in pairs(Swim.boats) do
        local p=if now-b.seen<=5 and exists(v) and model(v)==b.id then pos(v) else nil
        if not p or dist2(origin,p)>120^2 or not call("ENTITY::IS_ENTITY_IN_WATER","h->b",v)
            or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)~=false or call("ENTITY::IS_ENTITY_DEAD","h->b",v)~=false then
            Swim.boats[v]=nil
        else
            b.p=p
        end
    end
end

function Swim.pick(src,z)
    local chosen,best=nil,math.huge
    for v,b in pairs(Swim.boats) do
        if v==z.avoidBoat and now<(z.avoidUntil or 0) then continue end
        local d=dist2(z.pos,b.p)
        local radius=if z.swimming then 82 elseif b.occupied then 46 else 28
        if v==z.boat then radius+=9 end
        if d>radius^2 or math.abs(z.pos.z-b.p.z)>(if z.swimming then 24 else 5.5) then continue end
        local rank=d*(if v==z.boat then 0.70 else 1)+(if b.occupied then 0 else 12000)
        if rank<best then chosen,best=v,rank end
    end
    if not chosen or not exists(chosen) then return nil end
    local b=Swim.boats[chosen]
    if model(chosen)~=b.id then Swim.boats[chosen]=nil; return nil end
    if z.boat~=chosen then
        -- Look at the near edge above the waterline, not through the hull.
        local k=math.min(0.6,3/math.max(1,math.sqrt(dist2(z.pos,b.p))))
        local near={x=b.p.x+(z.pos.x-b.p.x)*k,y=b.p.y+(z.pos.y-b.p.y)*k,z=b.p.z+0.7}
        if not sight(src,chosen,z.pos,near) then
            z.avoidBoat,z.avoidUntil=chosen,now+1.6
            return nil
        end
    end
    return chosen
end

-- The engine chooses the entry point and handles buoyancy. Always pursue
-- a live handle so a moving vessel cannot leave a stale waypoint behind.
function Swim.pursue(src,z,prey)
    local boat=if not prey and next(Swim.boats) then Swim.pick(src,z) else nil
    local wetPrey=prey and crowd[prey] and crowd[prey].wet
    if not boat and not z.swimming and not wetPrey then
        if z.waterAim or z.boat then
            z.boat,z.waterAim,z.waterCheck,z.target,z.nextTask=nil,nil,nil,nil,0
        end
        return false
    end
    local target=prey or boat
    if z.waterAim~=(target or true) then
        z.waterAim,z.nextTask,z.waterSide=target or true,0,if math.sin(z.phaseOffset)<0 then -1 else 1
        if not z.swimming and not z.walkCheck then z.walkCheck={pos=z.pos,at=now+2.2} end
    end
    z.boat,z.target,z.vehicle,z.roam,z.charge,z.runUntil=boat,prey,nil,nil,nil,0
    Bite.following[src]=nil
    -- Water has no pedestrian navmesh to reroute a blocked swim. Alternate
    -- a short paddle to the side with a fresh pursuit or free swim.
    local blocked=false
    if z.swimming then
        local r=z.waterCheck
        if not r then
            z.waterCheck={p=z.pos,at=now+2.25}
        elseif now>=r.at then
            blocked=dist2(r.p,z.pos)<0.55^2
            r.p,r.at=z.pos,now+2.25
            if blocked then z.waterSide=-(z.waterSide or 1); z.nextTask=0 end
        end
    end
    if now<z.nextTask then return true end
    if boat and z.swimming and (blocked or dist2(z.pos,Swim.boats[boat].p)<5.5^2) then
        -- Swim alongside the hull. Change sides when the route is obstructed.
        local side=z.waterSide or 1
        z.waterAlong=-(z.waterAlong or 1)
        call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",
            src,boat,side*2.6,z.waterAlong*2.1,0,2.4,2150,0)
        z.nextTask=now+1.8
    elseif not target or blocked then
        call("TASK::TASK_WANDER_SWIM","h,f32->",src,1.0)
        z.nextTask=now+(if blocked then 0.8 else 4)
    else
        call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,target,2400,if boat then 1.5 else 0.95,
            if z.swimming then 2.8 elseif C.sprint then C.sprintSpeed else 4.4)
        z.nextTask=now+1.65
    end
    return true
end

-- Some dead occupants are still in the vehicle's seat list but absent
-- from the pedestrian snapshot. Check a few cars each frame, including
-- wrecks. No doors are touched until resurrection succeeds.
function Pack.scanSeats()
    local bodies=C.riseDead and pack+exposedCount<C.cap
    local traffic=City.live and Pack.ob and not Pack.ob.cobalt and not Pack.ob.collapse
    local seek=next(cases)~=nil
    if (not bodies and not traffic and not seek) or now<(Pack.seatNext or 0) then return end
    local kind=World.POOL_VEHICLE
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",kind) or 0
    local i=Pack.seatIndex or 0
    if i>=total then i=0 end
    for index=i,math.min(i+2,total-1) do
        local v=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",kind,index)
        if not exists(v) or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true then continue end
        local p=pos(v)
        if not p or dist2(p,origin)>C.bodies^2 or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)~=false then continue end
        local id=model(v)
        if not id then continue end
        if not call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id) then
            if seek and call("VEHICLE::IS_THIS_MODEL_A_BOAT","u64->b",id) then Swim.observe(v,id,p) end
            continue
        end
        if not (bodies or traffic) then continue end
        local driver,blocked=nil,false
        for seat=-1,2 do
            local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,seat)
            if h==player or cases[h] or feedingOn[h] or Doors.claims[h] then
                blocked=true
            elseif exists(h) then
                if Pack.dead(h) then
                    if bodies then noticeBody(h,pos(h) or p,v) end
                elseif seat==-1 then driver=h end
            end
        end
        if traffic and driver and not blocked then City.evacuate(v,p,driver) end
    end
    Pack.seatIndex=i+3
    if Pack.seatIndex>=total then Pack.seatIndex,Pack.seatNext=0,now+0.22 end
end

local function scanCrowd(scan)
    if scan then
        if next(Swim.boats) then Swim.refresh() end
        for _,list in ipairs({crowd,animals,Pack.patrols}) do
            for h,v in pairs(list) do
                if not v.seen or now-v.seen>1.15 or cases[h] or not exists(h) then list[h]=nil end
            end
        end
    end
    Pack.scanSeats()
    -- Read a page immediately from a fresh same-thread snapshot. Advance
    -- the cursor across the full pool even when its first 256 are infected.
    if not scan and not Pack.pool then return end
    local kind=World.POOL_PED
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",kind) or 0
    local start=if Pack.pool and Pack.poolIndex<total then Pack.poolIndex else 0
    local stop=math.min(total,start+18)
    Pack.pool,Pack.poolIndex=stop<total,stop
    local hunting=pack>turning
    local radius=if hunting or #incidents>0 then C.release else C.biteReach+3
    if C.riseDead then radius=math.max(radius,C.bodies) end
    for h,row in pairs(permanent) do
        if not exists(h) or model(h)~=row.id or (now>row.at+2.0 and (hp(h) or 0)>0
            and call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)==false) then permanent[h]=nil end
    end
    for i=start,stop-1 do
        local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",kind,i)
        if not h then continue end
        crowd[h],animals[h],Pack.patrols[h]=nil,nil,nil
        if h==player or cases[h] or feedingOn[h] or Doors.claims[h] or not exists(h) then continue end
        local p=pos(h)
        if not p or dist2(origin,p)>radius^2 then continue end
        if Pack.dead(h) then
            noticeBody(h,p)
        elseif not (exposed[h] and exposed[h].wake) and (walking(h) or (hunting and
            (call("PED::IS_PED_SWIMMING","h->b",h) or call("PED::IS_PED_SWIMMING_UNDER_WATER","h->b",h)))) then
            local id=ambient(h)
            if id then
                local v={id=id,pos=p,wet=call("PED::IS_PED_SWIMMING","h->b",h)==true
                    or call("PED::IS_PED_SWIMMING_UNDER_WATER","h->b",h)==true,seen=now}
                crowd[h]=v
                if City.units[h] then continue end
                if C.police and call("PED::_IS_PED_A_COP","h->b",h) then
                    City.officer=id
                    Pack.policeCooldown=Pack.policeCooldown or {}
                    v.respondAt=Pack.policeCooldown[h]
                    Pack.patrols[h]=v
                elseif not v.wet then
                    Pack.history[h]=v
                    Wave.visit(p,id)
                end
            elseif hunting and C.animals and walking(h) and call("PED::IS_PED_HUMAN","h->b",h)==false
                and call("PED::IS_PED_A_PLAYER","h->b",h)==false
                and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false then
                local animalId=model(h)
                if animalId then animals[h]={id=animalId,pos=p,animal=true,seen=now} end
            end
        end
    end
end

local function pickVictim(pressed,scratch)
    local range=if scratch then C.reach else C.biteReach
    if pressed then
        local near = World.get_nearest_ped(origin, range, player)
        if near and not feedingOn[near] and not Doors.claims[near] and not cases[near] and exists(near) then
            local id, p = ambient(near), pos(near)
            if id and p and walking(near) then crowd[near] = {id=id, pos=p} end
        end
    end
    local best, score = nil, math.huge
    for h, v in pairs(crowd) do
        if not v.wet and not cases[h] and not feedingOn[h] and not Doors.claims[h] and (not scratch or not exposed[h])
            and (pack+exposedCount<C.cap or exposed[h]) and dist2(origin,v.pos) <= (range+3.0)^2 and exists(h) then
            local p = pos(h)
            if p and dist2(origin,p) < score and math.abs(origin.z-p.z)<=0.55
                and (if scratch then contact(player,origin,h,p,C.reach) else Bite.reachable(player,origin,h,p))
                and ambient(h,v.id) and walking(h) then
                v.pos = p
                best, score = h, dist2(origin,p)
            end
        end
    end
    return best
end

-- The player can maul an already-turning or turned victim. Repeated
-- mauling is what tears limbs off (see severLimb).
local function pickMaulTarget()
    local best, score = nil, math.huge
    for h,z in pairs(cases) do
        if h~=player and not z.held and not z.paused and not z.missing and not rams[h] and not meals[h] and not attacks[h]
            and z.phase~="grab" and dist2(origin,z.pos)<5^2 and exists(h) then
            local p=pos(h)
            if p and dist2(origin,p)<score and Bite.reachable(player,origin,h,p)
                and ambient(h,z.id) and walking(h) then
                z.pos=p
                best,score=h,dist2(origin,p)
            end
        end
    end
    return best
end

-- Work in metres in the car's current local frame. Body bounds are packed
-- XYZ floats on 1.0.2.1. Recompute at contact so a moving car can evade a hit.
local function panel(src,p,v,expected)
    if not exists(v) or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true
        or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)~=false
        or call("ENTITY::IS_ENTITY_DEAD","h->b",v)~=false
        or (call("ENTITY::GET_ENTITY_SPEED","h->f32",v) or 100)>2.8 then return end
    local id=model(v)
    if not id or (expected and id~=expected) or call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id)~=true then return end
    local x,y,z=call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS","h,v3->v3",v,p.x,p.y,p.z)
    if type(x)~="number" or type(y)~="number" or type(z)~="number" or math.abs(z)>1.45 then return end
    local localX,localY=tonumber(x),tonumber(y)
    if not localX or not localY then return end
    local lo,hi=buffer.create(64),buffer.create(64)
    if not call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX","h,buf,buf->",v,lo,hi) then return end
    local x0,x1=buffer.readf32(lo,0),buffer.readf32(hi,0)
    local y0,y1=buffer.readf32(lo,4),buffer.readf32(hi,4)
    local top=buffer.readf32(hi,8)
    if not (x0< -0.42 and x1>0.42 and x1-x0<4 and y0< -0.8 and y1>0.8 and y1-y0<10 and top>0 and top<3) then return end
    local u,w=math.clamp(localX,x0,x1),math.clamp(localY,y0,y1)
    local dx,dy=localX-u,localY-w
    if math.abs(dx)+math.abs(dy)<0.001 then
        -- A mirror can extend the bounds past the actual door.
        if math.abs(localX)>x1*0.69 then dx=math.sign(localX)*0.06
        elseif math.abs(localY)>y1*0.7 then dy=math.sign(localY)*0.06 else return end
    end
    local side=math.abs(dx)>math.abs(dy)
    local nx,ny=if side then math.sign(dx) else 0,if side then 0 else math.sign(dy)
    local part=if side then "bodyshell" elseif ny>0 then "bonnet" else "boot"
    local height=math.min(z+0.37,top*(if side then 0.45 else 0.29))
    if height<z-0.38 then return end
    local a,b,c=call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS","h,v3->v3",v,
        u-nx*0.064,w-ny*0.064,height)
    if not c then return end
    local d=math.sqrt((p.x-a)^2+(p.y-b)^2)
    if d<0.02 or d>16 or math.abs(c-p.z)>0.76 then return end
    local tx,ty=(a-p.x)/d,(b-p.y)/d
    if src==player and (not aim or tx*aim.x+ty*aim.y<0.42) then return end
    if not sight(src,v,p,{x=a,y=b,z=c},true) then return end
    local length=y1-y0
    local centre=(y1+y0)*0.5
    local window=if side then (if nx<0 then 0 else 1)+(if w<centre-0.075*length then 2 else 0)
        elseif ny>0 then 6 else 7
    return {v=v,id=id,d=d,x=a,y=b,z=c,tx=tx,ty=ty,part=part,window=window,
        lx=localX,ly=localY,x0=x0,x1=x1,y0=y0,y1=y1,centre=centre,length=length,
        lean=math.clamp(44+(p.z+0.35-c)*38,38,62)}
end
local function findPanel(src,p,range)
    local ahead=if src==player then 0.85 else 0
    local where={x=p.x+ahead*(if aim then aim.x else 0),y=p.y+ahead*(if aim then aim.y else 0),z=p.z}
    local v=World.get_nearest_vehicle(where,range+3.3)
    local q=if v then panel(src,p,v) else nil
    if q and q.d<=range and (src==player or not C.spread) then return q end
    if q and q.d>range then q=nil end
    local function occupied(t)
        if not t or (call("ENTITY::GET_ENTITY_SPEED","h->f32",t.v) or 99)>1.0 then return false end
        for seat=0,3 do if Doors.occupant(t,seat) then return true end end
        return false
    end
    if occupied(q) then return q end
    if v then
        local alt=World.get_nearest_vehicle(where,range+3.3,v)
        local other=if alt then panel(src,p,alt) else nil
        if other and other.d<=range and (not q or occupied(other)) then return other end
    end
    return q
end
local function beginRam(src,q)
    if not q or not C.cars or attacks[src] or rams[src] or meals[src] or not walking(src) then return false end
    local z=cases[src]
    if src==player then
        if now<ready then return false end
        ready=now+1.22
        pendingKey=nil
    elseif z and not z.held and z.phase=="hunt" then
        z.target,z.runUntil,z.nextTask,z.nextBite=nil,0,0,now+1.05
        call("TASK::TASK_STAND_STILL","h,i32->",src,920)
    else return false end
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(-q.tx,q.ty)))
    q.start,q.owner=now,z
    rams[src]=q
    if C.blood then call("GRAPHICS::_REQUEST_SCRIPTED_DECAL_TEXTURES","i32->",-904046344) end
    return true
end

-- Window/door IDs are 0 LF, 1 RF, 2 LR, 3 RR. Seat -1 is the driver.
-- Never use GET_LAST_PED_IN_VEHICLE_SEAT: an empty seat has no victim.
function Doors.occupant(q,door)
    if door>3 then return nil end
    local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",q.v,door-1)
    if h==player or not exists(h) or cases[h] or feedingOn[h] or Doors.claims[h] or attacks[h]
        or (pack+exposedCount>=C.cap and not exposed[h]) or (exposed[h] and exposed[h].wake)
        or call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h)~=true then return nil end
    local id=ambient(h)
    if not id then return nil end
    return h,id
end

function Doors.location(q,door)
    local x=if door%2==0 then q.x0-0.52 else q.x1+0.52
    local y=q.centre+q.length*(if door<2 then 0.045 else -0.185)
    return x,y
end

-- Walk around the nose or tail before crossing to the far side. Target
-- an occupied door instead of running into the middle of a stopped car.
function Doors.approach(src,z,q)
    local chosen,score=nil,math.huge
    for door=0,3 do
        if Doors.occupant(q,door) then
            local x,y=Doors.location(q,door)
            local d=(q.lx-x)^2+(q.ly-y)^2
            if d<score then chosen,score=door,d end
        end
    end
    if not chosen or (q.window==chosen and q.d<=0.83 and score<1.2^2) then return false end
    local x,y=Doors.location(q,chosen)
    if q.lx*x<0 and math.abs(q.lx)>0.4 and q.ly>q.y0-0.36 and q.ly<q.y1+0.36 then
        x=if q.lx<0 then q.x0-0.68 else q.x1+0.68
        y=if q.ly>q.centre then q.y1+0.86 else q.y0-0.86
    elseif math.abs(q.lx)<math.max(q.x1,-q.x0)+0.16 and (q.ly>=q.y1 or q.ly<=q.y0) then
        y=if q.ly>q.centre then q.y1+0.72 else q.y0-0.72
    end
    if now>=z.nextTask or z.approachX~=x or z.approachY~=y then
        local speed=if score>4 then (if C.sprint then C.sprintSpeed else 4.4) else 1.8
        call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",src,q.v,x,y,0.0,speed,1700,0)
        z.nextTask,z.approachX,z.approachY=now+1.24,x,y
    end
    return true
end

function Doors.breakGlass(src,q,ram)
    local door=q.window
    local intact=call("VEHICLE::IS_VEHICLE_WINDOW_INTACT","h,i32->b",q.v,door)
    if intact then
        call("VEHICLE::SMASH_VEHICLE_WINDOW","h,i32->",q.v,door)
        ram.glass=door
    end
    if door>3 or (src~=player and not C.spread) or (call("ENTITY::GET_ENTITY_SPEED","h->f32",q.v) or 99)>1.0 then return end
    local _,y=Doors.location(q,door)
    if math.abs(q.ly-y)>1.06 then return end
    local h,id=Doors.occupant(q,door)
    if not h or (attacks[player] and attacks[player].target==h) then return end
    ram.pull={target=h,id=id,door=door,at=now}
    Doors.claims[h]=ram
    if src==player then ready=now+4.2 end
end

function Doors.release(src,ram)
    if cases[src] and not meals[src] then
        local z=cases[src]
        Pack.resume(z)
        -- One impact is enough before moving on to search the next street.
        if not ram.pull then z.carAfter=now+4.5+math.abs(math.sin(z.phaseOffset))*2 end
    end
    if ram.pull and Doors.claims[ram.pull.target]==ram then
        Doors.claims[ram.pull.target]=nil
        if src==player and not meals[src] then ready=now+0.15 end
    end
    rams[src]=nil
end

-- Advance only while the same attacker, door, and human are in contact.
-- Never move a seated character by changing coordinates or infect through glass.
function Doors.pull(src,r)
    local a=r.pull
    local h=a.target
    if now-a.at>3.95 or (src~=player and not C.spread) or not exists(h) or not ambient(h,a.id)
        or cases[h] or feedingOn[h] or Doors.claims[h]~=r or (exposed[h] and exposed[h].wake)
        or (pack+exposedCount>=C.cap and not exposed[h]) then return false end
    if now<(a.check or 0) then return true end
    a.check=now+0.065
    local from,p=pos(src),pos(h)
    if not from or not p or dist2(from,p)>3.4^2 then return false end
    if not a.open then
        local q=panel(src,from,r.v,r.id)
        if not q or q.window~=a.door or q.d>1.02 or (call("ENTITY::GET_ENTITY_SPEED","h->f32",r.v) or 99)>1.0
            or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.v,a.door-1)~=h then return false end
        if now-a.at<0.27 then return true end
        if call("VEHICLE::IS_VEHICLE_WINDOW_INTACT","h,i32->b",r.v,a.door)~=false then return now-a.at<0.85 end
        call("VEHICLE::SET_VEHICLE_DOOR_OPEN","h,i32,b,b->",r.v,a.door,false,false)
        call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
        a.open=now
        a.retry=now+1.25
        if src~=player then call("TASK::TASK_STAND_STILL","h,i32->",src,550) end
        return true
    end
    if call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h)~=false then
        if not exists(r.v) or model(r.v)~=r.id or (call("ENTITY::GET_ENTITY_SPEED","h->f32",r.v) or 99)>1.4
            or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.v,a.door-1)~=h then return false end
        if a.retry and now>=a.retry then
            a.retry=nil
            call("VEHICLE::SET_VEHICLE_DOOR_OPEN","h,i32,b,b->",r.v,a.door,false,false)
            call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
        end
        return true
    end
    if not walking(h) then return true end
    -- Some exit animations clear the sitting flag before freeing the seat.
    if exists(r.v) and model(r.v)==r.id and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.v,a.door-1)==h then return true end
    local d=dist2(from,p)
    if d>1.55^2 then
        if src~=player and not a.step then
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,h,1300,0.54,2.6)
            a.step=true
        end
        return true
    end
    if not sight(src,h,from,p) then return true end
    call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(from.x-p.x,p.y-from.y)))
    if startMeal(src,h,{id=a.id,pos=p},r) then
        vise.log("Night Fever VI | pulled occupant | seat "..(a.door-1).." | "..(if src==player then "player" else "AI"))
    end
    return false
end

local function impact(src,q,ram)
    local v=q.v
    Doors.breakGlass(src,q,ram)
    -- The part-damage trio does not move anything on 1.0.2.1 (vise.log:
    -- raw damage stayed 0 -> 0 / 1000 -> 1000). Body, engine and petrol
    -- health are the working path (lib/vehicle_helpers.luau): lowering
    -- body health visibly dents the panels, then smokes and stalls it.
    -- GTA VI health is normalized 0..1 (probe stage0: SET 0.35 landed,
    -- immediate reread still 1, applied over the next seconds).
    local old=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v) or 1.0
    local hit=if q.part=="bonnet" then 0.21 elseif q.part=="boot" then 0.19 else 0.15
    local body=math.clamp(old-hit,0.0,1.0)
    call("VEHICLE::SET_VEHICLE_BODY_HEALTH","h,f32->",v,body)
    if q.part=="bonnet" then
        local eng=call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",v) or 1.0
        call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH","h,f32->",v,math.clamp(eng-0.16,0.0,1.0))
    elseif q.part=="boot" then
        local pet=call("VEHICLE::GET_VEHICLE_PETROL_TANK_HEALTH","h->f32",v) or 1.0
        call("VEHICLE::SET_VEHICLE_PETROL_TANK_HEALTH","h,f32->",v,math.clamp(pet-0.12,0.0,1.0))
    end
    if body<=0.12 then call("VEHICLE::SET_VEHICLE_UNDRIVEABLE","h,b->",v,true) end
    local decal
    if C.blood then
        stain(src,FACE)
        -- World-space normal and vehicle handle, no screen texture.
        decal=call("GRAPHICS::ADD_DECAL","i32,v3,h,v3,f32,f32,f32,f32,f32,f32,f32,f32,b,b,b,b->i32",
            -904046344,q.x,q.y,q.z,v,q.tx,q.ty,-0.16,
            0.0,0.34,0.28,0.38,0.012,0.016,0.96,75.0,false,true,false,false)
    end
    if src==player then notice(if ram.pull then "Grabbing occupant" else "Headbutt landed") end
    if src==player or not q.owner.loggedRam then
        vise.log("Night Fever VI | headbutt "..(if src==player then "player" else "AI").." "..q.part..
            " | damage "..tostring(old).." -> "..tostring(body).." | decal "..tostring(decal))
        if src~=player then q.owner.loggedRam=true end
    end
end
local function updateRams()
    for h,ram in pairs(Doors.claims) do
        if rams[ram.src]~=ram then Doors.claims[h]=nil end
    end
    for src,r in pairs(rams) do
        r.src=src
        local z=cases[src]
        local dt=now-r.start
        if r.glass and dt>=0.62 and exists(r.v) and model(r.v)==r.id then
            local intact=call("VEHICLE::IS_VEHICLE_WINDOW_INTACT","h,i32->b",r.v,r.glass)
            if src==player or (z and not z.glassLogged) then
                vise.log("Night Fever VI | window "..r.glass.." | intact after impact "..tostring(intact))
                if z then z.glassLogged=true end
            end
            r.glass=nil
        end
        if not C.cars or (not r.pull and dt>1.03) or (src~=player and (not z or z~=r.owner or z.paused or z.held or z.phase~="hunt"))
            or not exists(src) or not walking(src) or attacks[src] or meals[src] then
            Doors.release(src,r)
        elseif r.pull then
            if not Doors.pull(src,r) then Doors.release(src,r) end
        elseif dt>=0.42 and not r.done then
            r.done=true
            local p=pos(src)
            local q=if p and (src==player or ambient(src,z.id)) then panel(src,p,r.v,r.id) else nil
            if q and q.d<=0.91 and r.tx*q.tx+r.ty*q.ty>0.35 then
                q.owner=r.owner
                impact(src,q,r)
                if z then z.carAfter=now+1.36 end
            else
                rams[src]=nil
                if src==player then
                    ready=now
                    notice("Move up to the bodywork.")
                end
            end
        end
    end
end
local function prowl(src,z,allowCar)
    z.target,z.charge,z.runUntil=nil,nil,0
    if not allowCar then
        if z.vehicle then z.vehicle,z.nextTask,z.roam=nil,0,nil end
        if not z.roam or now>=z.nextTask then Pack.walk(src,z,false) end
        return
    end
    if C.cars and now>=(z.lookCar or 0) and now>=(z.carAfter or 0) then
        local q=findPanel(src,z.pos,12)
        z.lookCar=now+(if q then 0.26 else 0.85+0.30*math.abs(math.sin(z.phaseOffset)))
        if q then
            if z.vehicle~=q.v then
                z.vehicle,z.carStart,z.nextTask=q.v,now,0
                z.walkCheck=z.walkCheck or {pos=z.pos,at=now+1.45}
                if not z.walkCheck.approach then
                    z.walkCheck.at,z.walkCheck.approach=now+2.2,true
                end
            end
            if now-z.carStart>9 then
                z.carAfter=now+4
            elseif C.spread and (call("ENTITY::GET_ENTITY_SPEED","h->f32",q.v) or 99)<=1.0 and Doors.approach(src,z,q) then
                return
            elseif q.d<=0.83 then
                if beginRam(src,q) then return end
            else
                if now>=z.nextTask then
                    call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,q.v,2200,0.40,if q.d>4 then (if C.sprint then C.sprintSpeed else 4.4) else 2.1)
                    z.nextTask=now+1.64
                end
                return
            end
        end
        if z.vehicle then z.vehicle,z.nextTask=nil,0 end
    elseif C.cars and z.vehicle and now>=(z.carAfter or 0) then return end
    if not C.cars and z.vehicle then z.vehicle,z.nextTask=nil,0 end
    if now>=z.nextTask or not z.roam then Pack.walk(src,z,false) end
end
-- Track only the last few steps on each frame. Until the hunter actually
-- reaches the target, the target can flee and there is no held victim.
function Bite.intercept(busy)
    local count=0
    for src,f in pairs(Bite.following) do
        local z=cases[src]
        local h=f.target
        if not C.spread or now>f.expires or z~=f.z or z.paused or z.away or z.held or z.swimming
            or z.target~=h or cases[h] or feedingOn[h] or Doors.claims[h] or meals[src] or rams[src] or attacks[src]
            or not exists(src) or not exists(h) or model(src)~=z.id or model(h)~=f.id then
            Bite.following[src]=nil
            continue
        end
        count+=1
        if busy>=4 or now<z.nextBite then continue end
        local from,p=pos(src),pos(h)
        if from and p and dist2(from,p)<=Bite.arm^2 and beginBite(src,h,f.id,p) then
            z.charge,z.runUntil=nil,0
            busy+=1
            count-=1
        end
    end
    return busy,count
end

local function hunt(scan)
    local hunters=Pack.slice("hunt",4,scan)
    if not next(hunters) and not next(Bite.following) then return end
    local busy=0
    for _ in pairs(attacks) do busy+=1 end
    for _ in pairs(meals) do busy+=1 end
    for _ in pairs(rams) do busy+=1 end
    local following
    busy,following=Bite.intercept(busy)
    if not next(hunters) then return end
    local claims={}
    for src,z in pairs(cases) do
        if z.target and not z.away and not z.paused then claims[z.target]=src end
    end
    for src,z in pairs(hunters) do
        if z.phase~="hunt" or z.held or z.paused or rams[src] or attacks[src] or meals[src] then continue end
        if not exists(src) or model(src)~=z.id then continue end
        if (now<z.nextBite or now<(z.detourUntil or 0)) and not z.swimming then
            if not z.roam and not z.target then Pack.walk(src,z,false) end
            continue
        end
        -- Limit simultaneous contact animations only. Other zombies can
        -- still take a path, pursue a moving civilian, or leave a dead end.
        local probes=0
        local best, score = nil, C.hunt*C.hunt
        if C.spread and (pack+exposedCount<C.cap or exposedCount>0) then
            -- Probe the closest candidates first, regardless of hash iteration
            -- order. Don't burn all five visibility tests on distant bystanders.
            local shortlist={}
            for h,v in pairs(crowd) do
                if cases[h] or feedingOn[h] or Doors.claims[h] or (pack+exposedCount>=C.cap and not exposed[h]) then continue end
                local d=dist2(z.pos,v.pos)
                if d>=score or math.abs(v.pos.z-z.pos.z)>=(if z.swimming or v.wet then 15 else 3.5)
                    or (shortlist[5] and d>=shortlist[5].d) then continue end
                if (not z.swimming and d>=3^2 and claims[h] and claims[h]~=src)
                    or (z.skip==h and now<z.skipUntil and d>=1.5^2) then continue end
                local k=math.min(5,#shortlist+1)
                while k>1 and shortlist[k-1].d>d do shortlist[k]=shortlist[k-1]; k-=1 end
                shortlist[k]={h=h,d=d}
            end
            for _,q in ipairs(shortlist) do
                probes+=1
                if sight(src,q.h,z.pos,crowd[q.h].pos) then best,score=q.h,q.d; break end
            end
        end
        if C.animals then
            for h,v in pairs(animals) do
                local d=dist2(z.pos,v.pos)
                if d<score and probes<6 and not feedingOn[h] and math.abs(v.pos.z-z.pos.z)<1.6 then
                    probes+=1
                    if sight(src,h,z.pos,v.pos) then best,score=h,d end
                end
            end
        end
        if not best and C.spread and (pack+exposedCount<C.cap or exposedCount>0)
            and dist2(z.pos,origin)>C.release^2 and now>=(z.probeAt or 0) then
            -- This zombie is far from the player (e.g. after a teleport):
            -- keep it hunting and infecting around its own position.
            z.probeAt=now+0.85+0.30*math.abs(math.sin(z.phaseOffset))
            local near=World.get_nearest_ped(z.pos,C.hunt,src)
            if near and not cases[near] and not feedingOn[near] and not Doors.claims[near] and exists(near) then
                local id,p=ambient(near),pos(near)
                if id and p and walking(near) and dist2(z.pos,p)<=C.hunt*C.hunt and sight(src,near,z.pos,p) then
                    crowd[near]={id=id,pos=p}
                    best=near
                end
            end
        end
        if best then claims[best]=src end
        if Swim.pursue(src,z,best) then continue end
        if not best then
            z.runUntil=0
            -- A second hunter can bite someone who is still turning, but
            -- zombies never stand in a circle repeatedly attacking one another.
            if busy<4 and C.spread and C.dismember then
                local maul=nil
                for h,v in pairs(cases) do
                    if v.phase=="turn" and not v.held and not v.paused and v.source~=src
                        and not v.fromScratch and now-(v.lastBite or 0)>1.3
                        and contact(src,z.pos,h,v.pos,1.10) then maul=h
                        break
                    end
                end
                if maul and beginBite(src,maul,cases[maul].id,pos(maul)) then
                    busy+=1
                    continue
                end
            end
            prowl(src,z,busy<4)
            if rams[src] then busy+=1 end
            continue
        end
        z.roam,z.vehicle,z.lookCar=nil,nil,0
        local v=crowd[best] or animals[best]
        -- The crowd list can be several frames old. Close the gap using live
        -- coordinates so a sprinting hunter can't grab a previous position.
        if score<7.0^2 then
            local here,there=pos(src),pos(best)
            if not here or not there then continue end
            z.pos,v.pos,score=here,there,dist2(here,there)
        end
        local tackle=C.tackle and z.charge==best and now<(z.chargeUntil or 0) and now>=(z.tackleAfter or 0)
        local reach=if v.animal or tackle then 1.30 else Bite.arm
        if busy<4 and not v.wet and score<=reach^2 then
            local acquired=best~=z.target
            local meal=(v.animal or tackle) and startMeal(src,best,v)
            if not meal and not v.animal then beginBite(src,best,v.id,v.pos) end
            if meal or attacks[src] then
                z.charge,z.runUntil=nil,0
                busy+=1
                if acquired then sound("idle_short_1", z.pos, false) end
                continue
            end
        end
        local rush=not v.wet and not v.animal and not tackle and score<=3.8^2
        local closing=rush and (not Bite.following[src] or Bite.following[src].target~=best) and following<4
        if closing then
            Bite.following[src]={z=z,target=best,id=v.id,expires=now+1.35}
            following+=1
        end
        if closing or now>=z.nextTask or best~=z.target then
            -- Pace eases off near the prey so zombies stop overshooting and
            -- orbiting, and re-tasks are far less frequent: issuing a fresh
            -- go-to every 1.4 s kept resetting the walk cycle (the stutter).
            local dist=math.sqrt(score)
            local speed=math.clamp(2.60+dist*0.14,2.60,4.4)
            if C.sprint and dist>1.30 then
                -- Unlimited sprint: infected never tire while chasing.
                speed=C.sprintSpeed
                z.runUntil=now+3.20
                if dist>7.0 then
                    z.charge,z.chargeUntil=best,now+5.0
                end
            else z.runUntil=0 end
            call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,best,2400,if rush then 0.35 else 0.60,speed)
            if best~=z.target then
                if not z.walkCheck or not z.walkCheck.approach then
                    z.walkCheck={pos=z.pos,at=now+2.15,approach=true}
                end
                sound("idle_short_1", z.pos, false)
            end
            z.target,z.nextTask=best,now+(if rush then 0.72 elseif dist<14 then 1.24 else 1.86)
        end
    end
end

local bx, by = buffer.create(8), buffer.create(8)
local function mark(p, kind)
    if not C.hud or not C.markers or not UI or not UI.available() or lastDraw==0 or now-lastDraw>0.55 then return end
    if not p or dist2(origin,p) > 36^2 then return end
    if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b",
        p.x, p.y, p.z+1.15, bx, by) then
        local x, y = buffer.readf32(bx,0), buffer.readf32(by,0)
        if x > 0 and x < 1 and y > 0 and y < 1 then
            table.insert(markers, {x=x, y=y, kind=kind})
        end
    end
end

local function updatePoses(onFoot)
    if now<nextPose then return end
    nextPose=now+1/24
    local visible=Pack.slice("pose",10,true)
    if attacks[player] and cases[attacks[player].target] then visible[attacks[player].target]=cases[attacks[player].target] end
    for h,z in pairs(visible) do
        if z.paused or z.swimming or dist2(origin,z.pos)>65^2 or now<(z.poseAt or 0) then continue end
        local fast=attacks[h] or z.phase~="hunt" or dist2(origin,z.pos)<9^2
        z.poseAt=now+(if fast then 0 else 0.135)
        if exists(h) then animate(h,z.phase,z.phaseOffset) end
    end
    if onFoot then animate(player,"player",0) end
end

local function gameReady()
    -- The similarly named PLAYER::IS_PLAYER_CONTROL_ON is an interaction-ID
    -- check on this build (see the bundled prompt_helpers module).
    return call("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == false
        and call("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == false
        and call("VISE::_IS_MISSION_ACTIVE", "->b") == false
end

local function tick()
    local dm=Nation.density(Pack.ob)
    if player and dm<1 and N.available() then
        call("PED::SET_PED_DENSITY_MULTIPLIER_THIS_FRAME","f32->",dm)
        call("PED::SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME","f32,f32->",dm,dm)
        call("VEHICLE::SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME","f32->",City.traffic(Pack.ob,dm))
    end
    local start=I.just_pressed(C.zombie)
    local human=I.just_pressed(C.human) or I.just_pressed("NUMPAD0")
    local switch=toggle or (not player and start) or (player~=nil and human)
    local bite = I.just_pressed(C.bite)
    local scratch=I.just_pressed(C.scratch)
    toggle = false
    local bash=I.just_pressed(C.bash)
    if switch or bite or scratch or bash then usingPad=false end
    if C.pad and I.pad_just_pressed and I.pad_is_down and I.pad_just_pressed("RS") then
        usingPad=true
        local lb,rb=I.pad_is_down("LB"),I.pad_is_down("RB")
        if I.pad_is_down("LS") then switch=true
        elseif rb then bash=true
        elseif lb then scratch=true
        else bite=true end
    end
    if bash then
        bite,scratch=false,false
        pendingKey=nil
    end
    if restore or (switch and player) then
        restore = false
        reset(true, "Zombie mode off")
        return
    end
    if not player and not switch then return end
    if not N.available() then return end
    local me = call("PLAYER::PLAYER_PED_ID", "->h")
    if not exists(me) then return end
    if call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", me, true) ~= false
        or (player and me ~= player) then
        if player then reset(true) end
        return
    end
    if not gameReady() then
        if player then reset(true) end
        if switch then notice("Start in free roam with control of your character.", true) end
        return
    end
    local timer = call("MISC::GET_GAME_TIMER", "->i32")
    if not timer or (lastTimer and timer < lastTimer) then
        reset(true)
        return
    end
    if lastTimer and timer == lastTimer then return end
    now, lastTimer = timer/1000, timer
    local onFoot = walking(me)
    local currentOrigin=pos(me)
    if not currentOrigin then return end
    origin=currentOrigin
    if not player then
        if not onFoot then
            notice("Get out and stand on foot first.", true)
            return
        end
        if not World.pool_available() then
            notice("VISE pedestrian pool unavailable.", true)
            return
        end
        playerModel = model(me)
        if not playerModel then return end
        player = me
        call("PED::_SET_STAMINA_DEPLETION_MULTIPLIER","h,f32->",player,0.0)
        call("PED::_SET_STAMINA_RECHARGE_MULTIPLIER","h,f32->",player,5.0)
        configure(player,Pack.hero,false)
        vise.log("Night Fever VI | zombie mode on | drowns "..tostring(call("PED::GET_PED_CONFIG_FLAG","h,i32->b",player,211)))
        notice(if usingPad then "RS bite  LB+RS scratch  RB+RS headbutt" else "B bite   L scratch   H headbutt",true)
        sound("idle_short_1", origin, true)
    end
    configure(player,Pack.hero,false)
    local afloat=not onFoot and (call("PED::IS_PED_SWIMMING","h->b",player)==true
        or call("PED::IS_PED_SWIMMING_UNDER_WATER","h->b",player)==true)
    Swim.protect(player,Pack.hero,afloat)
    Pack.track()
    if onFoot or afloat then
        call("PED::CHANGE_PED_STAMINA","h,f32->",player,100.0)
    end
    if onFoot then
        call("PED::SET_PED_MOVE_RATE_OVERRIDE","h,f32->",player,1.45)
    else
        call("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE","h->",player)
    end
    if not onFoot or scratch or bash or bite then Bite.tap=nil end
    if not onFoot then pendingKey=nil
    elseif (bite or scratch) and now<ready and ready-now<=(if scratch then 0.38 else 0.70) then
        pendingKey={scratch=scratch,expires=ready+0.14}
        bite,scratch=false,false
    elseif pendingKey and now>=ready then
        if now<=pendingKey.expires and not bite and not scratch then
            scratch=pendingKey.scratch
            bite=not scratch
        end
        pendingKey=nil
    end
    local scan = now >= nextScan or bite or scratch or bash
    if scan then
        if model(me) ~= playerModel then
            reset(true)
            return
        end
        nextScan = now + C.scan
        for id, expires in pairs(sounds) do if now > expires then sounds[id] = nil end end
    end
    local fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", player)
    aim = if fx and fy then {x=fx,y=fy} else nil
    updateCases(scan)
    City.run(Pack.ob)
    Air.run()
    updateRams()
    updateBlood()
    scanCrowd(scan)
    Pack.respond()
    if scan then react() end
    -- A short tap can arrive between scans as the player runs into range.
    -- Retry only acquisition, never fire a second attack from the same tap.
    if bite and onFoot and now>=ready then Bite.tap={expires=now+0.42,nextTry=now} end
    if Bite.tap and now>=Bite.tap.nextTry then
        if now>Bite.tap.expires then
            Bite.tap=nil
            notice(if pack+exposedCount>=C.cap then "Pack full." else "Face a pedestrian within "..C.biteReach.." m.")
        elseif now>=ready then
            bite=true
            Bite.tap.nextTry=now+0.075
        end
    end
    if scan or bite then
        local target = if onFoot and now >= ready then pickVictim(bite or scratch,scratch) else nil
        local maul = if not target and not scratch and onFoot and now >= ready then pickMaulTarget() else nil
        inReach = target ~= nil or maul ~= nil
        if bash then
            if not C.cars then notice("Turn on vehicle headbutts in Night Fever.")
            elseif not onFoot then notice("Stand on foot beside a car.")
            elseif now>=ready and not beginRam(player,findPanel(player,origin,0.85)) then
                notice("Face a slow or parked car within arm's reach.")
            end
        elseif scratch then
            if onFoot and target and now>=ready then beginScratch(target,crowd[target])
            elseif now>=ready then notice("Face a fresh pedestrian within "..C.reach.." m.") end
        elseif bite then
            if not onFoot then notice("Bite while standing on foot.")
            elseif target then
                local v = crowd[target]
                beginBite(player, target, v.id, v.pos)
            elseif maul then
                beginBite(player, maul, cases[maul].id, cases[maul].pos)
            end
        end
        markers = {}
        if target and not cases[target] then mark(crowd[target].pos, "prey") end
        for _, z in pairs(cases) do
            if #markers>=24 then break end
            if not z.missing then mark(z.pos, z.phase) end
        end
    end
    hunt(scan)
    updatePoses(onFoot)
end

vise.events.on("vise.mods.restore_all", function() restore = true end)
vise.on_unload(function(reason)
    if reason ~= "shutdown" then reset(true) end
    Radar.unload()
end)
vise.on_tick(function()
    if Pack.snap then
        local sdt=1/30
        local vt=vise.time
        if type(vt)=="table" and type(vt.now)=="function" then
            local okt,tv=pcall(vt.now)
            if okt and type(tv)=="number" then
                local prev=Pack.snapT or tv
                Pack.snapT=tv
                sdt=tv-prev
                if sdt<=0 or sdt>1 then sdt=1/30 end
            end
        end
        pcall(function() Pack.snap.tick(sdt) end)
    end
    local ok, err = pcall(tick)
    if not ok then
        report("stopped", err)
        reset(true)
    end
end)

-- Render callbacks read the last snapshot. No game calls are made here.
local lime = {0.76,0.96,0.31}
local amber = {1,0.68,0.24}
local white = {0.94,0.96,0.89}
local muted = {0.64,0.71,0.67}
local function label(x,y,text,color)
    UI.draw_text(x,y,text,color[1],color[2],color[3],1)
end
local function stroke(x,y,x2,y2,c,sz)
    UI.draw_line(x,y,x2,y2,c[1],c[2],c[3],0.96,sz)
end

-- The strike warning is independent of the optional outbreak panel. Never
-- let a phone post, grapple prompt or disabled stats panel hide the timer.
function Air.draw(w,h,ob)
    local s=ob and ob.strike
    if not s or not C.airRaids or not C.outbreak then return end
    local left=math.max(0,math.ceil(s.due-now))
    local width=math.min(386,w-20)
    local x,y=math.floor((w-width)/2),math.max(62,math.floor(h*0.085))
    local alert=if left>8 then amber else {1,0.37,0.22}
    if C.strikeGlow and s.flash and now-s.flash<0.45 then
        UI.draw_rect(0,0,w,h,1,0.57,0.20,0.12*math.clamp(1-(now-s.flash)/0.45,0,1),0)
    end
    for _,p in ipairs(s.lights) do
        local px,py=w*p.x,h*p.y
        stroke(px,py-8,px,py,amber,2)
        UI.draw_rect(px-1.5,py-2,3,4,1,0.97,0.77,0.98,1)
    end
    UI.draw_rect(x,y,width,76,0.083,0.037,0.029,0.96,7)
    UI.draw_rect(x,y+5,4,66,alert[1],alert[2],alert[3],1,1)
    label(x+15,y+9,"LEONIDA    /    COBALT AIRSTRIKE",alert)
    label(x+width-64,y+9,if left>0 then string.format("T-%02d",left) else "LIVE",white)
    label(x+15,y+29,string.format("SECTOR %03d    %d m %s    /    %s",s.cell,s.distance or 0,s.bearing or "",
        if left>9 then "TAKE COVER" elseif left>0 then "JETS INBOUND" else "IMPACTS"),white)
    UI.draw_rect(x+15,y+54,width-30,4,0.31,0.19,0.13,1,2)
    UI.draw_rect(x+15,y+54,(width-30)*math.clamp((s.due-now)/s.seconds,0,1),4,alert[1],alert[2],alert[3],1,2)
    if left>0 then s.rendered=true end
end

function Nation.draw(w,h,ob)
    if not C.bulletins or not C.outbreak or not ob or not ob.latest or now>ob.hide then return end
    local a=ob.latest
    local width=math.min(w-28,586)
    local rows={""}
    local chars=math.max(28,math.floor((width-30)/7.6))
    for word in string.gmatch(a.text,"%S+") do
        if #rows[#rows]+#word+1>chars then table.insert(rows,word)
        elseif rows[#rows]=="" then rows[#rows]=word
        else rows[#rows]..=" "..word end
    end
    local x=math.floor((w-width)*0.5)
    local height=38+17*#rows
    local y=math.floor(h*0.915)-height
    UI.draw_rect(x,y,width,height,0.03,0.047,0.053,0.94,6)
    UI.draw_rect(x,y+8,3,height-16,1,0.69,0.24,1,1)
    label(x+15,y+8,string.upper(a.source).."    /    "..a.date,amber)
    for i,line in ipairs(rows) do label(x+15,y+11+i*17,line,white) end
end

function Nation.menu(ob)
    if not ob or not C.outbreak then return end
    UI.text(ob.line1)
    UI.text(ob.line2)
    UI.text(ob.line3)
    UI.text("Military   "..ob.mil)
    if City.live then
        local cars=0
        for _ in pairs(City.routes) do cars+=1 end
        UI.text(string.format("Grid offline    Patrol %d    Outbound orders %d",City.count,cars))
    end
    UI.text("Growth over last hour   "..Nation.num(math.abs(ob.growth or 0))..(if (ob.growth or 0)<0 then " down" else " up"))
    UI.text("Containment   "..(if ob.cobalt then "Cobalt authorized" elseif ob.failed then "Failed" elseif ob.strain then "Perimeter failing" else "Conventional response"))
    UI.text("Leonida   "..ob.scorched.." of 25 sectors hit")
    if UI.button(if ob.show then "Hide national report" else "National report and recent broadcasts") then ob.show=not ob.show end
    if ob.show then
        for i,name in ipairs(Nation.regions) do UI.text(name.."    "..Nation.num(ob.region[i] or 0)) end
        for i=1,math.min(6,#ob.history) do
            local a=ob.history[i]
            UI.text(a.date.."   "..a.source)
            local line=""
            for word in string.gmatch(a.text,"%S+") do
                if #line+#word>50 then UI.text(line); line="" end
                line..=word.." "
            end
            UI.text(line)
        end
    end
    UI.text("Zombie scale   x"..string.format("%.1f",ob.zscale or 1))
end

if UI then
    UI.on_hud(function()
        if Pack.snap then pcall(function() Pack.snap.draw() end) end
        if not player then return end
        lastDraw=now
        local w, h = UI.viewport_size()
        if w <= 0 or h <= 0 then return end
        Air.draw(w,h,Pack.ob)
        Nation.draw(w,h,Pack.ob)
        if not C.hud then return end
        if C.markers then
            for _, m in ipairs(markers) do
                local x, y = m.x*w, m.y*h
                local c = if m.kind=="prey" then white elseif m.kind=="hunt" then lime else amber
                local r = if m.kind=="prey" then 8 else 5
                UI.draw_rect(x-r-3, y-r-3, 2*r+6, 2*r+6, 0.03,0.05,0.04,0.82,r+3)
                stroke(x-r,y-2,x,y+3,c,2)
                stroke(x,y+3,x+r,y-2,c,2)
            end
        end

        local x, y = math.max(8,w-453), math.min(95,h*0.13)
        UI.draw_rect(x,y,430,if Pack.ob and C.outbreak then 195 else 117,0.035,0.054,0.052,0.92,8)
        UI.draw_rect(x,y+12,3,29,lime[1],lime[2],lime[3],1,1)
        label(x+15,y+10,"NIGHT FEVER   /   ZOMBIE",lime)
        label(x+232,y+10,string.format("PACK  %02d",pack+exposedCount),white)
        label(x+15,y+32,string.format("BITES %d  SPREAD %d  TURNING %d  SEVERED %d",bites,spread,turning,severedTotal),muted)
        local text = if now < untilTime then message
            elseif pack+exposedCount >= C.cap then "Pack full."
            elseif now < ready then "Recovering..."
            elseif inReach then (if usingPad then "In reach. Click RS to bite." else "In reach. Press B to bite.")
            else "Face a pedestrian or a nearby car."
        label(x+15,y+54,text,if inReach then lime else white)
        if usingPad and C.pad then
            label(x+15,y+80,"RS Bite    LB+RS Scratch    RB+RS Headbutt",muted)
            label(x+15,y+98,"LS+RS Human",muted)
        else
            label(x+15,y+80,"B Bite    L Scratch    H Headbutt",muted)
            label(x+15,y+98,"0 Human",muted)
        end
        local fill = 304*math.clamp(1-(ready-now)/C.recovery,0,1)
        UI.draw_rect(x+15,y+73,304,2,0.31,0.38,0.34,0.7,1)
        if fill > 0 then UI.draw_rect(x+15,y+73,fill,2,lime[1],lime[2],lime[3],1,1) end
        if Pack.ob and C.outbreak then
            label(x+15,y+114,Pack.ob.line1,amber)
            label(x+15,y+132,Pack.ob.line2,muted)
            label(x+15,y+150,Pack.ob.line3,muted)
            label(x+15,y+168,"MILITARY   /   "..Pack.ob.mil..(if City.live then "    GRID OFF" else ""),white)
        end
    end)

    UI.on_menu(function()
        UI.window("Night Fever VI", function()
            UI.text("Free roam   /   " .. (if player then "Zombie" else "Human"))
            if UI.button(if player then "Return to human" else "Become a zombie") then toggle = true end
            UI.separator()
            Nation.menu(Pack.ob)
            C.spread = UI.checkbox("Zombies infect other pedestrians", C.spread)
            C.sprint = UI.checkbox("Sprint after prey", C.sprint)
            C.tackle = UI.checkbox("Tackle and feed after a sprint", C.tackle)
            C.animals = UI.checkbox("Hunt animals for food", C.animals)
            C.riseDead = UI.checkbox("Nearby human deaths start infections", C.riseDead)
            C.headshots = UI.checkbox("Only headshots kill zombies", C.headshots)
            C.cars = UI.checkbox("Headbutts, window breaks and pull-outs", C.cars)
            C.tear = UI.checkbox("Tearing effect", C.tear)
            C.reactions = UI.checkbox("Witness reactions", C.reactions)
            C.police = UI.checkbox("Witness police calls and armed response", C.police)
            C.poses = UI.checkbox("Zombie stance and bite motion", C.poses)
            C.blood = UI.checkbox("Bite wounds and blood", C.blood)
            C.bleeding = UI.checkbox("Brief native bleeding after contact", C.bleeding)
            C.marks = UI.checkbox("Neck and jaw decals", C.marks)
            C.collapse = UI.checkbox("Collapse during the turn", C.collapse)
            C.dismember = UI.checkbox("Repeated bites tear limbs off", C.dismember)
            C.sounds = UI.checkbox("Custom WAVs (requires a local sound pack)", C.sounds)
            C.hud = UI.checkbox("Outbreak HUD", C.hud)
            C.markers = UI.checkbox("Show markers", C.markers)
            C.mapBlips = UI.checkbox("Show zombies on the map", C.mapBlips)
            if C.mapBlips then
                C.mapSites=UI.checkbox("Mark recent infection sites",C.mapSites)
                C.mapReserve=UI.checkbox("Show wave reserve areas",C.mapReserve)
                UI.text("Gold diamond  New or turning    +  Infection site")
                UI.text("Red dot  Hunter    Ring  Last seen    Square  Reserve")
                local stats=Radar.stats
                if stats then
                    UI.text(string.format("%d located   %d recent   %d in reserve",stats.total,stats.recent,Wave.reserve))
                    UI.text(if stats.waypoint then "Map detail around your waypoint" else "Set a waypoint to inspect an area")
                    if Radar.pageCount>1 then
                        C.mapPage=UI.slider_int("Individual pin page",C.mapPage,1,Radar.pageCount)
                        UI.text("Bullseyes group infected on other pages")
                    end
                end
            end
            C.pad = UI.checkbox("Controller shortcuts", C.pad)
            C.cap = UI.slider_int("Pack limit", C.cap, 1, 1000000000)
            C.hourly=UI.slider_int("New zombies per game hour",C.hourly,0,10000)
            C.dblHours = UI.slider_int("Virus doubling every game hours (0=off)", C.dblHours or 3, 0, 12)
            UI.text(string.format("Wave reserve %d   Nearby %d   Next in %d min", Wave.reserve,Wave.here,math.max(0,Wave.nextHour-gameMinute)))
            C.outbreak = UI.checkbox("National outbreak simulation",C.outbreak)
            C.bulletins = UI.checkbox("Emergency bulletins and news",C.bulletins)
            C.airRaids = UI.checkbox("Cobalt airstrikes after containment fails",C.airRaids)
            C.warning = UI.slider_int("Strike warning in seconds",C.warning,15,90)
            C.strikeGlow = UI.checkbox("Blast glow",C.strikeGlow)
            C.growHours = UI.slider_int("Zombie growth every game hours (0=off)", C.growHours or 3, 0, 12)
            C.dismemberAfter = UI.slider_int("Bites per limb torn off", C.dismemberAfter, 2, 12)
            UI.text("Lower limits stop new bites until space opens.")
            UI.text("Xbox   LS + RS toggle    RS bite    LB + RS scratch")
            UI.text("RB + RS headbutt")
            UI.text("Z Zombie    0 Human    B Bite    L Scratch    H Headbutt")
            C.fastScratch = UI.checkbox("Fast scratches (5-60 game minutes)", C.fastScratch)
            UI.text(if C.fastScratch then "New scratches take 5-60 minutes." else "New scratches take 2-4 game hours.")
        end, {x=48,y=130,w=410,auto_resize=true,bg={0.04,0.07,0.06,0.96}})
    end)
end

vise.log("Night Fever VI 1.13.1 | Community | ready | Z zombie, 0 human, B bite, L scratch, H headbutt | bite tracks " ..
    (if hasMotion then "loaded" else "unavailable, using basic pose"))
