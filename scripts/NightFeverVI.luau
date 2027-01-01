-- Night Fever VI 1.29.0 | Community | VISE 1.2.2
local World = require("world_helpers")
local hasMotion, motion = pcall(require, "nfvi_bite")
local bonePoseOk, bonePose = pcall(require, "pose_helpers")
if not bonePoseOk then bonePose = nil end
local C = {
zombie = "Z", human = "0", bite = "B", scratch = "L", fastScratch = true, pad = true, bash = "H", cars = true, bleeding = true,
reach = 1.75, biteReach = 2.0, cone = 0.16, impact = 0.50, hold = 1.72, recovery = 1.76, turn = 3.40,
scan = 0.28, hunt = 40, release = 98, blood = true, tear = true, marks = true, collapse = true,
cityLimit=25000, cityRate=100, buildingLights=false, nightOff=false, moonlight=4, remoteGrowth=0, police=true, hourly=2, outbreak=true, growHours=3,
mapSites=true, mapPage=1,
gridAt=50, gridlock=true, jamAt=34, jamCars=3, jamRange=600, jamReach=2, jamMax=220, jamExtra=60, testKey="7", blackout=true, towerFires=true, towerCount=3, towerMin=38, fireScale=4, hidePosts=true, buildingCount=3, flameLimit=12, lampLimit=250, nearLamps=false, allObjects=false, fireGlow=false, ambience=true, crime=true, groundAt=30,
airRaids=true, warning=30, strikeGlow=true, bulletins=true,
cap = 2048, spread = true, poses = true, sounds = true, hud = true, markers = true, mapBlips = true,
sprint = true, sprintSpeed = 7.2, tackle = true, animals = true, riseDead = true, bodies = 110,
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
local function call(name, sig, ...)
local ok, a, b, c = pcall(N.call, name, sig, ...)
if not ok then
report(name, a)
return nil
end
if string.sub(sig, -2) == "->" then return true end
return a, b, c
end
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
if force or (now - lastHint > 2 and (not UI or not UI.available() or not C.hud)) then
lastHint = now
call("VISE::_SHOW_HINT", "buf,buf,f32,u32,u32,u32,u32->i32",
    textBuf("Night Fever VI"), textBuf(text), 2.1, 0, 0, 0, 0)
end
end
local heard:any={}
pcall(function() if vise.storage.get("sounds")=="off" then C.sounds=false end end)
-- A personal sound pack is used first, then the sounds that come with the mod.
local function sound(name, pos, own, victim)
if not C.sounds or not origin or not pos then return end
local bite=string.sub(name,1,4)=="bite"
if not own and now<(if bite then heard.next or 0 else nextSound) then return end
if bite then heard.next=now+0.45 else nextSound=now+3.5 end
local audio,hdg=vise.audio,call("ENTITY::GET_ENTITY_HEADING","h->f32",player)
if audio and audio.play_at and audio.listener and hdg then
pcall(audio.listener,origin.x,origin.y,origin.z,hdg)
for _,f in ipairs(if heard[name] then {heard[name]} else {name,if bite then "nf_bite"..string.sub(name,-1) else "nf_growl"}) do
local ok,id=pcall(audio.play_at,"NightFeverVI/"..f..".wav",pos.x,pos.y,pos.z+0.6,{volume=if own then 1.1 else 0.9,near=4,far=45})
if ok and type(id)=="number" then
if not heard[name] then vise.log("Night Fever VI 1.29.0 | sound works | "..f) end
heard[name],heard.ok,sounds[id]=f,true,now+3
return
end
end
end
-- No sound file could play, so the game's own cry of pain stands in.
if not heard.failed then heard.failed=true; vise.log("Night Fever VI 1.29.0 | sound files did not play, using the game's own") end
if bite and victim then optionalNative("AUDIO::PLAY_PAIN","h,i32,f32,b,b->",victim,1,0,false,false) end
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
local function sight(who,target,from,to,edge,grip)
if who==target or not from or not to or not origin or dist2(origin,from)>125^2
or failed["ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD"] then return false end
if not exists(who) or not exists(target)
or call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",who)~=true
or call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",who)~=true
or call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",target)~=true
or call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",target)~=true then return false end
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
raiseL,raiseR=4+3*hitch,6
curlL,curlR=5,8
outL,outR=3,4
cant*=0.55
else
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
local elapsed=now-ram.start
local load=ramp(elapsed/0.28)*(1-ramp((elapsed-0.28)/0.14))
local hit=ramp((elapsed-0.26)/0.16)*(1-ramp((elapsed-0.45)/0.23))
local rebound=ramp((elapsed-0.47)/0.17)*(1-ramp((elapsed-0.65)/0.34))
pitch=16-21*load+ram.lean*hit-17*rebound
pitch+=hit*(ram.force or 0)*16
if ram.punch then
local beat=math.sin(math.clamp((elapsed-0.14)/0.62,0,1)*math.pi)
raiseL,raiseR=74,45+70*beat
curlL,curlR=28,72-64*beat
cant-=15*beat
pitch=25+18*beat
end
nod=-6-14*load+24*hit-12*rebound
cant,head,jaw=side*3*(1-hit),head*(1-hit),4
if not ram.punch then
raiseL,raiseR=10+16*load-12*hit,12+10*load-14*hit
curlL,curlR=13+8*load,13+8*load
end
if ram.pull then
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
if pose.set then
pcall(pose.set,h,"FB_Jaw",{rot=rotation(0,0,-jaw),weight=opts.weight,additive=true,ttl=opts.ttl})
end
end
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
printBlood(h,p,false)
printBlood(src,from,true)
z.stainAt=now+0.22
z.mouth=src
bleed(h,false)
bleed(src,true)
drip({x=p.x+0.18*dx,y=p.y+0.18*dy,z=p.z-0.65},0.25)
end
-- The power failure can hold the game clock at noon. Outbreak time goes on.
local heldClock:any=nil
local function readClock()
if heldClock then
local y,mo,d,h,m=heldClock()
if y then return y,mo,d,h,m end
end
return call("CLOCK::GET_CLOCK_YEAR","->i32"),call("CLOCK::GET_CLOCK_MONTH","->i32"),call("CLOCK::GET_CLOCK_DAY_OF_MONTH","->i32"),
call("CLOCK::GET_CLOCK_HOURS","->i32"),call("CLOCK::GET_CLOCK_MINUTES","->i32")
end
local exposedCount, gameMinute, lastClock, checkClock = 0,0,nil,0
local function advanceClock()
if now<checkClock then return end
checkClock=now+0.45
local _,_,d,h,m=readClock()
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
if not force and (phone or scenario) then call("TASK::TASK_STAND_STILL","h,i32->",h,180) end
end
local Bite:any={following={},arm=1.08}
local Pack: any = {hero={}, nextMove=0, pending=0, regions={},history={},batch={},patrols={},alerts={},policeCooldown={}}
local Nation:any={fatal=0,sim=require("nfvi_city")}
local City:any={units={},crews={},riot={},order={},pending={},street={},serial=0,nextUnit=0}
local Grid:any={live=false,on={},dim=0,flames=0}
require("nfvi_convoy").install(City,C,{call=call,optional=optionalNative,api=vise,exists=exists,pos=pos,model=model,dist2=dist2,world=World,
ambient=ambient,walking=walking,cases=function() return cases end,exposed=function() return exposed end,witnesses=function() return witnesses end,feedingOn=function() return feedingOn end,notice=notice,unpin=function(h) pinned[h]=nil end,dead=function(h) return Pack.dead(h) end,
origin=function() return origin end,player=function() return player end,clock=function() return now end})
Grid.power=require("nfvi_power").new({call=call,api=vise,exists=exists,pos=pos,dist2=dist2,world=World})
heldClock=function() return Grid.power:clock() end
local Swim:any={boats={}}
local Air:any={model="0x6C0088BE0B1440A1"}
Air.damage=require("nfvi_cobalt").new({call=call,optional=optionalNative,api=vise,exists=exists,model=model,pos=pos,
dist2=dist2,world=World,grid=Grid,origin=function() return origin end,player=function() return player end,clock=function() return now end})
function City.stars(n)
return if n>=50 then 6 elseif n>=30 then 5 elseif n>=20 then 4
    elseif n>=10 then 3 elseif n>=5 then 2 elseif n>=2 then 1 else 0
end
function City.level()
return if C.outbreak and Pack.ob then City.stars(Pack.ob.pct) else 0
end
function City.downtown()
return origin and (origin.x+16.9)^2+(origin.y+905)^2<=650^2
end
function City.riots(n)
if n>=90 then return 0 end
if City.riotTest then return 3 end
if City.downtown() then
return if n>=30 then 3 elseif n>=10 then 2 elseif n>=5 then 1 else 0
end
return if n>=50 then 2 elseif n>=40 then 1 else 0
end
function City.speed()
return C.sprintSpeed*(if Grid.night() then 1.23 else 1)
end
function Pack.resume(z)
if not z then return end
z.boat,z.waterCheck,z.waterAim,z.waterSide=nil,nil,nil,nil
z.vehicle,z.roam,z.target,z.charge,z.approachX,z.approachY=nil,nil,nil,nil,nil,nil
z.nextTask,z.runUntil,z.lookCar,z.progress,z.think=0,0,0,nil,0
z.walkCheck,z.stride=nil,nil
end
function Pack.step(h,z,angle)
local step=z.stride
if angle then
step={x=math.cos(angle),y=math.sin(angle),from=z.pos,at=now,next=0}
z.stride,z.strideUntil=step,now+1.12
call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,math.deg(angle)-90)
end
if not step or now<step.next then return end
local p=z.pos
if now>=z.strideUntil or dist2(p,step.from)>1.1^2 or math.abs(p.z-step.from.z)>0.55
or (step.last and dist2(p,step.last)>(if z.directCheck then 0.34^2 else 0.075^2))
or not walking(h) or call("PED::IS_PED_FALLING","h->b",h)
or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h) then
z.stride=nil
return
end
step.next,step.last=now+0.105,p
call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,step.x*1.9,step.y*1.9,0)
end
function Pack.direct(h,p,x,y,height)
if not World.get_nearest_object then return false end
local ref=World.get_nearest_object(p,26)
if not exists(ref) or not call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",ref)
or not call("ENTITY::IS_ENTITY_STATIC","h->b",ref) then return false end
local a,b,c=call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS","h,v3->v3",ref,x,y,height)
if not a or not b or not c or not (a*a+b*b+c*c<46^2) then return false end
return call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",h,ref,a,b,c,1.85,2500,0)
end
function Pack.walk(h,z,blocked)
if z.swimming or z.paused or z.held or meals[h] or attacks[h] or rams[h] then return end
local p=z.pos
z.route=(z.route or 0)+1
local angle=z.phaseOffset+2.399963*z.route
local dx,dy=0,0
for other,near in pairs(cases) do
if other~=h and near.pos and not near.missing and not near.away then
local d=dist2(p,near.pos)
if d<9^2 then
dx+=(p.x-near.pos.x)/(1+d)
dy+=(p.y-near.pos.y)/(1+d)
end
end
end
if dx*dx+dy*dy>0.01 then angle=math.atan2(dy,dx)+0.32*math.sin(angle) end
local sent,heading=false,nil
if not failed["TASK::TASK_WANDER_IN_AREA"] then
local buf=buffer.create(64)
if call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",
    p.x+math.cos(angle)*9,p.y+math.sin(angle)*9,p.z,true,buf,0) then
local x,y,height=buffer.readf32(buf,0),buffer.readf32(buf,4),buffer.readf32(buf,8)
local d=(x-p.x)^2+(y-p.y)^2
if d>=2.5^2 and d<=14^2 and math.abs(height-p.z)<3.2 then
local radius=math.min(3,math.sqrt(d)*0.4)
if blocked and (z.stalls or 0)>=2 and math.abs(height-p.z)<1.0 then
sent=Pack.direct(h,p,x,y,height)
if sent then
z.directCheck=p
Pack.directOrders=(Pack.directOrders or 0)+1
end
end
if not sent then
sent=call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,x,y,height,radius,0.0,0.0,false)
end
if math.abs(height-p.z)<1.35 then heading=math.atan2(y-p.y,x-p.x) end
end
end
end
if not sent then
call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,math.deg(angle)%360,0)
end
if blocked and (z.stalls or 0)>=2 and (heading or not sent) then
Pack.step(h,z,heading or angle)
end
z.nextTask=now+3.5+math.sin(angle)*0.5
z.walkCheck=z.walkCheck or {pos=p,at=now+1.45}
z.roam={pos=p}
end
function Pack.checkWalk(h,z)
if z.phase~="hunt" or z.held or z.swimming or z.paused
or rams[h] or meals[h] or attacks[h] then
z.walkCheck,z.stride=nil,nil
return
end
if z.stride then Pack.step(h,z,nil) end
local w=z.walkCheck
if not w then
z.walkCheck={pos=z.pos,at=now+1.45}
if not z.target and not z.roam and not z.vehicle and now>=z.nextTask then Pack.walk(h,z,false) end
return
end
if now<w.at then return end
if z.directCheck then
if dist2(z.pos,z.directCheck)>0.5^2 then Pack.progressed=(Pack.progressed or 0)+1 end
z.directCheck=nil
end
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
if z.target and z.stalls%2==1 and now>=(z.climbAfter or 0) and not z.vehicle
and exists(z.target) and not cases[z.target] then
local goal=pos(z.target)
if goal and math.abs(goal.z-p.z)<4.5 and dist2(p,goal)>1.6^2 then
call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,math.deg(math.atan2(p.x-goal.x,goal.y-p.y)))
call("TASK::TASK_CLIMB","h,b->",h,true)
z.climbAfter,z.nextTask,w.at=now+3.5,now+1.1,now+1.25
sent+=1
if sent>=4 then break end
continue
end
end
Bite.following[h]=nil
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
vise.log(string.format("Night Fever VI | stationary hunters rerouted %d | direct steps %d | moved %d",
    Pack.redirects,Pack.directOrders or 0,Pack.progressed or 0))
end
sent+=1
if sent>=4 then break end
end
end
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
if down and City.level()==6 and not shooter then shooter=call("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h) end
local unit=shooter and (City.units[shooter] or City.street[shooter])
local military=City.level()==6 and unit and (unit.role=="guard" or unit.kind=="crew") and City.valid(shooter,unit)
if lethal or (down and military) then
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
function Pack.reportAttack(src,victim,p)
if not C.police or src==player or not cases[src] or cases[src].phase~="hunt" then return end
if #Pack.alerts>=6 then table.remove(Pack.alerts,1) end
table.insert(Pack.alerts,{suspect=src,id=cases[src].id,victim=victim,p=p,untilTime=now+21})
Pack.nextWitness=0
end
function Pack.respond()
if not C.police or #Pack.alerts==0 or now<(Pack.nextWitness or 0) then return end
if C.outbreak and City.level()==0 then table.clear(Pack.alerts); return end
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
if h==suspect or h==a.victim or v.wet or cases[h] or exposed[h] or Pack.patrols[h]
or City.units[h] or City.riot[h] or dist2(v.pos,a.p)>55^2 or not exists(h)
or not ambient(h,v.id) or not walking(h) then continue end
attempts+=1
if attempts>8 then break end
if not sight(h,suspect,v.pos,p) then continue end
a.called=true
Pack.nextPolice=now+10
City.incident={h=suspect,id=a.id,p=p,untilTime=now+48}
witnesses[h]={id=v.id,who=suspect,leave=now+2.1,untilTime=now+6}
if C.outbreak and dist2(v.pos,p)>6^2 and not call("PED::IS_PED_RUNNING_MOBILE_PHONE_TASK","h,b->b",h,false) then
if call("MOBILE::_CREATE_MOBILE_PHONE_FOR_PED","h,b,i32,f32,b,u64,b->",h,true,0,1.0,false,"0x0000000000000000",false) then
City.caller={h=h,id=v.id,stop=now+2}
end
end
vise.log("Night Fever VI | witness requested a cruiser")
notice("911  /  Witness reported a zombie attack")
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
if h~=e.who and not v.wet and not cases[h] and not Pack.patrols[h] and not City.units[h] and not City.riot[h] and not witnesses[h] and d<22^2 and math.abs(e.p.z-v.pos.z)<3.5 then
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
local req=buffer.create(128)
buffer.writeu32(req,0,0x4349E22B)
buffer.writei32(req,4,1050)
buffer.writei32(req,8,1250)
if pose and pose.clear then pcall(pose.clear,h) end
z.ragdollAccepted=call("PED::_REQUEST_RAGDOLL_FOR_PED","h,buf->b",h,req)
end
function Pack.dead(h)
if call("ENTITY::IS_ENTITY_DEAD","h->b",h)==true then return true end
local life=hp(h)
return life~=nil and life<=0 and call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)==true
end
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
Wave.nextHour,Wave.left,Wave.start,Wave.previous=60,0,nil,nil
Wave.nextTry,Wave.model,Wave.near,Wave.born=0,nil,0,0
end
Wave.reset()
local function countPack()
pack, turning = Pack.pending, 0
local near=0
for _, z in pairs(cases) do
pack += 1
if z.phase ~= "hunt" then turning += 1 end
if not z.missing and origin and z.pos and dist2(origin,z.pos)<110^2 then
near+=1
end
end
Wave.near=near
end
local function blockEvents(h,z)
if call("PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h->b",h)==false then
z.blockedByUs=call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
end
if z.phase~="grab" then configure(h,z,true) end
end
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
function City.measure(h)
if h==player or not exists(h) or call("PED::IS_PED_HUMAN","h->b",h)~=true
or call("PED::IS_PED_A_PLAYER","h->b",h)~=false or Pack.dead(h) then return end
local id=model(h)
if id then City.reading[h]=id end
end
function City.publish()
local n,zombies,models=0,0,{}
for h,id in pairs(City.people or {}) do
local z=cases[h]
if z and z.id==id and z.phase~="grab" then
if not z.missing and not z.ghost then zombies+=1 else continue end
else n+=1 end
models[id]=(models[id] or 0)+1
end
City.humans,City.infected,City.models=n,zombies,models
end
function City.variety(fallback,uniforms)
local used=table.clone(City.models or {})
for _,list in ipairs({City.order,City.pending}) do
for _,u in pairs(list) do if u.ped then used[u.id]=(used[u.id] or 0)+1 end end
end
local id,score=nil,math.huge
local function consider(m)
if not m or protected[string.upper(tostring(m))] then return end
local count=used[m] or 0
if not uniforms and count>=3 then return end
local value=count+(if m==City.lastModel then 0.75 else 0)
if value<score then id,score=m,value end
end
if uniforms then
for _,m in ipairs(uniforms) do consider(m) end
else
for h,v in pairs(Pack.history) do
if now-v.seen<12 and not City.street[h] and not City.units[h] and not Pack.patrols[h] then consider(v.id) end
end
end
consider(fallback)
if id then City.lastModel=id end
return id
end
local function beginScratch(h,v)
if attacks[player] or cases[h] or exposed[h] or Pack.full() then return false end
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
if not exists(h) or cases[h] or exposed[h] or Pack.full()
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
if City.reading then City.reading[h]=z.id end
if City.people then City.people[h]=z.id; City.publish() end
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
Pack.zHeld=I.is_down and I.is_down(C.zombie)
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
City.people,City.reading,City.humans,City.infected,City.models,City.lastModel=nil,nil,0,0,{},nil
City.nextAudio,City.audioStep,City.nextCrime,City.incursion,City.gateNext=nil,0,0,nil,0
Wave.reset()
Air.stop(Pack.ob)
Air.damage.clear()
City.reset(Pack.ob)
City.jamTest,City.seen,City.tally,City.nextTally=false,nil,nil,nil
City.resetRiot()
City.zoneReset()
Grid.reset()
Nation.fatal=0
Pack.ob,Pack.obStage,Pack.nextBlips=nil,nil,0
Pack.obMil=nil
Radar.clear()
Pack.regions,Pack.history,Pack.pending,Pack.batch,Pack.alerts,Pack.patrols={},{},0,{},{},{}
Pack.pulse,Pack.nextPolice,Pack.page,Pack.nextBirth,Pack.nextWitness=0,0,0,0,0
Pack.pool,Pack.poolIndex,Pack.policeCooldown=nil,1,{}
Pack.redirects,Pack.seatIndex,Pack.seatNext,Pack.bodyBatch,Pack.routes=0,0,0,nil,nil
Pack.progressed,Pack.directOrders=0,0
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
function Bite.reachable(src,from,h,p)
if not from or not p or math.abs(from.z-p.z)>0.55 then return false end
if src==player and not facing(from,p,if dist2(from,p)<=1.15^2 then -0.18 else 0.02) then return false end
return contact(src,from,h,p,C.biteReach,true)
end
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
if not z and not exposed[h] and Pack.full() then return false end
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
call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY","h,h,b->",h,src,true)
call("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY","h,h,b->",src,h,true)
local dx,dy=a.dx,a.dy
local px,py=p.x-from.x,p.y-from.y
local gap=math.sqrt(px*px+py*py)
a.closest=math.min(a.closest,gap)
if not a.secured and math.abs(p.z-from.z)<=0.55 and gap<=Bite.arm then
a.secured=now
end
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
if not a.landed and (gap<=1.34 or not a.secured) then
if touch and now>=a.at then
Bite.close(src,h,0,0,dt)
if a.stepped then
call("TASK::TASK_STAND_STILL","h,i32->",h,720)
if src~=player then call("TASK::TASK_STAND_STILL","h,i32->",src,720) end
end
else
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
if City.reading then City.reading[h]=z.id end
if City.people then City.people[h]=z.id; City.publish() end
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
sound("bite_nZ"..tostring(1+(bites+spread-1)%3),p,mine,h)
end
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
elseif (not drag and not C.tackle) or not ambient(h,v.id) or (Pack.full() and not exposed[h])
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
sound("bite_nZ"..tostring(1+m.chews%3),p,src==player,h)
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
area.samples=homes
vise.log("Night Fever VI | district saved | infected "..#homes.." | bystanders "..#area.stock)
end
function Pack.noteDeath(n)
Nation.fatal+=n or 1
end
Nation.bounds={1,2,5,10,20,34,40,50,60,90}
Nation.names={"Isolated incidents","Local reports","Public health watch","Emergency declarations",
"Guard mobilization","Evacuation orders","Federal intervention","National emergency",
"Containment crisis","Government collapse"}
Nation.military={"Local police","State police liaison","Medical logistics","Quarantine support",
"National Guard","Evacuation checkpoints","Federal forces","Safe zone command",
"Fallback perimeter","Isolated remnants"}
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
local ob={stage=-1,active=0,pct=0,stab=98,awr=0,peak=0,feed=0,nextFeed=now+18,next=0,
fired={},history={},queue={},samples={},region={},nextNews=0,first=nil,last=gameMinute,
nextPost=0,line1="",line2="",line3="",clock="",mil="Local police",airIndex=0,
lost=0,failed=false,regional=false,national=false,cobalt=false,collapse=false,
sectors={},scorched=0,posts=0,deaths=Nation.fatal,travel=0}
ob.city=Nation.sim.new(gameMinute)
Pack.ob=ob
return ob
end
function Nation.active()
return City.infected or 0
end
function Pack.full()
return pack+exposedCount>=C.cap or (Pack.ob and pack+exposedCount+Pack.ob.city.reserve>=C.cityLimit) or false
end
function Nation.total(ob)
return Nation.tracked()+(if ob then ob.city.reserve else 0)
end
function Nation.pressure(infected,total)
if infected==0 then return 0 end
return math.max(1,math.floor(infected*100/math.max(total,infected)))
end
function Nation.clock(ob)
local year,month,day,h,m=readClock()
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
function Nation.geography(ob,n,_dt)
local samples=ob.samples
if n>0 and not ob.first then ob.first=gameMinute end
if #samples==0 or gameMinute-samples[#samples].at>=5 then
table.insert(samples,{at=gameMinute,n=n})
end
while #samples>1 and samples[2].at<=gameMinute-60 do table.remove(samples,1) end
local base=samples[1].n
ob.growth=n-base
ob.rate=math.clamp(ob.growth/math.max(n,5),-1,1)
end
function Nation.advance(ob,count,total)
local dt=math.max(0,gameMinute-ob.last)
ob.last=gameMinute
Nation.geography(ob,count,dt)
Nation.clock(ob)
ob.active,ob.deaths,ob.peak=count,Nation.fatal,math.max(count,ob.peak)
local n=Nation.pressure(count,total or C.cityLimit)
ob.pct=n
ob.stars,ob.riotLevel,ob.grounded=City.stars(n),City.riots(n),n>=C.groundAt
local st=-1
for i,b in ipairs(Nation.bounds) do if n>=b then st=i-1 end end
local step=st+1
ob.stage,Pack.obStage=st,st
local target=if st<0 then 98 else Nation.order[step]
local pressure=math.min(1,n/50)
target=math.clamp(target+(1-pressure)*math.min(16,math.max(0,st)*3)-math.max(0,ob.rate)*10,2,98)
local change=1-math.exp(-dt/(if ob.stab>target then 42 else 240))
ob.stab+=(target-ob.stab)*change
local aware=if st<0 then 0 else Nation.public[step]
ob.awr+=(aware-ob.awr)*(1-math.exp(-dt/(if aware>ob.awr then 24 else 360)))
ob.regional=n>=36
ob.national=n>=50 and (ob.national or ob.stab<=35 or (ob.stab<=52 and ob.rate>=0.3))
if ob.strain then ob.lost+=dt else ob.lost=math.max(0,ob.lost-dt*2) end
ob.strain=n>=60 and ob.national and ob.stab<=22 and (ob.rate>0.04 or ob.stab<=15)
ob.failed=ob.strain and ob.lost>=30
ob.collapse=n>=90
ob.cobalt=n>=70 and ob.national and (ob.failed or (ob.cobalt and ob.stab<30))
ob.panic=n>=40 or (n>=20 and ob.awr>55)
ob.mil=if ob.collapse then "Military remnants" elseif ob.cobalt then "Cobalt authorized"
    elseif ob.national then "Nationwide martial law" elseif ob.regional then "Regional martial law"
    elseif st<0 then "Standby" else Nation.military[step]
Pack.obMil=ob.mil
local stageName=if ob.collapse then "Government collapse" elseif ob.cobalt then "Operation Cobalt"
    elseif n>=60 then "Containment crisis" elseif ob.national then "Nationwide martial law"
    elseif st==5 and ob.regional then "Regional martial law" elseif st>=0 then Nation.names[step] else "Monitoring"
ob.line1=string.upper(stageName).."   /   DAY "..ob.day
ob.line2=string.format("THREAT   %d / 6 STARS      RIOTS   %d / 3",ob.stars,ob.riotLevel)
ob.line3=string.format("STABILITY %d%%    AWARENESS %d%%",math.floor(ob.stab+0.5),math.floor(ob.awr+0.5))
Nation.once(ob,1,n>=1,"Dispatch","Units requested at an unexplained death. Witnesses report an assault. Cause unknown.")
Nation.once(ob,2,n>=2,"Channel 8","Clips of similar assaults are circulating online. Local hospitals are checking for a common illness.")
Nation.once(ob,5,n>=5,"Health advisory","Hospitals are separating fever patients. The cause of this cluster is still under investigation.")
Nation.once(ob,7,n>=7,"U.S. health bulletin","Federal officials confirm an outbreak of flu-like illness. No common source has been identified.")
Nation.once(ob,10,n>=10,"Governor","A state of emergency is in effect. CDC teams are assisting with local quarantine orders.")
Nation.once(ob,20,n>=20,"Emergency alert","Guard units report to staging areas. Schools will close as hospitals divert patients.")
Nation.once(ob,"grounded",ob.grounded,"Air traffic control","All civilian departures are suspended. Emergency and military flights only.")
Nation.once(ob,34,n>=34,"Governor","Mandatory evacuation orders cover the coastal corridor. Checkpoints open on outbound roads.")
Nation.once(ob,"gridlock",City.jammed(ob) and n>=C.jamAt,"Highway patrol","All civilians must report to "..City.point_.name..". Every road there is at a standstill. Keep the shoulder clear.")
Nation.once(ob,36,ob.regional,"President","I have authorized regional martial law. The military will enforce a curfew from 8 p.m. to 6 a.m.")
Nation.once(ob,40,n>=40,"National desk","Federal forces have deployed. Several power grids are down and emergency rooms have closed.")
Nation.once(ob,"reveal",n>=40 and ob.awr>=60 and ob.first and gameMinute-ob.first>=180,
    "CDC briefing","Doctors have documented movement after confirmed death, including in patients with no recorded bite.")
Nation.once(ob,50,n>=50,"Civil defense","Six-star alert. Military aircraft and armor have been dispatched to infected districts.")
Nation.once(ob,"national",ob.national,"President","Nationwide martial law is now in force. Regional commanders will coordinate shelter and transit.")
Nation.once(ob,60,n>=60,"Joint command","Fallback plans are under review. Remaining units are holding evacuation corridors.")
Nation.once(ob,"grid",n>=C.gridAt and C.blackout,"Civil defense","Leonida has lost power. The grid cannot be restarted. Stay away from downtown.")
Nation.once(ob,"towers",n>=C.gridAt and C.towerFires,"Dispatch","Fires reported at high-rises and buildings across the city. No fire crews are available.")
Nation.once(ob,70,ob.cobalt,"Emergency relay","Conventional containment has failed. Operation Cobalt is authorized over Leonida. Watch for sector warnings.")
Nation.once(ob,90,ob.collapse,"Continuity relay","Federal command is offline. Surviving units are operating independently. Most cities have gone quiet.")
return st
end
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
body="Field teams report "..ob.active.." infected across Leonida."
elseif ob.stage>=1 and ob.feed%3==0 then
source="@harborbus"
body=if ob.collapse then "The road north is empty. We left our bags at the checkpoint."
    elseif ob.pct>=50 then (if ob.gridDown and C.blackout then "Traffic hasn't moved since the lights went out. Soldiers are walking up the line."
else "Traffic hasn't moved since noon. Soldiers are walking up the line.")
    elseif ob.panic then "They closed the crossing. The queue is backed up past our street."
    elseif ob.pct>=20 then "Class is canceled again. The gym is a shelter now."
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
if ob.pct>=50 then return 0.085 end
if ob.regional then
local hr=if lastClock then math.floor(lastClock.minute/60) else 12
if hr>=20 or hr<6 then return 0.12 end
return if ob.pct>=40 then 0.24 else 0.37
end
if ob.pct>=34 then return 0.89 end
local scale=if City.downtown() then 5 else 2
return scale*(if ob.pct>=30 then 0.55 elseif ob.pct>=20 then 0.8 else 1)
end
function Air.ours(h)
return exists(h) and string.upper(tostring(model(h)))==string.upper(Air.model)
end
function Air.stop(ob)
Air.damage.cancel()
if ob then ob.manual,ob.cancel,ob.armed=nil,nil,nil end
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
if level==level and level-z<100 and level-z> -450 then return level+0.4 end
end
return nil
end
City.ground=Air.ground
function Air.downtown(ob)
if ob.downtownHit or (origin.x+16.9)^2+(origin.y+905)^2>395^2 then return nil end
for i=0,31 do
local a=i*math.pi/16
local x,y=-16.9+math.cos(a)*108,-905+math.sin(a)*108
local d=(x-origin.x)^2+(y-origin.y)^2
if d>72^2 and d<390^2 then
local z=Air.ground(x,y,origin.z)
if z and call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z) then return {x=x,y=y,z=z} end
end
end
return nil
end
function Air.effect(ob,s,b)
if not s.manual then ob.downtownHit=true end
ob.plume={center=b,start=now,seen={},fallen=0}
Nation.log(ob,"Emergency alert","Cobalt impact confirmed. Stay clear of the strike area.",true)
end
function Air.casualty(h,puff)
if not puff or now-puff.start>2.5 or puff.seen[h] then return end
puff.seen[h]=true
if h==player or not exists(h) or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
local p=pos(h)
if not p or dist2(p,puff.center)>168^2 then return end
local id=model(h)
if not id or protected[string.upper(tostring(id))] or (permanent[h] and permanent[h].id==id)
or (pinned[h]~=id and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false) then return end
local wasDead=Pack.dead(h)
local food=feedingOn[h]
if food and meals[food] then stopMeal(food) end
if meals[h] then stopMeal(h) end
if exposed[h] then forget(h,true) end
if cases[h] and cases[h].id==id then release(h,cases[h]) end
if not exists(h) or model(h)~=id then return end
if not wasDead then
heal(h,0,h)
if (hp(h) or 1)>0 then return end
Pack.noteDeath()
puff.fallen+=1
end
permanent[h]={id=id,at=now}
if pinned[h]==id then unpin(h) end
end
function Air.aftermath(ob)
local puff=ob.plume
if not puff then return end
local dt=now-puff.start
local b=puff.center
if dt>=15 or dist2(origin,b)>520^2 or not C.airRaids or not C.outbreak then ob.plume=nil; return end
if not C.strikeGlow then return end
if dt<2 then
call("GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",b.x,b.y,b.z+18,255,210,149,240,16*(1-dt/2))
end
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
if ob.manual then z=nil end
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
local downtown=not ob.manual and Air.downtown(ob)
if downtown then x,y,z=downtown.x,downtown.y,downtown.z end
if not z then ob.nextRaid=now+8; return end
ob.airIndex+=1
local theta=ob.airIndex*2.4
local s={target={x=x,y=y,z=z},ux=math.cos(theta),uy=math.sin(theta),jets={},bombs={},launch=false,
start=now,due=now+C.warning,seconds=C.warning,arrivals=0,cell=Wave.tile({x=x,y=y}),impacts=0,
cursor=1,glow=0,lights={},last=now,rendered=false}
ob.strike=s
s.manual=ob.manual
s.altitude=math.max(origin.z+95,z+178)
if downtown or s.manual then
s.nuclear=true
table.insert(s.bombs,{x=x,y=y,z=z,when=s.due,jet=1,core=true})
end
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
if #s.bombs<(if s.nuclear then 8 else 7) then
Nation.log(ob,"Air command","Pass cancelled. Too little ground loaded. Move nearer to street level.",true)
Air.stop(ob); ob.nextRaid=now+40; return
end
Air.damage.begin(s)
vise.log(string.format("Night Fever VI | Cobalt warning | sector %d | %d seconds",s.cell,C.warning))
end
-- One flight controller owns the transform. Never aim or steer the vehicle via a pilot combat task.
function Air.lock(h)
call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
call("ENTITY::SET_ENTITY_HAS_GRAVITY","h,b->",h,false)
call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",h,0,0,0)
call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
end
function Air.track(h,u,x,y,z,dx,dy)
local yaw=math.deg(math.atan2(-dx,dy))%360
local turn=u.yaw and math.abs((yaw-u.yaw+180)%360-180) or 360
local check=now>=(u.verify or 0)
local reset=not u.yaw
if check then
u.verify=now+0.2
local ax,ay,az=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
reset=reset or not az or ax*dx+ay*dy<0.985 or math.abs(az)>0.1
if reset then Air.lock(h) end
end
call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,x,y,z,true,true,false,0)
if reset then call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,0,0,yaw,2,true) end
if reset or turn>0.03 then
call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,yaw)
u.yaw=yaw
end
end
function Air.jet(s,a,t)
local u=t*87+85-(a-1)*26
local side=if a==1 then -25 else 25
return s.target.x+s.ux*u-s.uy*side,s.target.y+s.uy*u+s.ux*side,(s.altitude or s.target.z+178)+(a-1)*12
end
function Air.fly(s,t)
if not s.launch then
s.launch=true
local heading=math.deg(math.atan2(-s.ux,s.uy))%360
for i=1,2 do
local x,y,z=Air.jet(s,i,t)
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
call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,3)
call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,true,true,false)
end
end
end
if a.h and Air.ours(a.h) then
local x,y,z=Air.jet(s,i,t)
Air.track(a.h,a,x,y,z,s.ux,s.uy)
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
if s.impacts==0 and not s.manual then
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
Air.damage.impact(s,b)
if b.core then Air.effect(ob,s,b) end
if not b.core and (s.impacts%2==1 or not s.nuclear) and dist2(b,origin)>30^2 then
call("FIRE::START_SCRIPT_FIRE","v3,f32,i32,f32,i32->i32",b.x,b.y,b.z,4.0,0,1.0,0)
end
s.flash=now
s.burst=b
end
function Air.update(ob)
if not ob then return end
if ob.plume then Air.aftermath(ob) end
if not C.outbreak or not C.airRaids or not player then
Air.stop(ob)
Air.damage.clear()
return
end
if ob.cancel then Air.stop(ob); ob.nextRaid=now+90; return end
Air.damage.tick(ob.strike)
if not ob.manual and (not ob.cobalt or ob.pct<70) then
if ob.strike then Air.stop(ob) end
return
end
local s=ob.strike
if not s then
if ob.manual or now>=(ob.nextRaid or 0) then
Air.schedule(ob)
if ob.manual and not ob.strike then
ob.manual=nil
Nation.log(ob,"Cobalt","Launch failed. Check the HUD, aircraft and target area.",true)
end
end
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
if t< -7 then return end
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
if ob.pct<70 and not s.manual then Air.stop(ob); return end
s.cursor+=1
if (s.jets[b.jet] and s.jets[b.jet].h) or (b.core and flying>0) then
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
if not ob then Air.damage.clear(); return end
if not ob.cobalt and not ob.manual and not ob.strike and not ob.plume and not Air.damage.active() then return end
local ok,why=pcall(Air.update,ob)
if not ok then
report("air response paused",why)
C.airRaids=false
Air.stop(ob)
Air.damage.clear()
end
end
function City.traffic(ob,base)
if not C.outbreak or not ob then return base end
if City.jammed(ob) then return C.jamCars end
if ob.pct<50 then return if ob.pct>=32 then 1.85 else 1.45 end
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
function City.reset(_ob)
City.pressure,City.nextStream=0,0
City.busy,City.nearby=false,0
if N.available() then
City.cap(1)
City.unjam()
City.clearStreet()
end
City.jam=false
City.before=nil
City.serial,City.nextUnit,City.count,City.squad,City.incident,City.caller=0,0,0,nil,nil,nil
City.live,City.req,City.exit,City.units,City.routes=false,nil,nil,{},{}
City.officer=nil
City.uniforms,City.policeModels=nil,nil
end
Grid.steps={
{id="far",name="Distant city lights"},
{id="posts",name="Street lights"},
{id="power",name="Street and window lights"},
{id="facade",name="Building lights"},
{id="lamps",name="Local lighting"},
{id="search",name="Building search"},
{id="fires",name="Flames"},
{id="glow",name="Fire glow"},
{id="objects",name="Every nearby object"},
}
function Grid.wanted(id)
if id=="far" then return C.blackout
elseif id=="power" then return C.blackout and C.nightOff
elseif id=="facade" then return C.blackout and C.buildingLights
elseif id=="posts" then return C.blackout and C.hidePosts
elseif id=="search" or id=="fires" then return C.towerFires
elseif id=="glow" then return C.towerFires and C.fireGlow
elseif id=="lamps" then return C.blackout and C.nearLamps
else return C.blackout and C.nearLamps and C.allObjects end
end
function Grid.store(key,value)
local st=vise.storage
if st and st.set then pcall(st.set,key,value) end
end
function Grid.load()
if Grid.skip then return end
Grid.skip={}
local st=vise.storage
if not st or not st.get then return end
local ok,old=pcall(st.get,"grid_skip")
if ok and type(old)=="table" then for id,v in pairs(old) do if v==true then Grid.skip[id]=true end end end
local ok2,last=pcall(st.get,"grid_step")
if ok2 and type(last)=="string" and last~="" then
Grid.skip[last]=true
Grid.store("grid_skip",Grid.skip)
Grid.store("grid_step","")
vise.log("Night Fever VI 1.29.0 | the game closed during step '"..last.."' last time, skipping it")
end
end
function Grid.allow()
Grid.skip={}
Grid.store("grid_skip",{})
Grid.store("grid_step","")
end
function Grid.unmark()
if Grid.marked then Grid.marked=nil; Grid.store("grid_step","") end
end
function Grid.advance()
local c=Grid.current
if c then
if not Grid.wanted(c.id) then Grid.unmark(); Grid.current=nil; return end
if not Grid.on[c.id] then
if now<c.go then return end
Grid.on[c.id]=true
end
if c.id=="search" and not Grid.searched and now<c.go+12 then return end
if now<c.go+1.25 then return end
vise.log("Night Fever VI | step ok | "..c.name)
Grid.unmark()
Grid.current=nil
end
for _,s in ipairs(Grid.steps) do
if Grid.wanted(s.id) and not Grid.on[s.id] and not Grid.skip[s.id] then
if (s.id=="fires" or s.id=="glow") and not Grid.on.search then continue end
if s.id=="glow" and not Grid.on.fires then continue end
if s.id=="objects" and not Grid.on.lamps then continue end
Grid.current={id=s.id,name=s.name,go=now+(if s.id=="far" then 0 else 0.25)}
Grid.marked=s.id
Grid.store("grid_step",s.id)
vise.log("Night Fever VI | enabling "..s.name)
return
end
end
end
function Grid.farOn()
if Grid.far~=nil and N.available() then call("GRAPHICS::DISABLE_LODLIGHTS","b->",false) end
Grid.far=nil
end
Grid.postNames={"01a","01b","02a","02b","03a","04a","04b","05a","08a","10a","11a","17a","17b","21a","21b","25a"}
function Grid.postShow(r)
if r.x and N.available() then call("ENTITY::REMOVE_MODEL_HIDE","v3,f32,u64,b->",r.x,r.y,r.z,350.0,r.id,false) end
r.x=nil
end
function Grid.postsOn()
for _,r in ipairs(Grid.posts or {}) do Grid.postShow(r) end
Grid.posts,Grid.postPass=nil,false
end
function Grid.postCount()
local n=0
for _,r in ipairs(Grid.posts or {}) do if r.x then n+=1 end end
return n
end
function Grid.hidePosts()
if not Grid.posts then
Grid.posts,Grid.postAt,Grid.nextPost,Grid.postPass={},0,0,false
if vise.mm3_64 then
for _,n in ipairs(Grid.postNames) do
local ok,id=pcall(vise.mm3_64,"prop_am_streetlight_"..n)
if ok and type(id)=="string" then table.insert(Grid.posts,{id=id}) end
end
end
end
if now<Grid.nextPost or #Grid.posts==0 then return end
Grid.nextPost=now+0.25
Grid.postAt=Grid.postAt%#Grid.posts+1
local r=Grid.posts[Grid.postAt]
if r.x and dist2(r,origin)>150^2 then Grid.postShow(r) end
if not r.x and call("OBJECT::DOES_OBJECT_OF_TYPE_EXIST_AT_COORDS","v3,f32,u64,b->b",origin.x,origin.y,origin.z,300.0,r.id,false)==true then
if call("ENTITY::CREATE_MODEL_HIDE","v3,f32,u64,b,b->",origin.x,origin.y,origin.z,350.0,r.id,true,false) then
r.x,r.y,r.z=origin.x,origin.y,origin.z
else Grid.postFail=true end
end
if Grid.postAt==#Grid.posts then Grid.postPass=true end
end
function Grid.lampsOn()
if Grid.dark and Grid.dim>0 and N.available() and World.POOL_OBJECT then
local total=call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_OBJECT) or 0
for i=0,total-1 do
local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_OBJECT,i)
local r=h and Grid.dark[h]
if r and exists(h) and model(h)==r.id and call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",h) then
call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,1.0)
end
end
end
Grid.dark,Grid.dim=nil,0
end
function Grid.douse(t)
for _,f in ipairs(t.fires) do
if f.fx then
if optionalNative("GRAPHICS::DOES_PARTICLE_FX_LOOPED_EXIST","i32->b",f.fx) then
optionalNative("GRAPHICS::STOP_PARTICLE_FX_LOOPED","i32,b->",f.fx,false)
end
f.fx=nil
end
end
end
function Grid.firesOut()
if Grid.towers and N.available() then
for _,t in ipairs(Grid.towers) do Grid.douse(t) end
end
Grid.towers,Grid.job,Grid.searched,Grid.searchFail,Grid.lookedAt=nil,nil,false,nil,nil
Grid.smoke,Grid.inView,Grid.nextSmoke={},0,0
end
function Grid.stop()
if Grid.live then vise.log("Night Fever VI | power failure over | restoring lights") end
Grid.live=false
if N.available() then Grid.power:stop() end
Nation.sim.restore(Grid,vise,call)
Grid.farOn()
Grid.postsOn()
Grid.postFail=nil
Grid.lampsOn()
Grid.firesOut()
Grid.unmark()
Grid.on,Grid.current={},nil
end
function Grid.reset()
Grid.stop()
Grid.broken=nil
end
function Grid.night()
local h=if lastClock then math.floor(lastClock.minute/60) else 0
return h>=20 or h<6
end
function Grid.farOff()
Grid.far=call("GRAPHICS::DISABLE_LODLIGHTS","b->",true)==true
end
function Grid.lamps()
if not Grid.dark then Grid.dark,Grid.dim,Grid.cursor,Grid.nextLight,Grid.pass={},0,0,0,1 end
if now<Grid.nextLight then return end
Grid.nextLight=now+0.034
local kind=World.POOL_OBJECT
if not kind then Grid.noPool=true; return end
local total=call("VISE::_POOL_SNAPSHOT","i32->i32",kind) or 0
if Grid.cursor>=total then
Grid.cursor=0
Grid.pass+=1
for h,r in pairs(Grid.dark) do
if r.pass<Grid.pass-2 then Grid.dark[h]=nil; Grid.dim-=1 end
end
end
local fresh=0
for i=Grid.cursor,math.min(Grid.cursor+23,total-1) do
local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",kind,i)
if not exists(h) or not call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",h) then continue end
if call("ENTITY::IS_ENTITY_ATTACHED_TO_ANY_VEHICLE","h->b",h)==true then continue end
local r=Grid.dark[h]
local p=pos(h)
local id=p and model(h)
if not p or not id then continue end
local d=dist2(p,origin)
if r and r.id~=id then Grid.dark[h]=nil; Grid.dim-=1; r=nil end
if not r and (d>275^2 or fresh>=6 or Grid.dim>=C.lampLimit) then continue end
if not call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",h) then continue end
if r then
r.pass=Grid.pass
if d>320^2 then
call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,1.0)
Grid.dark[h]=nil
Grid.dim-=1
elseif now>=r.again then
r.again=now+0.6
call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,0.0)
end
continue
end
if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false then continue end
if not Grid.on.objects and not call("ENTITY::_GET_ARE_ANY_ENTITY_LIGHTS_ON","h->b",h) then continue end
if call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY","h,f32->",h,0.0) then
Grid.dark[h]={id=id,pass=Grid.pass,again=now+0.6}
Grid.dim+=1
fresh+=1
end
end
Grid.cursor+=24
end
function Grid.status(ob)
local out={}
local function add(text,bad) table.insert(out,{text=text,bad=bad==true}) end
for _,s in ipairs(Grid.steps) do
local state,bad
if Grid.skip and Grid.skip[s.id] then state,bad="SKIPPED, the game closed here last time",true
elseif not Grid.wanted(s.id) then state="off in the menu"
elseif Grid.current and Grid.current.id==s.id and not Grid.on[s.id] then state="starting..."
elseif not Grid.on[s.id] then state="waiting"
elseif s.id=="far" then
state=if Grid.far then "command sent, the game gives no confirmation" else "FAILED, the game refused the command"
bad=not Grid.far
elseif s.id=="power" then state,bad=Grid.power.state,Grid.power.bad
elseif s.id=="facade" then
local f=Grid.facade
state=if f then "hide sent for "..f.hidden.." fixture types, "..f.changed.." lighting overrides" else "starting"
bad=f and f.hidden+f.changed==0
elseif s.id=="posts" then
local n=Grid.postCount()
if Grid.postFail then state,bad="FAILED, the game refused the command",true
elseif not Grid.posts or #Grid.posts==0 then state,bad="FAILED, VISE cannot look up the models",true
elseif n>0 then state="hide command sent for "..n.." kinds"
elseif Grid.postPass then state,bad="none of the known kinds are near you",true
else state="looking" end
elseif s.id=="search" then
local n=Grid.count(false)+Grid.count(true)
state=if Grid.searchFail then "FAILED, see vise.log" elseif Grid.job and not Grid.searched then "looking, "..n.." found"
    elseif n>0 then Grid.count(false).." towers and "..Grid.count(true).." smaller buildings"
    elseif Grid.searched then "nothing found here, go downtown" else "looking"
bad=Grid.searchFail==true or (n==0 and Grid.searched==true)
elseif s.id=="fires" then
state=if failed["tower fires"] then "particle unavailable, smoke fallback" else Grid.flames.." particle effects started"
bad=failed["tower fires"]==true
elseif s.id=="lamps" then state=if Grid.noPool then "FAILED, no object list from VISE" else (Grid.dim or 0).." told to go dark"
else state="on" end
if state~="off in the menu" then add(s.name..": "..state,bad) end
end
if C.blackout and not C.nightOff then add("Windows and signs stay on.") end
if C.towerFires then add("Smoke plumes in view  "..tostring(Grid.inView or 0)) end
return out
end
function Grid.plumes()
if now<(Grid.nextSmoke or 0) then return end
Grid.nextSmoke,Grid.smoke,Grid.inView=now+0.07,{},0
local bx,by=buffer.create(8),buffer.create(8)
for _,t in ipairs(Grid.towers or {}) do
if t.here or Grid.inView>=10 then continue end
local function project(x,y,z)
if call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD","v3,buf,buf->b",x,y,z,bx,by) then
return buffer.readf32(bx,0),buffer.readf32(by,0)
end
return nil,nil
end
local x,y=project(t.x,t.y,t.z+2)
local _,upper=project(t.x,t.y,t.z+10)
if not x or not y or not upper then continue end
local unit=math.clamp(math.abs(upper-y)/8,0.0003,0.014)*(if t.low then 0.6 else 1)
Grid.inView+=1
for i=1,10 do
local age=(now*0.066+i/10+t.x*0.01)%1
table.insert(Grid.smoke,{x=x+age*age*unit*12,y=y-unit*age*66,s=unit*(16+age*30),
heat=0.19*(1-age)^12,alpha=0.98*(1-age^2)*math.min(1,age*18)})
end
end
end
function Grid.report(ob)
if now<Grid.nextReport then return end
Grid.nextReport=now+10
local parts={}
for _,l in ipairs(Grid.status(ob)) do table.insert(parts,l.text) end
local line=table.concat(parts," | ")
if line~=Grid.lastReport then
Grid.lastReport=line
vise.log("Night Fever VI 1.29.0 | blackout status | "..line)
end
end
function Grid.pause()
Grid.probes+=1
if Grid.probes%4~=0 then return end
local job=Grid.job
vise.wait(0)
if not job or Grid.job~=job then error("search stopped",0) end
end
function Grid.probe(x,y,from)
Grid.pause()
local b,v=buffer.create(16),buffer.create(16)
if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,from or Grid.ceiling,b,v) then
local z=buffer.readf32(b,0)
if z==z and math.abs(z)<Grid.ceiling then return z end
end
return nil
end
function Grid.hit(x,y,z,dx,dy,dz,len)
Grid.pause()
local id=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE","v3,v3,i32,h,i32->i32",
    x,y,z,x+dx*len,y+dy*len,z+dz*len,17,player,7)
if type(id)~="number" or id==0 then return nil end
local hit,at,n,e=buffer.create(16),buffer.create(32),buffer.create(32),buffer.create(32)
if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",id,hit,at,n,e,false)~=2 then return nil end
if buffer.readu32(hit,0)==0 then return nil end
return at
end
function Grid.ray(x,y,z,dx,dy,dz,len)
local at=Grid.hit(x,y,z,dx,dy,dz,len)
if not at then return nil end
for _,gap in ipairs({4,8}) do
local ax,ay,az=buffer.readf32(at,0)-x,buffer.readf32(at,gap)-y,buffer.readf32(at,gap*2)-z
local d=ax*dx+ay*dy+az*dz
if d>=0 and d<=len+1 and (ax-dx*d)^2+(ay-dy*d)^2+(az-dz*d)^2<1 then return d end
end
local near,far=0,len
while far-near>0.5 do
local mid=(near+far)/2
if Grid.hit(x,y,z,dx,dy,dz,mid) then far=mid else near=mid end
end
return near
end
function Grid.beside(list,x,y,r)
for _,t in ipairs(list) do if (t.x-x)^2+(t.y-y)^2<r*r then return true end end
return false
end
function Grid.count(low)
local n=0
for _,t in ipairs(Grid.towers or {}) do if not t.here and t.low==low then n+=1 end end
return n
end
function Grid.add(t,d)
table.insert(Grid.towers,t)
vise.log(string.format("Night Fever VI | %s fire | height %d m | distance %d m | fires %d",
    if t.here then "nearby" elseif t.low then "building" else "tower",math.floor(t.z-t.base),math.floor(d),#t.fires))
end
function Grid.wall(x,y,z,dx,dy,d)
local ground=Grid.probe(x-dx*3,y-dy*3)
if not ground or z-ground<5 then return end
local top=Grid.probe(x+dx*3,y+dy*3)
if not top or top-ground<10 or top<z-2 then return end
local low=top-ground<C.towerMin
if Grid.count(low)>=(if low then C.buildingCount else C.towerCount) then return end
local function front(h)
local s=Grid.ray(x-dx*10,y-dy*10,h,dx,dy,0,22)
return s and s-10.6
end
if not front(ground+(z-ground)*0.5) then return end
local size=math.clamp(d/90,1,5)*(if low then 0.6 else 1)
local t={x=x,y=y,z=top,base=ground,low=low,fires={}}
for i,part in ipairs(if low then {0.7} else {0.85,0.55}) do
local h=ground+(top-ground)*part
local s=front(h)
if s then table.insert(t.fires,{x=x+dx*s,y=y+dy*s,z=h,size=size,next=now+i}) end
end
if not low or #t.fires==0 then table.insert(t.fires,{x=x+dx*3,y=y+dy*3,z=top+0.3,size=size,next=now}) end
Grid.add(t,d)
end
function Grid.search(px,py,pz)
local x,y,z=call("CAMERA::GET_GAMEPLAY_CAM_COORD","->v3")
if type(x)~="number" or type(y)~="number" or type(z)~="number" or (x-px)^2+(y-py)^2+(z-pz)^2>30^2 then x,y,z=px,py,pz+2 end
local ax,ay=px-x,py-y
if ax*ax+ay*ay<0.25 then
ax,ay=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",player)
if type(ax)~="number" or type(ay)~="number" or ax*ax+ay*ay<0.01 then ax,ay=0,1 end
end
Grid.sweep=(Grid.sweep or 0)+1
local face=math.atan2(ay,ax)+Grid.sweep*0.119
local rays,hits=0,0
local function full() return Grid.count(false)>=C.towerCount and Grid.count(true)>=C.buildingCount end
for i=0,23 do
local a=face+(if i%2==0 then -i/2 else (i+1)/2)*math.pi/12
for _,up in ipairs(if pz>36 then {-12,-28,4,15,-5,-40} else {28,46,14,6}) do
if full() then break end
local e=math.rad(up)
local dx,dy,dz=math.cos(a)*math.cos(e),math.sin(a)*math.cos(e),math.sin(e)
rays+=1
local d=Grid.ray(x,y,z,dx,dy,dz,800)
if d and d>18 then
hits+=1
local hx,hy=x+dx*d,y+dy*d
if (hx-px)^2+(hy-py)^2>36^2 and not Grid.beside(Grid.towers,hx,hy,68) then Grid.wall(hx,hy,z+dz*d,math.cos(a),math.sin(a),d) end
end
end
end
if not full() then
for i=1,155 do
local a=face+i*2.39996
local r=36+math.sqrt(i)*30
local tx,ty=px+math.cos(a)*r,py+math.sin(a)*r
if Grid.beside(Grid.towers,tx,ty,68) then continue end
local top=Grid.probe(tx,ty)
if not top or top<10 or top>480 then continue end
for j=0,5 do
local low=Grid.probe(tx+math.cos(j*1.0472)*44,ty+math.sin(j*1.0472)*44)
if not low or top-low<10 then continue end
local small=top-low<C.towerMin
if Grid.count(small)>=(if small then C.buildingCount else C.towerCount) then break end
local roof=Grid.probe(tx+3,ty+2)
if not roof or math.abs(roof-top)>4 then break end
local size=math.clamp(r/68,1.6,5)
Grid.add({x=tx,y=ty,z=top,base=low,low=small,
fires={{x=tx,y=ty,z=top+0.4,size=size,next=now},
{x=tx+3,y=ty+2,z=roof+0.5,size=size*0.8,next=now+3}}},r)
break
end
if full() then break end
end
end
vise.log(string.format("Night Fever VI | building search | rays %d | surfaces %d | burning %d towers, %d buildings%s",
    rays,hits,Grid.count(false),Grid.count(true),if Grid.towers[1] and Grid.towers[#Grid.towers].here then ", and fires around you" else ""))
end
function Grid.ignite(f)
f.next=now+2
if f.fx then
local live=optionalNative("GRAPHICS::DOES_PARTICLE_FX_LOOPED_EXIST","i32->b",f.fx)
if live~=false and now<(f.renew or math.huge) then return end
if live~=false then optionalNative("GRAPHICS::STOP_PARTICLE_FX_LOOPED","i32,b->",f.fx,false) end
f.fx=nil
end
f.tries=(f.tries or 0)+1
if f.tries>5 then f.next=now+12; f.tries=0; return end
optionalNative("GRAPHICS::USE_PARTICLE_FX_ASSET","u32->",vise.joaat("core"))
local fx=optionalNative("GRAPHICS::_START_PTFX_LOOPED_AT_COORD","u32,v3,v3,f32,b,b,b,b,i32->i32",
    vise.joaat("ent_amb_fire_bonfire"),f.x,f.y,f.z,0.0,0.0,0.0,C.fireScale*f.size,false,false,false,false,0)
if type(fx)=="number" and fx~=0 then
f.fx,f.tries,f.renew=fx,0,now+24+math.abs(f.x)%8
optionalNative("GRAPHICS::SET_PARTICLE_FX_LOOPED_FAR_CLIP_DIST","i32,f32->",fx,3000.0)
elseif f.tries==5 then
report("tower fires","Particle unavailable. Projected rooftop smoke is still active.")
end
end
function Grid.buildings()
if not Grid.towers then Grid.towers,Grid.nextSearch,Grid.nextFlame={},0,0 end
local towers,lows=0,0
for i=#Grid.towers,1,-1 do
local t=Grid.towers[i]
local over
if t.here then over=(t.x-origin.x)^2+(t.y-origin.y)^2>150^2
elseif t.low then lows+=1; over=lows>C.buildingCount else towers+=1; over=towers>C.towerCount end
if over or (t.x-origin.x)^2+(t.y-origin.y)^2>1500^2 then
Grid.douse(t)
table.remove(Grid.towers,i)
if t.here then continue elseif t.low then lows-=1 else towers-=1 end
end
end
if not Grid.job and (towers<C.towerCount or lows<C.buildingCount) and now>=Grid.nextSearch
and (not Grid.lookedAt or towers+lows<3 or towers<C.towerCount or dist2(Grid.lookedAt,origin)>80^2) then
Grid.lookedAt={x=origin.x,y=origin.y,z=origin.z}
Grid.probes,Grid.ceiling=0,math.max(600,origin.z+300)
Grid.job={x=origin.x,y=origin.y,z=origin.z}
end
end
function Grid.seek()
local job=Grid.job
if not job then return end
local ok,why=pcall(Grid.search,job.x,job.y,job.z)
if Grid.job~=job then return end
Grid.job=nil
Grid.nextSearch=now+(if Grid.count(false)+Grid.count(true)<3 then 6 else 32)
Grid.searched=true
if not ok then
Grid.searchFail=true
vise.log("Night Fever VI 1.29.0 | building search failed | "..tostring(why))
end
end
function Grid.fires()
local lit,due,glow,near,close=0,nil,nil,150^2,math.huge
for _,t in ipairs(Grid.towers) do
for _,f in ipairs(t.fires) do
if f.fx then
lit+=1
local d=(f.x-origin.x)^2+(f.y-origin.y)^2
close=math.min(close,d+(f.z-origin.z)^2)
if d<near then glow,near=f,d end
end

end
end
local score=math.huge
for _,t in ipairs(Grid.towers) do
local burning=false
for _,f in ipairs(t.fires) do if f.fx then burning=true end end
for _,f in ipairs(t.fires) do
local n=f.next+(if not burning then -20 elseif f.fx then 0 else 1)
if now>=f.next and n<score and (f.fx or lit<C.flameLimit) then due,score=f,n end
end
end
Grid.flames,Grid.nearest=lit,if lit>0 then math.sqrt(close) else nil
if due and now>=Grid.nextFlame and (due.fx or lit<C.flameLimit) then
Grid.nextFlame=now+0.13
Grid.ignite(due)
end
if glow and Grid.on.glow and C.fireGlow then
call("GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",glow.x,glow.y,glow.z+3,255,112,34,
    30.0,8*(0.85+0.15*math.sin(now*7)))
end
end
function Grid.update(ob)
if not player then return end
if ob and C.outbreak and ob.pct>=C.gridAt then ob.gridDown=true end
local on=C.outbreak and ob~=nil and ob.gridDown==true
if not on then
if Grid.live then Grid.stop() end
return
end
if not Grid.live then
Grid.load()
Grid.live,Grid.on,Grid.current,Grid.flames=true,{},nil,0
Grid.since,Grid.nextReport,Grid.lastReport=now,now+3,nil
failed["tower fires"]=nil
vise.log("Night Fever VI 1.29.0 | power failure started")
notice("The power grid has failed.")
end
for _,s in ipairs(Grid.steps) do
if Grid.on[s.id] and not Grid.wanted(s.id) then
Grid.on[s.id]=nil
if s.id=="far" then Grid.farOn()
elseif s.id=="power" then Grid.power:stop()
elseif s.id=="facade" then Nation.sim.restore(Grid,vise,call)
elseif s.id=="posts" then Grid.postsOn()
elseif s.id=="search" then Grid.firesOut()
elseif s.id=="lamps" then Grid.lampsOn() end
end
end
Grid.advance()
if Grid.on.far then Grid.farOff() end
if Grid.on.power then
local h=if lastClock then math.floor(lastClock.minute/60) else 12
Grid.power:step(now,origin,h>=21 or h<5,C.moonlight)
end
if Grid.on.facade then Nation.sim.blackout(Grid,vise,call,origin,now) end
if Grid.on.posts then Grid.hidePosts() end
if Grid.on.search then Grid.buildings(); Grid.plumes() end
if Grid.on.fires and Grid.towers then Grid.fires() end
if Grid.on.lamps then Grid.lamps() end
Grid.report(ob)
end
function Grid.run(ob)
if Grid.broken then return end
local ok,why=pcall(Grid.update,ob)
if not ok then
Grid.broken=true
report("blackout stopped",why)
Grid.stop()
notice("The blackout stopped on a script error. See vise.log.",true)
end
end
function City.evacuate(v,p,h)
if not City.live or not Pack.ob or Pack.ob.collapse or Pack.ob.cobalt or now<City.nextCar or City.crews[v] then return end
if City.jam then return end
local r=City.routes[v]
if r and r.h==h and now<r.untilTime then return end
if not ambient(h) or City.units[h] or exposed[h] or call("PED::_IS_PED_A_COP","h->b",h)
or call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",player,false)==v then return end
if not City.exit or dist2(p,City.exit.base)>375^2 then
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
if not City.uniforms then
City.uniforms={}
for _,name in ipairs({"s_m_x_aa_navycombat_00","s_m_x_aa_coastguardtacticalheavy_00","s_m_x_aa_coastguardtacticallight_00"}) do
local id=asset(name)
if id and call("STREAMING::IS_MODEL_A_PED","u64->b",id) then table.insert(City.uniforms,id) end
end
end
return City.variety(if #City.uniforms==0 then Wave.model or "0x4BEC7AD8E68C98D3" else nil,City.uniforms)
end
function City.request(asset)
local scene=City.squad or {}
if scene.kind~="guard" then return end
local modelId=City.uniform(asset)
if not modelId then return end
City.serial+=1
local anchor=scene.at or origin
local distance=if scene.site then 44 else 38
for i=0,6 do
local a=City.serial*2.4+i*1.0472
local r=distance+(if scene.site then 0 else (i%3)*4)
local q=if i==6 then City.road(40) else City.point(anchor,math.cos(a)*r,math.sin(a)*r)
if not q or dist2(q,origin)<34^2 or dist2(q,origin)>108^2 or not City.clearPoint(q) then continue end
local req=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",modelId,q.x,q.y,q.z,math.deg(a)%360)
if req and req>0 then
City.req={id=req,at=now,role=scene.kind or "guard",site=scene.site,model=modelId}
return
end
end
if now>=(City.lastDecline or 0) then
City.lastDecline=now+15
vise.log("Night Fever VI | responder waiting for a spawn point | "..tostring(modelId))
end
end
function City.arrivals()
local req=City.req
if not req then return end
local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",req.id)
if state~=2 and state~=3 and now-req.at<6 then return end
call("VISE::_CREATE_RELEASE","u32->b",req.id)
City.req=nil
if state~=2 and Wave.near>=96 then City.pressure=now+14 end
if state~=2 or not exists(h) or h==player or cases[h] or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
or call("PED::IS_PED_HUMAN","h->b",h)~=true then return end
local id=model(h)
if not id or string.upper(tostring(id))~=string.upper(tostring(req.model)) then return end
City.units[h]={id=id,next=0,role=req.role,site=req.site}
if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=id end
witnesses[h],Pack.patrols[h]=nil,nil
call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
call("PED::SET_PED_ARMOUR","h,i32->",h,100)
call("PED::SET_PED_ACCURACY","h,i32->",h,54)
call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2)
call("PED::SET_PED_COMBAT_MOVEMENT","h,i32->",h,2)
call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
City.arm(h)
vise.log("Night Fever VI | "..req.role.." on scene | model "..tostring(id))
end
function City.engage(h,u,p)
local limit=if u.role=="guard" then 78 else 18+City.level()*10
local nearest,best,second,other=nil,limit^2,nil,limit^2
for target,z in pairs(cases) do
if target~=player and z.phase=="hunt" and z.pos and not z.held and not z.ghost and not z.missing and not z.away and not z.paused then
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
local a=City.incident
local enemy=if a and cases[a.h] and cases[a.h].id==a.id and cases[a.h].phase=="hunt" and visible(a.h)
then a.h elseif visible(nearest) then nearest elseif visible(second) then second else nil
if u.target==enemy and now<u.next then return end
if enemy then
call("PED::REGISTER_TARGET","h,h,b->",h,enemy,true)
call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,enemy,0,16,6000,0)
u.next=now+4
elseif a and cases[a.h] and cases[a.h].id==a.id and exists(a.h) and model(a.h)==a.id then
call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,a.h,3800,8.0,3.6)
u.next=now+3
elseif u.site and City.site==u.site then
City.build(h,u,p)
else
call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,p.x,p.y,p.z,22.0,0.0,0.0,false)
u.next=now+7
end
u.target=enemy
end
function City.patrol(ob,asset)
if not player then return end
local a=City.incident
if a and (not C.police or now>=a.untilTime or not cases[a.h] or cases[a.h].id~=a.id
or City.stars(ob.pct)==0 or cases[a.h].away or cases[a.h].missing or not exists(a.h) or model(a.h)~=a.id) then
City.incident=nil
a=nil
end
City.arrivals()
local count,police,guards,builders=0,0,0,0
local stars=City.stars(ob.pct)
local cp=if not C.police or ob.collapse then 0 elseif City.incursion then 2 elseif stars==0 then 0 else math.min(10,stars*2+(if a then 2 else 0))
local cg=if ob.collapse then 2 elseif stars==6 then 12 elseif ob.pct>=40 then 7 elseif stars>=4 then 3 elseif City.site then 2 else 0
for h,u in pairs(City.units) do
if u.zone then continue end
if not exists(h) or model(h)~=u.id or cases[h] or exposed[h] then
if not cases[h] and not exposed[h] and pinned[h]==u.id then pinned[h]=nil end
City.units[h]=nil
continue
end
if Pack.dead(h) then if City.body then local at=pos(h); if at then City.body(h,at) end end; City.release(h,u); continue end
local p=pos(h)
if not p or dist2(p,origin)>130^2 or (u.role=="police" and police>=cp)
or (u.role=="guard" and guards>=cg) then City.release(h,u); continue end
count+=1
if u.role=="police" then police+=1 else guards+=1 end
if u.site and u.site==City.site then builders+=1 end
if walking(h) and (not City.incursion or h~=City.incursion.officer) then City.engage(h,u,p) end
end
City.count=count
City.law=police
if City.busy and (City.nearby or 0)>=112 then return end
if guards<cg and not City.req and now>=City.nextUnit then
local build=City.site and builders<2 and not a and not ob.collapse
City.squad={kind="guard",site=if build then City.site else nil,at=if build then City.site.gate else origin}
City.nextUnit=now+(if ob.collapse then 22 elseif ob.cobalt then 6 elseif a then 0.6 else 1)
City.request(asset)
end
end
function City.update(ob)
if not C.outbreak or not ob or (ob.pct<50 and not City.jammed(ob)) or not player or ob.cityError then
if City.live then City.reset(nil) end
return
end
if not City.live then
City.routes,City.sweep={},0
City.nextCar,City.nextUnit=0,0
City.live=true
vise.log("Night Fever VI | Guard and evacuation active")
end
local jam=City.jammed(ob)
if jam~=(City.jam==true) then
if not jam then City.unjam() end
City.jam=jam
City.routes={}
if jam then City.startJam() end
vise.log("Night Fever VI 1.29.0 | evacuation gridlock "..(if jam then "started" else "ended"))
if jam then notice("Everyone is heading for "..City.point_.name..". The roads are jammed.") end
end
if now>=City.sweep then
City.sweep=now+2.5
for v,r in pairs(City.routes) do if now>=r.untilTime then City.routes[v]=nil end end
end
end
function City.run(ob)
local ok,err=pcall(City.update,ob)
if not ok then
report("grid response",err)
if ob then ob.cityError=true end
City.reset(nil)
end
end
function City.policeModel(asset)
if not City.policeModels then
City.policeModels={}
for _,name in ipairs({"s_m_x_vc_policedispatch_00","s_f_x_vc_policedispatch_00","s_m_x_vd_policedispatch_00","s_f_x_vd_policedispatch_00"}) do
local id=asset(name)
if id and call("STREAMING::IS_MODEL_A_PED","u64->b",id) then table.insert(City.policeModels,id) end
end
end
return City.variety(City.officer,City.policeModels)
end
function City.endCall()
local c=City.caller
if not c then return end
City.caller=nil
if exists(c.h) and model(c.h)==c.id and c.h~=player then
call("MOBILE::_DESTROY_MOBILE_PHONE_FOR_PED","h,b,b->",c.h,true,false)
end
end
function City.valid(h,u)
return h~=player and exists(h) and model(h)==u.id
end
function City.drop(h,u)
City.street[h],City.crews[h]=nil,nil
if u.ped then
if not cases[h] and not exposed[h] then
if u.kind=="crew" and City.valid(h,u) then call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false) end
if pinned[h]==u.id then unpin(h)
elseif City.valid(h,u) then call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h)) end
end
elseif City.valid(h,u) then
if u.kind=="cruiser" then call("VEHICLE::SET_VEHICLE_SIREN","h,b->",h,false) end
if u.kind=="heli" or u.kind=="plane" or u.kind=="barrier" or u.kind=="tent" then
call("ENTITY::DELETE_ENTITY","buf->",buffer.fromstring(h))
else
call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h))
end
end
end
function City.clearStreet(keep)
local street,crews,pending={},{},{}
City.endCall()
City.busy,City.nearby,City.law=false,0,0
if City.req then call("VISE::_CREATE_RELEASE","u32->b",City.req.id); City.req=nil end
local function line(u) return u.kind=="evac" or u.kind=="driver" end
for id,u in pairs(City.pending) do if keep and line(u) then pending[id]=u else call("VISE::_CREATE_RELEASE","u32->b",id) end end
for h,u in pairs(City.units) do if not u.zone then City.release(h,u) end end
for h,u in pairs(City.street) do
if keep and line(u) then street[h],crews[h]=u,City.crews[h]
elseif u.kind~="evac" then continue
else
local p=if City.valid(h,u) then pos(h) else nil
if p and City.hidden(p) then City.wipe(h,u) end
end
end
for h,u in pairs(City.street) do if not street[h] then City.drop(h,u) end end
City.calmAll()
City.site,City.focus,City.incident,City.squad,City.civilModel=nil,nil,nil,nil,nil
City.incursion,City.candidate,City.nextCrime=nil,nil,now+8
City.riot,City.pending,City.order,City.street,City.crews={},pending,{},street,crews
City.retry,City.queueAt,City.nextRiot,City.trafficAt,City.reportAt={},0,0,0,0
end
function City.point(p,dx,dy)
local buf=buffer.create(64)
local x,y=p.x+dx,p.y+dy
if not call("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",x,y,p.z,true,buf,0) then return end
local q={x=buffer.readf32(buf,0),y=buffer.readf32(buf,4),z=buffer.readf32(buf,8)+0.27}
if (q.x-x)^2+(q.y-y)^2<12^2 and math.abs(q.z-p.z)<5 then return q end
return nil
end
function City.hidden(p)
return call("CAMERA::IS_SPHERE_VISIBLE","v3,f32->b",p.x,p.y,p.z+1,4.0)==false
end
function City.destination()
local a,c=City.incident,City.incursion
if a and cases[a.h] and cases[a.h].id==a.id and not cases[a.h].away and not cases[a.h].missing then return cases[a.h].pos end
if c and City.valid(c.h,c) and not cases[c.h] then return pos(c.h),c end
local target,d=nil,125^2
for _,z in pairs(cases) do
if z.pos and z.phase=="hunt" and not z.missing and not z.away and not z.ghost then
local r=dist2(origin,z.pos)
if r<d then target,d=z.pos,r end
end
end
return target
end
function City.drive(v,u,pilot)
if now<u.next then return end
u.next=now+1.6
local p=pos(v)
local t,c=City.destination()
if not p or not t or now-u.at>65 then City.drop(v,u);return end
local d=dist2(p,t)
local pursuit=c and c.v and exists(c.v) and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",c.v,-1)==c.h
if u.sent and dist2(p,u.p)>20^2 and d<23^2 and not pursuit and (call("ENTITY::GET_ENTITY_SPEED","h->f32",v) or 99)<2 then
if call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",pilot,0,0) then u.exit=now end
return
end
u.sent=call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",v,t.x,t.y,t.z,
    if d>32^2 then 20 else 6,0,0x104083,if pursuit then 6 else 11,8)
end
function City.clearPoint(p)
if not City.hidden(p) or World.get_nearest_ped(p,9,player) or World.get_nearest_vehicle(p,3) then return false end
for _,list in ipairs({City.order,City.pending}) do
for _,u in pairs(list) do if u.p and dist2(p,u.p)<12^2 then return false end end
end
for _,z in pairs(cases) do if z.pos and not z.missing and dist2(p,z.pos)<15^2 then return false end end
return true
end
function City.walker(h,u)
local s=Pack.ob and Pack.ob.city
local p=pos(h)
if not s or not C.outbreak or not p or Pack.dead(h) or not walking(h) or City.busy or not C.spread
or pack+exposedCount>=C.cap or dist2(p,origin)<32^2 or dist2(p,origin)>118^2
or not Nation.sim.move(s,u.district,-1) then City.drop(h,u);return end
City.street[h]=nil
serial+=1
local z={id=u.id,phase="hunt",pos=p,hit=now-C.turn,turned=now,released=true,
phaseOffset=serial*1.17,nextTask=0,nextBite=now+1.2,biteCount=1,severed={},district=u.district,counted=true}
cases[h]=z
crowd[h]=nil
blockEvents(h,z)
survives(h,z)
Pack.walk(h,z,false)
countPack()
City.publish()
end
function City.walkModel(asset)
local id=City.variety(Wave.model)
if id or not asset then return id end
if not City.locals then
City.locals={}
for _,sex in ipairs({"a_m_x_aa_","a_f_x_aa_"}) do
for _,name in ipairs({"daywear_casual_mixed_mid_00","genpop_casual_mixed_low_00","genpop_casual_mixed_mid_00",
"genpoptowners_casual_mixed_low_00","hiphop_casual_mixed_mid_00"}) do
local m=asset(sex..name)
if m and call("STREAMING::IS_MODEL_A_PED","u64->b",m) then table.insert(City.locals,m) end
end
end
end
return City.variety(nil,City.locals)
end
function City.distribute(ob,asset)
local s=ob.city
if not s or not origin then return end
local here=Radar.block(Wave.tile(origin))
s.here=here

if not C.spread or City.busy or now<(City.retry.walker or 0) or now<s.nextWalk or pack+exposedCount>=C.cap or #City.order>=6 then return end
local downtown=City.downtown()
if Wave.near+City.num("walker")>=Nation.sim.goal(s.cells[here],downtown) then return end
s.nextWalk=now+(if downtown then 1.25 else 2.6)
local id=City.walkModel(asset)
if not id then return end
local p,hd=Nation.sim.walkPoint(s,origin,City.point,City.clearPoint)
if p and City.queue("walker",id,p,hd,true) then City.order[#City.order].district=here end
end
function City.road(radius,incident)
local a=City.serial*2.39996
City.serial+=1
for i=0,7 do
local t=a+i*0.785398
local x,y=origin.x+radius*math.cos(t),origin.y+radius*math.sin(t)
if not call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,origin.z) then continue end
local z=Air.ground(x,y,origin.z)
if not z or math.abs(z-origin.z)>8 or not call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,z) then continue end
local q={x=x,y=y,z=z}
if incident and (dist2(incident,q)<85^2 or not City.hidden(q)) then continue end
if World.get_nearest_vehicle(q,6) or World.get_nearest_ped(q,3,player) then continue end
local near=World.get_nearest_vehicle(q,35)
local angle=if near and exists(near) then call("ENTITY::GET_ENTITY_HEADING","h->f32",near) else nil
if angle then angle=math.deg(angle)%360 end
if not angle then
for k=0,5 do
local r=k*math.pi/6
if call("PATH::IS_POINT_ON_ROAD","v3->b",x-11*math.sin(r),y+11*math.cos(r),z)
and call("PATH::IS_POINT_ON_ROAD","v3->b",x+11*math.sin(r),y-11*math.cos(r),z) then
angle=k*30; break
end
end
end
if angle then q.hd=angle; return q end
end
return nil
end
function City.queue(kind,id,p,hd,ped,parent)
if not id or not p or #City.order>=10 then return false end
local site=if kind=="checkpoint" or kind=="barrier" or kind=="tent" then City.site else nil
table.insert(City.order,{kind=kind,id=id,p=p,hd=hd or 0,ped=ped,parent=parent,zone=site})
return true
end
function City.started(h,u)
local k=u.kind
City.street[h]=u
if u.zone and u.zone~=City.site then City.drop(h,u); return end
u.at,u.next=now,0
if u.ped then
if not call("PED::IS_PED_HUMAN","h->b",h) or call("PED::IS_PED_A_PLAYER","h->b",h)~=false then
City.drop(h,u); return
end
if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=u.id else pin(h,u.id) end
if k=="walker" then City.walker(h,u); return end
if u.parent then
local v=u.parent
local unit=City.crews[v]
if not unit or not City.valid(v,unit) or exists(call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)) then
City.drop(h,u); return
end
if k=="crew" then
if unit.kind=="cruiser" or unit.kind=="heli" or unit.kind=="plane" then call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true) end
call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
call("PED::SET_PED_ACCURACY","h,i32->",h,68)
City.arm(h)
end
call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",h,v,-1)
unit.driver,unit.ready=h,now+0.7
call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",v,true,true,false)
if unit.kind=="heli" or unit.kind=="plane" then unit.yaw=nil end
else
call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,u.hd,0)
end
elseif k=="barrier" or k=="tent" then
call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,u.hd)
call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
elseif k=="heli" or k=="plane" or k=="tank" or k=="evac" or k=="cruiser" then
City.crews[h]=u
if k=="heli" or k=="plane" then
if k=="heli" then call("VEHICLE::SET_HELI_BLADES_FULL_SPEED","h->",h)
else call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,3) end
Air.lock(h)
elseif k=="cruiser" then
if not C.police or not call("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH","h,u32->",h,0x8BDE041C) then
City.drop(h,u); City.retry.cruiser=now+12; return
end
call("VEHICLE::SET_VEHICLE_SIREN","h,b->",h,true)
end
end
if k~="civilian" and k~="evac" and k~="driver" then
vise.log("Night Fever VI | live "..k.." | model "..tostring(u.id))
end
end
function City.pump()
local waiting=0
for id,u in pairs(City.pending) do
local status,h=call("VISE::_CREATE_RESULT","u32->i32,h",id)
if status~=2 and status~=3 and now-u.at<7 then waiting+=1; continue end
City.pending[id]=nil
call("VISE::_CREATE_RELEASE","u32->b",id)
if status==2 and h~=player and exists(h) and not cases[h] and not exposed[h]
and string.upper(tostring(model(h)))==string.upper(tostring(u.id)) then
u.id=model(h)
City.started(h,u)
else
City.retry[u.kind]=now+4
if u.ped and Wave.near>=96 then City.pressure=now+14 end
vise.log("Night Fever VI | spawn unavailable "..u.kind.." / "..tostring(u.id))
end
end
if waiting>=3 or #City.order==0 or now<City.queueAt then return end
local u=table.remove(City.order,1)
local p=u.p
if dist2(p,origin)>(if u.kind=="plane" then 550^2 elseif City.jam and (u.kind=="evac" or u.kind=="driver") then 450^2 else 190^2) or (u.parent and not City.crews[u.parent]) then return end
local car=u.parent and City.crews[u.parent]
if u.kind=="cruiser" or (car and car.kind=="cruiser") then
local t=City.destination()
if not t or not C.police or dist2(p,origin)<80^2 or dist2(t,p)<70^2 or not City.hidden(p) then return end
end
if u.kind=="walker" or u.kind=="civilian" then
if not City.clearPoint(p) or dist2(p,origin)<34^2 or dist2(p,origin)>115^2 then return end
end
local id
if u.ped then
id=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",u.id,p.x,p.y,p.z,u.hd)
elseif u.kind=="barrier" or u.kind=="tent" then
id=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",u.id,p.x,p.y,p.z,false)
else
if u.kind~="heli" and u.kind~="plane" and City.inZone(p) then return end
if u.kind~="heli" and u.kind~="plane" and (World.get_nearest_vehicle(p,4) or World.get_nearest_ped(p,2.8,player)) then return end
id=call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",u.id,p.x,p.y,p.z,math.rad(u.hd))
end
City.queueAt=now+0.16
if id and id>0 then
u.at=now
City.pending[id]=u
else City.retry[u.kind]=now+3 end
end
function City.num(k)
local n=0
for _,u in pairs(City.street) do if u.kind==k then n+=1 end end
for _,u in pairs(City.pending) do if u.kind==k then n+=1 end end
for _,u in ipairs(City.order) do if u.kind==k then n+=1 end end
return n
end
function City.needed(k,count)
return now>=(City.retry[k] or 0) and City.num(k)<count
end
function City.escort(v,u,asset)
local k=u.kind
local pilot=u.driver
if not pilot then
if now<(u.hire or 0) then return end
if now-u.at>18 then
if k=="evac" then City.wipe(v,u); return end
City.retry[k]=now+(if k=="heli" or k=="plane" then 60 else 20)
City.drop(v,u)
return
end
u.hire=now+1.5
local modelId=if k=="evac" then City.variety(Wave.model or "0x4BEC7AD8E68C98D3") elseif k=="cruiser" then City.policeModel(asset)
else City.uniform(asset)
local air=k=="heli" or k=="plane"
local foot=if air then City.point(City.focus,27,18) else City.point(u.p,3,0)
if not foot and modelId then
u.attempt=(u.attempt or 0)+1
for i=1,6 do
local a=u.attempt*2.4+i*1.0472
local r=if air then 25+i*3 else 3+i*0.7
local q=City.point(if air then City.focus else u.p,math.cos(a)*r,math.sin(a)*r)
if q and not World.get_nearest_vehicle(q,1.3) and not World.get_nearest_ped(q,1.0,player) then
foot=q
break
end
end
if not foot and air then foot=City.road(40) end
if not foot and k=="evac" and City.jam then foot={x=u.p.x+2.6,y=u.p.y,z=u.p.z+0.6} end
end
if foot and modelId and City.queue(if k=="evac" then "driver" else "crew",modelId,foot,u.hd,true,v) then
u.hire=now+8
end
return
end
if now<u.ready then return end
local person=City.street[pilot]
if k=="cruiser" and u.exit and person and City.valid(pilot,person) and not cases[pilot] and not exposed[pilot] and not Pack.dead(pilot) then
if walking(pilot) then
City.street[pilot]=nil
City.units[pilot]={id=person.id,role="police",next=0}
City.law=(City.law or 0)+1
call("PED::SET_PED_ARMOUR","h,i32->",pilot,100)
call("PED::SET_PED_COMBAT_ABILITY","h,i32->",pilot,2)
City.drop(v,u)
City.retry.cruiser=now+6
vise.log("Night Fever VI | officer arrived by cruiser")
return
elseif now-u.exit<4 then return end
u.exit=nil
end
if not person or not City.valid(pilot,person) or cases[pilot] or exposed[pilot] or Pack.dead(pilot)
or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)~=pilot then
if k=="heli" or k=="plane" then City.retry[k]=now+45 end
City.drop(v,u)
return
end
if k=="cruiser" then City.drive(v,u,pilot); return end
if now<u.next then return end
u.next=now+1.5
local p=pos(v)
if not p then return end
local function drive(t,speed,stop)
call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",v,t.x,t.y,t.z,speed,0,0x104083,stop,8)
end
if k=="evac" and City.jam then City.drivePoint(v,City.pace(p)); u.next=now+30; return end
if k=="evac" then
if not City.corridor then
local a=math.rad(u.hd)
City.corridor={x=p.x-math.sin(a)*440,y=p.y+math.cos(a)*440,z=p.z}
end
drive(City.exit or City.corridor,9.0,5.5)
u.next=now+18
return
end
local target,range=nil,if k=="heli" or k=="plane" then 145^2 else 100^2
for h,z in pairs(cases) do
if h==player or z.phase~="hunt" or z.ghost or z.missing or z.away or z.held or not z.pos then continue end
local d=dist2(p,z.pos)
if d<range then target,range=h,d end
end
if not target or not City.valid(target,cases[target]) or Pack.dead(target) then
if k~="heli" and k~="plane" then drive(City.focus,7,16); u.next=now+6 end
return
end
local t=cases[target].pos
u.target=target
if k=="tank" and range>48^2 then drive(t,7,22); return end
if not sight(v,target,p,t) then
if k=="tank" then drive(t,6,20) end
return
end
if k~="heli" and k~="plane" then call("TASK::TASK_VEHICLE_SHOOT_AT_PED","h,h,f32->",pilot,target,3.0) end
u.coverUntil=now+1.6
if k=="tank" and range>12^2 and dist2(t,origin)>19^2
and (not City.site or dist2(t,City.site.gate)>18^2) and now>=(u.reload or 0) then
u.reload=now+6
call("FIRE::ADD_EXPLOSION","v3,i32,f32,b,b,f32->",t.x,t.y,t.z,12,1.8,true,false,0.25)
end
end
function City.fly()
for h,u in pairs(City.crews) do
if (u.kind~="heli" and u.kind~="plane") or not City.valid(h,u) then continue end
-- Cap the distance advanced after a hitch. Keep the aircraft level while the crew boards.
local dt=math.clamp(now-(u.flightLast or u.at),0,0.12)
u.flightLast=now
u.airTime=(u.airTime or 0)+dt
if u.kind=="plane" then
local d=u.airTime*58
if d>850 then
City.drop(h,u)
City.retry.plane=now+28
continue
end
Air.track(h,u,u.p.x+u.p.dx*d,u.p.y+u.p.dy*d,u.p.z,u.p.dx,u.p.dy)
else
local t=u.airTime*0.094
local co,si=math.cos(t),math.sin(t)
Air.track(h,u,u.p.x+85*(co-1),u.p.y+85*si,u.p.z,-si,co)
end
end
end
function City.build(h,u,p)
local q=u.site
local station=q.posts[q.index] or q.posts[(City.serial%2)+1]
if dist2(p,station)>3.5^2 then
call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,station.x,station.y,station.z,1.1,0,0,false)
u.next=now+3
return
end
if q.index<=#q.posts then
if q.barrier then
City.queue("barrier",q.barrier,station,q.hd,false)
end
q.index+=1
call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,q.hd+180)
else
local first=q.line[1]
if first and exists(first) then
call("TASK::TASK_TURN_PED_TO_FACE_ENTITY","h,h,i32,f32,f32,f32->",h,first,1300,0,0,0)
else
call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,q.gate.x,q.gate.y,q.gate.z,5,0,0,false)
end
end
u.next=now+2
end
function City.screen(ob,asset)
if ob.collapse or ob.pct<7 then
local old=City.site
if old then
City.site=nil
for _,u in pairs(City.units) do if u.site==old then u.site,u.next=nil,0 end end
for _,h in ipairs(old.line) do
local u=City.street[h]
if u then u.joined,u.next=nil,0 end
end
for i=#City.order,1,-1 do if City.order[i].zone==old then table.remove(City.order,i) end end
for h,u in pairs(City.street) do if u.zone==old then City.drop(h,u) end end
end
return
end
if not City.site and (ob.pct<10 or City.zoneUp()) then return end
if not City.site then
local c=City.road(46) or City.road(56) or City.road(34) or City.point(origin,35,29)
if not c or dist2(c,origin)<24^2 then
c=nil
for i=0,9 do
local a=City.serial*2.4+i*0.62832
local r=31+(i%3)*6
local q=City.point(origin,math.cos(a)*r,math.sin(a)*r)
if q and dist2(q,origin)>=24^2 and not World.get_nearest_vehicle(q,4)
and not World.get_nearest_ped(q,2.5,player) then
q.hd=math.deg(a)%360
c=q
break
end
end
end
if not c or dist2(c,origin)<24^2 then return end
local hd=c.hd or 0
local a=math.rad(hd)
local function offset(x,y)
return {x=c.x+x*math.cos(a)-y*math.sin(a),y=c.y+y*math.cos(a)+x*math.sin(a),z=c.z}
end
local q={gate=c,posts={},line={},index=1,assigned=0,hd=hd,offset=offset,admit=now+8,
barrier=asset("prop_am_trafficbarricade_02a") or asset("prop_barrier_work06a") or asset("prop_barrier_work05") or asset("prop_mp_barrier_02b")}
for _,x in ipairs({-3.2,3.2,-6.4,6.4}) do table.insert(q.posts,offset(x,0)) end
City.site=q
City.queue("checkpoint",asset("riot"),offset(-4.7,2),hd+90,false)
City.queue("tent",asset("prop_tent_military_02"),offset(6,7),hd,false)
if not q.barrier then City.queue("checkpoint",asset("burrito"),offset(4.7,2),hd+90,false) end
for h,u in pairs(City.units) do
if u.role=="guard" and not u.site and (q.assigned or 0)<2 then
u.site,u.next=q,0
q.assigned=(q.assigned or 0)+1
end
end
end
local q=City.site
for i=#q.line,1,-1 do
local h=q.line[i]
local u=City.street[h]
if not u or cases[h] or exposed[h] or witnesses[h] or City.riot[h] or not City.valid(h,u)
or Pack.dead(h) or now-u.joined>36 then
table.remove(q.line,i)
if u then u.joined=nil end
end
end
for h,u in pairs(City.street) do
if #q.line>=5 then break end
if u.kind=="civilian" and not u.joined and not u.checked and not witnesses[h] and not City.riot[h]
and not cases[h] and not exposed[h] and City.valid(h,u) and walking(h) then
u.joined,u.next=now,0
table.insert(q.line,h)
end
end
for i,h in ipairs(q.line) do
local u=City.street[h]
local p=pos(h)
if not p or now<u.next or not walking(h) then continue end
local destination=q.offset(0,-1.6*i)
if i==1 and dist2(p,destination)<3^2 and now>=q.admit then
destination=q.offset(0,10)
q.admit=now+5
u.checked,u.joined=true,nil
table.remove(q.line,1)
end
call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,destination.x,destination.y,destination.z,0.85,0,0,false)
u.next=now+3
end
end
require("nfvi_riot").install(City,{call=call,exists=exists,ambient=ambient,walking=walking,dist2=dist2,log=vise.log,
cases=function() return cases end,exposed=function() return exposed end,witnesses=function() return witnesses end,feedingOn=function() return feedingOn end,
crowd=function() return crowd end,patrols=function() return Pack.patrols end,origin=function() return origin end,player=function() return player end,clock=function() return now end})
require("nfvi_zone").install(City,{call=call,optional=optionalNative,exists=exists,pos=pos,model=model,dist2=dist2,world=World,walking=walking,log=vise.log,
sight=function(...) return sight(...) end,notice=notice,civil="0x4BEC7AD8E68C98D3",dead=function(h) return Pack.dead(h) end,pin=function(h,id) pinned[h]=id end,unpin=function(h) pinned[h]=nil end,
cases=function() return cases end,exposed=function() return exposed end,origin=function() return origin end,player=function() return player end,clock=function() return now end})
function City.population()
local size=Wave.near
for h in pairs(crowd) do
if not cases[h] and not City.units[h] then size+=1 end
end
for h in pairs(City.units) do if not cases[h] then size+=1 end end
size=math.max(size,(City.infected or 0)+(City.humans or 0))
if City.jam then size=math.max(0,size-City.num("driver")) end
City.nearby=size
if size>=86 or Wave.near>=68 then
City.busy=true
elseif size<=64 and Wave.near<=50 then
City.busy=false
end
end
function City.densities(ob)
local foot=Nation.density(ob)
local cars=City.traffic(ob,foot)
if ob and not City.busy and (City.riotTest or ob.pct<50) and City.riots(ob.pct)>0 then foot=math.max(foot,1.6) end
if City.jammed(ob) then cars=if City.full() then 1 else C.jamCars; if City.busy then foot=math.min(foot,if (City.nearby or 0)>=112 then 0.12 else 0.65) end; return foot,cars end
if not City.busy or not ob then return foot,cars end
if (City.nearby or 0)>=112 then return math.min(foot,0.12),math.min(cars,0.5) end
return math.min(foot,0.65),math.min(cars,if ob.pct>=32 then 1.35 else 0.95)
end
function City.field(ob,asset)
if not City.focus or dist2(origin,City.focus)>145^2 then
if City.focus then City.clearStreet(City.jam) end
City.retry,City.queueAt,City.nextRiot,City.trafficAt,City.reportAt={},0,0,0,0
City.focus=origin
City.corridor=nil
end
City.population()
City.asset=asset
City.room()
City.distribute(ob,asset)
for h,u in pairs(City.street) do
local p=if City.valid(h,u) then pos(h) else nil
local flight=if u.parent then City.crews[u.parent] else u
local limit=if flight and flight.kind=="plane" then 625 elseif flight and flight.kind=="heli" then 295 elseif City.jam and flight and flight.kind=="evac" then 450 else 172
if not p or dist2(origin,p)>limit^2 or (u.ped and (cases[h] or exposed[h] or Pack.dead(h)))
or (u.parent and not City.crews[u.parent]) or (u.kind=="evac" and now-u.at>(if City.jam then 1e6 else 78))
or ((u.kind=="heli" or u.kind=="tank") and (ob.pct<40 or ob.collapse))
or (u.kind=="plane" and (ob.pct<50 or ob.collapse or ob.cobalt))
or (u.kind=="cruiser" and (not C.police or ob.collapse or (ob.pct<2 and not City.incursion))) then
if u.kind=="evac" and p and dist2(origin,p)>limit^2 then City.wipe(h,u) else City.drop(h,u) end
elseif u.kind=="civilian" and now>=(u.check or u.at+4) and not u.joined and not City.riot[h] and not witnesses[h]
and not feedingOn[h] and (not City.incursion or City.incursion.h~=h) and walking(h) then
if dist2(p,u.last or u.p)<1.2^2 then
u.hd=(u.hd+137.5)%360
local a=math.rad(u.hd)
local q=City.point(p,13*math.cos(a),13*math.sin(a))
if q and dist2(p,q)>4^2 then
call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,q.x,q.y,q.z,2.0,0.0,0.0,false)
else call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,u.hd,0) end
end
u.last,u.check=p,now+4.5
end
end
City.screen(ob,asset)
City.patrol(ob,asset)
City.unrest(ob)
for h,u in pairs(City.crews) do City.escort(h,u,asset) end
City.crime(ob)
City.ambient(ob)
if ob.collapse or (City.busy and City.nearby>=112) then return end
local function vehicle(kind,n,id,r)
if not id or #City.order>6 or not City.needed(kind,n) then return end
City.retry[kind]=now+2.3
local p=City.road(r)
if p then City.queue(kind,id,p,p.hd,false) end
end
local goalLaw=if ob.pct>=20 then 4 elseif ob.pct>=5 or City.incident then 2 else 1
if C.police and (ob.pct>=2 or City.incursion) and City.needed("cruiser",goalLaw-(City.law or 0)) then
local target=City.destination()
if target then
City.retry.cruiser=now+3
local q=City.road(108+City.serial%30,target)
if q then City.queue("cruiser",asset("stanierg2"),q,q.hd,false) end
end
end
if ob.pct>=5 then vehicle("ambulance",1,asset("ambulance"),56) end
if ob.pct>=40 then
local tank=asset("rhino")
vehicle("tank",if ob.pct>=50 then 2 else 1,tank or asset("apc"),54)
if City.needed("heli",1) then
for _,name in ipairs({"buzzard","annihilator","polmav"}) do
local heli=asset(name)
if heli and call("VEHICLE::IS_THIS_MODEL_A_HELI","u64->b",heli) then
local c=City.focus
City.queue("heli",heli,{x=c.x+85,y=c.y,z=c.z+86},0,false)
break
end
end
City.retry.heli=now+8
end
end
if ob.pct>=50 and not ob.cobalt and City.needed("plane",1) then
City.retry.plane=now+9
if call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",Air.model)
and call("VEHICLE::IS_THIS_MODEL_A_PLANE","u64->b",Air.model) then
local c=City.focus
City.flyby=(City.flyby or 0)+1
local heading=(City.flyby*137.5)%360
local dx,dy=-math.sin(math.rad(heading)),math.cos(math.rad(heading))
City.queue("plane",Air.model,{x=c.x-dx*410,y=c.y-dy*410,z=c.z+136,dx=dx,dy=dy},heading,false)
end
end
if (ob.pct>=32 or City.jam) and not ob.cobalt then
local names={"burrito","buffalo6","stanierg2","emperor"}
vehicle("evac",if City.jam then 0 elseif City.busy then 4 elseif ob.pct>=50 then 12 elseif ob.pct>=45 then 8 else 5,
    asset(names[City.serial%4+1]),43+City.serial%29)
end
local n=0
for h in pairs(crowd) do
if not cases[h] and not City.units[h] and not Pack.patrols[h] then n+=1 end
end
local goal=if ob.cobalt then 3 elseif ob.pct>=50 then 14 elseif ob.regional then 22 elseif City.downtown() then 76 else 40
if (City.riotTest or ob.pct<50) and City.riots(ob.pct)>0 and not ob.cobalt then goal=math.max(goal,70) end
if City.busy then goal=0 end
if n<goal and City.needed("civilian",math.min(goal,if City.downtown() or City.riotTest then 40 else 20)) and now>=City.trafficAt then
City.trafficAt=now+(if City.downtown() then 0.9 else 1.9)
local p,hd=Nation.sim.walkPoint(ob.city,origin,City.point,City.clearPoint)
local id=City.variety(Wave.model or "0x4BEC7AD8E68C98D3")
if id and p then
City.civilModel=id
City.queue("civilian",id,p,hd,true)
end
end
if now>=City.reportAt then
City.reportAt=now+24
local function live(k)
local total=0
for _,u in pairs(City.street) do if u.kind==k then total+=1 end end
return total
end
vise.log(string.format("Night Fever VI | street | active %d responders %d civilians %d tanks %d helicopters %d evac %d",
    ob.active,City.count,n,live("tank"),live("heli"),live("evac")))
end
end
City.gun=0x5875B5DC
function City.arm(h)
if City.gunReady==nil then City.gunReady=call("WEAPON::IS_WEAPON_A_GUN","u32->b",City.gun)==true end
if not City.gunReady then return end
call("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,City.gun,true,0,false,false,0)
end
function City.shoot(source,u,pilot)
local aerial=pilot~=nil
local h=pilot or source
local target=u.target
if not target or target==player or h==player or now<(u.volley or 0) then return end
if aerial and (now>(u.coverUntil or 0) or now<(u.ready or 0)) then return end
u.volley=now+0.31
local z=cases[target]
if not z or z.phase~="hunt" or z.away or z.held or z.paused or z.missing or attacks[player] and attacks[player].target==target then return end
if not City.valid(target,z) or not City.valid(source,u) or Pack.dead(target) then return end
if aerial then
local crew=City.street[h]
if not crew or not City.valid(h,crew) or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",source,-1)~=h then return end
end
if cases[h] or exposed[h] or Pack.dead(h) then return end
if call("PED::IS_PED_SHOOTING","h->b",h) then u.volley=now+1.1;u.rounds=0;return end
local p,t=pos(source),pos(target)
if not p or not t then return end
local d=dist2(p,t)
if d<3^2 or d>(if aerial then 145^2 else 78^2) or dist2(t,origin)<3^2 then return end
if not sight(source,target,p,t) then return end
local dx,dy,dz=t.x-p.x,t.y-p.y,t.z-p.z
local k=math.clamp(((origin.x-p.x)*dx+(origin.y-p.y)*dy+(origin.z-p.z)*dz)/d,0,1)
if (p.x+k*dx-origin.x)^2+(p.y+k*dy-origin.y)^2+(p.z+k*dz-origin.z)^2<2.3^2 then return end
if City.gunReady==nil then City.gunReady=call("WEAPON::IS_WEAPON_A_GUN","u32->b",City.gun)==true end
if not City.gunReady then return end
if not aerial then
local w=buffer.create(16)
if not call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",h,w,0,false)
or buffer.readu32(w,0)~=(u.gun or City.gun) then if not u.zone then City.arm(h) end;return end
end
local offset=(if aerial then 3.4 else 0.85)/math.sqrt(d)
local x,y=p.x+offset*dx,p.y+offset*dy
local height=if aerial then p.z+offset*dz-1.2 else p.z+0.45
if not call("MISC::SHOOT_SINGLE_BULLET_BETWEEN_COORDS","v3,v3,i32,b,u32,h,b,f32,b->",
    x,y,height,t.x,t.y,t.z+(if (u.rounds or 0)==2 then 0.65 else 0.17),if aerial then 42 else 30,true,u.gun or City.gun,h,true,650.0,false) then return end
u.rounds=(u.rounds or 0)+1
if u.rounds>=3 then u.rounds=0;u.volley=now+(if aerial then 1.85 else 1.35)
else u.volley=now+0.15 end
end
function City.cover()
if now<(City.nextCover or 0) then return end
City.nextCover=now+0.065
for v,u in pairs(City.crews) do
if (u.kind=="heli" or u.kind=="plane") and u.driver then City.shoot(v,u,u.driver) end
end
for h,u in pairs(City.units) do
if u.role=="guard" or (u.role=="police" and City.level()>=3) then City.shoot(h,u,nil) end
end
end
function City.holdFlight(v,id)
if not C.outbreak or not Pack.ob or not Pack.ob.grounded or City.crews[v] or id==Air.model
or not call("VEHICLE::IS_THIS_MODEL_A_PLANE","u64->b",id)
or call("ENTITY::IS_ENTITY_IN_AIR","h->b",v)~=false
or (call("ENTITY::GET_ENTITY_SPEED","h->f32",v) or 99)>4
or call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",player,false)==v then return end
local pilot=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)
if exists(pilot) and ambient(pilot) and not cases[pilot] and not City.units[pilot]
and call("PED::_IS_PED_A_COP","h->b",pilot)==false then
call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",v,false,true,false)
call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",pilot,0,0)
end
end
function City.crime(ob)
local c=City.incursion
if not C.crime or ob.collapse or ob.cobalt then City.incursion=nil; return end
if not c then
if now<(City.nextCrime or 0) then return end
local a=City.candidate
if a and now-a.at<5 and City.valid(a.h,a) and exists(a.v) and model(a.v)==a.vehicleId
and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",a.v,-1)==a.h then c=a end
if not c then
for h,v in pairs(crowd) do
if not v.wet and not City.units[h] and not City.riot[h] and not witnesses[h] and not Pack.patrols[h]
and not City.street[h] and dist2(origin,v.pos)>12^2 and dist2(origin,v.pos)<60^2
and exists(h) and ambient(h,v.id) and walking(h) then c={h=h,id=v.id}; break end
end
end
if not c then return end
City.candidate=nil
c.untilTime,c.next,c.chase=now+32,0,now+10
City.incursion=c
City.nextCrime=now+(if City.downtown() then 45 else 72)+math.min(90,ob.pct)
end
local h=c.h
if now>=c.untilTime or not City.valid(h,c) or cases[h] or exposed[h] or not ambient(h,c.id)
or (not c.armed and call("PED::_IS_PED_A_COP","h->b",h)) then City.incursion=nil;return end
local p=pos(h)
if not p or dist2(origin,p)>125^2 then City.incursion=nil;return end
if now<c.next then return end
c.next=now+1.75
local cop
if C.police then
for officer,u in pairs(City.units) do
if u.role=="police" and City.valid(officer,u) and not cases[officer] and walking(officer) then cop=officer;break end
end
end
c.officer=cop
if c.v and exists(c.v) and model(c.v)==c.vehicleId and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",c.v,-1)==h then
if call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",player,false)==c.v
or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",c.v) then City.incursion=nil;return end
if now<c.chase then
local dx,dy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",c.v)
if dx and dy then call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",c.v,p.x+dx*155,p.y+dy*155,p.z,16,0,0x104083,4,8) end
elseif (call("ENTITY::GET_ENTITY_SPEED","h->f32",c.v) or 99)<2 then
call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
else call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",c.v,p.x,p.y,p.z,1,0,0x104083,2,8) end

elseif cop and walking(h) and pos(cop) and dist2(p,pos(cop))<40^2 and sight(h,cop,p,pos(cop)) then
if not c.armed then
call("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
City.arm(h)
c.armed=true
end
call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,cop,0,16,5500,0)
call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",cop,h,0,16,5500,0)
end
end
function City.ambient(ob)
if not C.ambience or not vise.audio or not vise.audio.play_at or now<(City.nextAudio or 0) then return end
City.audioStep=(City.audioStep or 0)+1
local index=(City.audioStep-1)%3+1
if ob.collapse or (ob.pct<2 and index==1) then index=3 end
local level=City.stars(ob.pct)
local quiet=if ob.collapse then 0.2 elseif level>=6 then 0.42 elseif level>=4 then 0.7 else 1
City.nextAudio=now+(11+City.audioStep%7)/quiet
local angle=City.audioStep*2.4
local radius=if index==2 then 6 else 45
local file=({"sirens","static","hollow"})[index]
local ok,id=pcall(vise.audio.play_at,"NightFeverVI/"..file..".wav",origin.x+math.cos(angle)*radius,
    origin.y+math.sin(angle)*radius,origin.z+1,{volume=0.4*quiet,near=4,far=135})
if ok and type(id)=="number" then sounds[id]=now+11
else
local event=({"SIREN_DISTANT","RADIO_STATIC","WIND_GUST"})[index]
optionalNative("AUDIO::PLAY_SOUND_FROM_ENTITY","u64,u64,h->",vise.joaat(event),vise.joaat("AMBIENT"),player)
end
end
function City.service()
if City.caller and (now>=City.caller.stop or cases[City.caller.h]) then City.endCall() end
if not C.outbreak or not Pack.ob or not player then
if City.focus then City.clearStreet() end
return
end
if not City.focus then return end
City.pump()
if next(City.crews) then City.fly() end
City.cover()
end
function Pack.outbreak()
if not C.outbreak then return end
local ob=Pack.ob or Nation.start()
if now<ob.next then return end
ob.next=now+0.5
countPack()
Nation.sim.advance(ob.city,gameMinute,Radar.block(Wave.tile(origin)),Nation.active(),
    math.max(0,C.cityLimit-pack-exposedCount),if C.spread then C.cityRate else 0)
Nation.advance(ob,Nation.total(ob),C.cityLimit)
Nation.news(ob)
local function broadcast(text,_duration)
Nation.log(ob,"Field report",text,false)
end
local function asset(name)
if not Nation.catalog then
Nation.catalog={ambulance="0x3B0670BEA7102573",apc="0x3E44C05A19E2EBBD",riot="0x0BB9FDEFC4BDE3DB",
rhino="0x833F7939ECB6A4E3",polmav="0x58FC7079F9A30ABA",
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
local ok,err=pcall(City.field,ob,asset)
if not ok then report("street response",err) end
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
function Wave.tile(p)
local col=math.clamp(math.floor((p.x+5600)/560),0,19)
local row=math.clamp(math.floor((p.y+4000)/500),0,19)
return 1+col+20*row
end
function Wave.clock()
if not C.outbreak or not C.spread or C.hourly<=0 then
Wave.left,Wave.nextHour,Wave.start=0,gameMinute+60,nil
return
end
if not Wave.start then
Wave.start,Wave.nextTry,Wave.nextHour=now,now+12,gameMinute+60
Wave.left,Wave.expire=C.hourly,now+50
elseif gameMinute>=Wave.nextHour then
Wave.nextHour,Wave.left,Wave.nextTry,Wave.expire=gameMinute+60,C.hourly,now,now+45
end
if City.busy or Wave.left<=0 or now<Wave.nextTry or now>Wave.expire or Pack.full() or not City.people then return end
Wave.nextTry=now+2
local pick,id,p,best=nil,nil,nil,-1
for h,v in pairs(crowd) do
if City.people[h]~=v.id or h==player or cases[h] or exposed[h] or feedingOn[h] or Doors.claims[h]
or City.units[h] or Pack.patrols[h] or witnesses[h] or City.riot[h] or permanent[h] or v.wet
or (City.street[h] and City.street[h].kind~="civilian") then continue end
local d=dist2(origin,v.pos)
if d<14^2 or d>105^2 then continue end
local close=false
for _,z in pairs(cases) do if z.pos and not z.missing and dist2(v.pos,z.pos)<12^2 then close=true;break end end
if close then continue end
local spacing=if Wave.previous then dist2(Wave.previous,v.pos) else d
local score=math.min(spacing,50^2)+(if d<42^2 then 12000 else 0)+(if d<66^2 then 3000 else 0)
if spacing<16^2 or score<best or not exists(h) or not walking(h) or not ambient(h,v.id)
or call("PED::_IS_PED_A_COP","h->b",h) then continue end
local q=pos(h)
if not q or dist2(origin,q)<14^2 or dist2(origin,q)>105^2 or (Wave.previous and dist2(q,Wave.previous)<16^2) then continue end
pick,id,p,best=h,v.id,q,score
end
if not pick or not p then return end
local h=pick
pin(h,id)
serial+=1
local z={id=id,phase="turn",pos=p,hit=now,at=now+1.3,released=true,from=p,site=p,
phaseOffset=serial*1.17,nextTask=0,nextBite=0,biteCount=0,severed={},counted=true}
cases[h]=z
crowd[h]=nil
Wave.previous,Wave.left,Wave.nextTry,Wave.born=p,Wave.left-1,now+4,Wave.born+1
blockEvents(h,z)
survives(h,z)
City.publish()
Pack.noteDeath()
alarm(h,p)
vise.log(string.format("Night Fever VI | local carrier %.0f %.0f | humans %d infected %d",p.x,p.y,City.humans,City.infected))
end
function Pack.remote()
if now<(Pack.pulse or 0) then return end
Pack.pulse=now+0.46
for h,v in pairs(Pack.history) do
if now-v.seen>12 then Pack.history[h]=nil end
end
if not C.outbreak and Pack.ob then Pack.ob.city.last=gameMinute end
if C.outbreak then
local ok,why=pcall(Pack.outbreak)
if not ok then
report("outbreak paused",why)
C.outbreak=false
end
end
end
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
z.stalls,z.directCheck,z.stride,z.strideUntil=0,nil,nil,nil
if not z.swimming then stopActivity(h,z,true) end
end
function City.room()
if now<(City.nextStream or 0) then return end
if not (City.busy and Wave.near>=68) and (Wave.near<96 or now>=(City.pressure or 0)) then return end
City.nextStream=now+0.7
local best,range=nil,42^2
for h,z in pairs(cases) do
if not z.pos or z.held or z.phase~="hunt" or z.swimming or z.target or z.vehicle
or z.missing or z.stream or z.paused or z.away or attacks[h] or meals[h] or rams[h]
or pinned[h]~=z.id then continue end
local d=dist2(origin,z.pos)
if d>range and exists(h) and model(h)==z.id and call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)==false then
best,range=h,d
end
end
if best then
cases[best].stream=true
unpin(best)
end
end
function Pack.missing(h,z)
z.paused=true
if z.phase=="grab" then return end
z.missing=z.missing or now
if z.stream and (City.busy or Wave.near>=88) and dist2(origin,z.pos)>32^2 then return end
if now-z.missing<2.5 or now<(z.retry or 0) or z.held or attacks[h] or meals[h] then return end
local q=Pack.spot(z)
if not q then return end
z.stream=nil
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
local at=table.find(area.records,r)
if not at then return false end
table.remove(area.records,at)
Pack.pending-=1
serial+=1
local z={id=r.id,pos=p,phase="hunt",released=true,turned=now,phaseOffset=serial*1.17,nextTask=0,nextBite=now+0.45,
biteCount=1,severed={},area=area,hit=now-C.turn,site=p}
cases[h]=z
if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then pinned[h]=z.id else pin(h,z.id) end
blockEvents(h,z)
survives(h,z)
Pack.arrive(h,z,p)
stain(h,FACE)
stain(h,CHEST_L)
vise.log("Night Fever VI | remote case active | waiting "..Pack.pending)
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
if C.outbreak and City.busy and dist2(origin,r.pos)>32^2 then continue end
local q=Pack.spot(r)
if not q then return end
local req=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",r.id,q.x,q.y,q.z,0.0)
if req and req>0 then Pack.job={req=req,area=area,record=r,start=now} end
return
end
end
end
Radar.limit=192
Radar.life=45
Radar.designs={
new={size=0.82,color=0xFFBE39,stock=0x96085F9C},
hunt={size=0.60,color=0xFF424F,stock=0x333FC632},
last={size=0.62,color=0xFF6771,stock=0x333FC632},
site={size=0.64,color=0xFFBE39,stock=0x96085F9C},
group={size=0.84,color=0xFF5463,stock=0x333FC632},
}
function Radar.bridge(f,...)
if type(f)~="function" then return nil end
local ok,v=pcall(f,...)
if ok and type(v)=="number" and v~=0 then return v end
return nil
end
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
local row=Radar.bridge(api.row_add,"nfvi_cases",{label="Night Fever - Infected"})
Radar.rows={cases=row}
local made=0
for kind,d in pairs(Radar.designs) do
local name="nfvi_"..kind
local sprite=nil
if api.sprite_add then
local rgba=Radar.icon(kind,d.color)
sprite=Radar.bridge(api.sprite_add,name,{width=24,height=24,rgba=rgba,shape="square"})
or Radar.bridge(api.sprite_add,name,{width=24,height=24,rgba=rgba})
end
local category=row
local stock=if kind=="group" then 0x001C0047 else 0x00100023
local style=Radar.bridge(api.style_add,name,{parent=0x85C4987B,sprite=sprite or stock,
category=category,size=d.size,sprite_color=if sprite then 0xFFFFFF else d.color,frame_color=0x1A1119})
if sprite and style then made+=1 end
Radar.styles[kind]={id=style,sprite=sprite,stock=stock}
end
vise.log(string.format("Night Fever VI | map icons %d/5 | filter rows %d",made,if row then 1 else 0))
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
if not z.pos or z.ghost then continue end
local t=z.turned or z.hit
local words=if z.phase=="grab" then "Bite in progress"
    elseif z.phase=="turn" then "Turning"
    elseif t and now-t<Radar.life then "Newly infected"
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
Radar.stats={total=total,exact=exact,recent=recent,waypoint=waypoint}
return list
end
function Radar.place(row)
local pin=Radar.pins[row.key]
local h=row.h
if h and row.key:sub(1,1)=="z" and (not cases[h] and not exposed[h] or (cases[h] and cases[h].ghost)) then
if pin then Radar.remove(row.key,pin) end
return
end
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
if s.total>0 and now>=(Radar.reportAt or 0) then
Radar.reportAt=now+25
local pins=0
for _ in pairs(Radar.pins) do pins+=1 end
vise.log(string.format("Night Fever VI | map %d pins | %d located | %d recent",
    pins,s.total,s.recent))
end
end
end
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
advanceClock()
processPendingSever()
handleAttacks()
movePieces(false)
feedGround()
if scan then incubate(); countPack() end
local batch=Pack.slice("guard",7,true)
if pack>85 then
for h,z in pairs(Pack.slice("localWalk",3,true)) do batch[h]=z end
end
for h,z in pairs(cases) do
if z.away and dist2(origin,z.pos)>110^2 and now<(z.horizonCheck or 0) then
if not batch[h] or not z.health or z.missing or not exists(h) or (hp(h) or z.health)>=z.health then continue end
z.horizonCheck=0
end
local far=dist2(origin,z.pos)>150^2
if far and z.phase~="grab" and not z.held and not attacks[h] and not meals[h] then
if z.district and batch[h] and Pack.ob and not rams[h] and (not Pack.job or Pack.job.row~=z) then
local live=exists(h) and model(h)==z.id
if not live or call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)==false then
if not live or not Pack.dead(h) then Nation.sim.move(Pack.ob.city,Radar.block(Wave.tile(z.pos)),1) end
release(h,z)
continue
end
end
z.away,z.paused=true,true
if not batch[h] or now<(z.horizonCheck or 0) then continue end
z.horizonCheck=now+1.8
if exists(h) and model(h)==z.id and call("PED::IS_PED_A_PLAYER","h->b",h)==false then
z.missing=nil
if ((hp(h) or 1)<=0 and not C.headshots) or not survives(h,z) then
permanent[h]={id=z.id,at=now}
release(h,z)
elseif z.stream then
unpin(h)
else
retain(h,z.id,z)
end
else
z.missing=z.missing or now
z.horizonCheck=now+0.85
end
continue
end
if z.away then
if not batch[h] then continue end
z.away,z.returned,z.guard,z.keepUntil=nil,true,0,nil
z.stalls,z.directCheck,z.stride,z.strideUntil=0,nil,nil,nil
Pack.resume(z)
end
local due=z.phase=="turn" and not z.released and now>=z.hit+0.88
if not due and not z.held and (not batch[h] or (not scan and now<(z.guard or 0))) then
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
if currentModel~=z.id then
release(h,z)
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
if z.stream and p and ((not City.busy and Wave.near<88) or dist2(origin,p)<32^2) then
z.stream=nil
pin(h,z.id)
end
if not z.stream then retain(h,z.id,z) end
if not p or (p.x==0 and p.y==0 and p.z==0 and dist2(origin,p)>100^2) then
z.paused=true
continue
end
z.pos=p
if z.phase=="grab" then continue end
if z.phase=="hunt" and now>=(z.visualCheck or 0) then
z.visualCheck=now+0.65
local drawable=call("ENTITY::DOES_ENTITY_HAVE_DRAWABLE","h->b",h)
local physical=call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",h)
if drawable~=true or physical~=true then
z.ghost,z.paused=true,true
else
if z.ghost then Pack.resume(z) end
z.ghost=nil
if dist2(p,origin)<90^2 and not z.held then
if call("ENTITY::IS_ENTITY_VISIBLE","h->b",h)==false then
call("ENTITY::SET_ENTITY_VISIBLE","h,b,b->",h,true,false)
end
if (call("ENTITY::GET_ENTITY_ALPHA","h->i32",h) or 255)<200 then call("ENTITY::RESET_ENTITY_ALPHA","h->",h) end
if walking(h) and call("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",h)==true then
call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false)
end
end
end
end
if z.ghost then continue end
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
if not z.paused and not swimming and (call("PED::IS_PED_CLIMBING","h->b",h) or call("PED::IS_PED_JUMPING","h->b",h)) then
z.paused=true
end
if now>=(z.actionUntil or 0) and not swimming and not z.paused and not z.held and not meals[h] and not rams[h] and not attacks[h] then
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
local rate=math.max(0.62,0.93+0.10*math.sin(cycle)-0.32*math.max(0,math.cos(cycle))^6)
if C.sprint and (z.runUntil or 0)>now and not attacks[h] and not meals[h] then
rate=1.55+0.10*math.sin(2*cycle)-0.25*math.max(0,math.cos(2*cycle))^4
if Grid.night() then rate=math.min(1.8,rate+0.14) end
end
if now<(z.strideUntil or 0) then rate=math.max(rate,1.15) end
z.rate=call("PED::SET_PED_MOVE_RATE_OVERRIDE","h,f32->",h,rate)
elseif z.rate then
call("PED::_CLEAR_PED_MOVE_RATE_OVERRIDE","h->",h)
z.rate=nil
end
local flavorOk,flavorErr=pcall(function()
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
end
local function noticeBody(h,p,vehicle)
if exposed[h] and exposed[h].corpse and vehicle then
exposed[h].car=vehicle
return
end
if not C.riseDead or exposed[h] or cases[h] or Pack.full()
or dist2(origin,p)>C.bodies^2 or not exists(h) or h==player
or call("PED::IS_PED_A_PLAYER","h->b",h)~=false
or call("PED::IS_PED_HUMAN","h->b",h)~=true
or (not pinned[h] and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false) then return end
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
City.body=noticeBody
function Swim.wet(h)
return call("PED::IS_PED_SWIMMING","h->b",h)==true or call("PED::IS_PED_SWIMMING_UNDER_WATER","h->b",h)==true
end
function Swim.bite(src,h)
local mine=src==player
local hunter=cases[src]
if not mine and (not C.spread or not hunter or hunter.phase~="hunt" or now<hunter.nextBite) then return false end
if not h or not exists(src) or not exists(h) or h==player or cases[h] or feedingOn[h] or Doors.claims[h]
or (Pack.full() and not exposed[h]) or (exposed[h] and exposed[h].wake)
or attacks[src] or meals[src] or rams[src] or (mine and now<ready) then return false end
local id=ambient(h)
if not id or not Swim.wet(h) or not (Swim.wet(src) or walking(src)) then return false end
local from,p=pos(src),pos(h)
if not contact(src,from,h,p,1.36) then return false end
serial+=1
local z={id=id,phase="grab",phaseOffset=serial*1.17,pos=p,swimming=true,
nextTask=0,nextBite=0,biteCount=0,severed={},released=true}
pin(h,id)
cases[h]=z
pack+=1
turning+=1
witnesses[h]=nil
blockEvents(h,z)
Swim.protect(h,z,true)
takeBite(src,{},h,z,from,p)
z.fall=false
if mine then ready=now+1.1; Bite.tap=nil
else Pack.resume(hunter);hunter.nextBite=now+0.9 end
return true
end
function Swim.playerBite()
local best,d=nil,1.36^2
for h,v in pairs(crowd) do
if v.wet and not cases[h] and dist2(origin,v.pos)<=d and facing(origin,v.pos) then best,d=h,dist2(origin,v.pos) end
end
return best and Swim.bite(player,best)
end
function Swim.board(src,z,boat)
local b=Swim.boats[boat]
if not b or now<(z.boardAt or 0) or not exists(boat) or model(boat)~=b.id or
    (call("ENTITY::GET_ENTITY_SPEED","h->f32",boat) or 99)>3.2 or not Swim.wet(src) then return false end
local p=pos(src)
if not p then return false end
local x,y,dz=call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS","h,v3->v3",boat,p.x,p.y,p.z)
local lo,hi=buffer.create(64),buffer.create(64)
if not dz or math.abs(dz)>2.4 or not call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX","h,buf,buf->",boat,lo,hi) then return false end
local width,length=buffer.readf32(hi,0),buffer.readf32(hi,4)
if width<0.4 or width>6 or length<0.7 or length>16 then return false end
local dx,dy=math.max(0,math.abs(x)-width),math.max(0,math.abs(y)-length)
if dx*dx+dy*dy>1.25^2 then return false end
local vx,vy=b.p.x-p.x,b.p.y-p.y
local mag=math.max(0.1,math.sqrt(vx*vx+vy*vy))
if mag<0.4 or not sight(src,boat,p,{x=p.x+vx/mag*0.45,y=p.y+vy/mag*0.45,z=p.z+0.8},true) then return false end
call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(-vx,vy)))
call("TASK::TASK_CLIMB","h,b->",src,true)
call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",src,vx/mag*2.3,vy/mag*2.3,4.9)
z.boardAt,z.nextTask,z.actionUntil,z.deck=now+2.8,now+1.2,now+0.95,boat
return true
end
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
or (not pinned[person] and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",person)) then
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
local k=math.min(0.6,3/math.max(1,math.sqrt(dist2(z.pos,b.p))))
local near={x=b.p.x+(z.pos.x-b.p.x)*k,y=b.p.y+(z.pos.y-b.p.y)*k,z=b.p.z+0.7}
if not sight(src,chosen,z.pos,near) then
z.avoidBoat,z.avoidUntil=chosen,now+1.6
return nil
end
end
return chosen
end
function Swim.pursue(src,z,prey)
if prey and crowd[prey] and crowd[prey].wet and dist2(z.pos,crowd[prey].pos)<=1.65^2 and Swim.bite(src,prey) then return true end
if z.deck and not z.swimming then
local b=Swim.boats[z.deck]
if b and dist2(z.pos,b.p)<8^2 then
if not z.boarded then
z.boarded=true
vise.log("Night Fever VI | boarder reached vessel")
end
if not prey then
if now>=z.nextTask then
call("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY","h,h,v3,f32,i32,i32->",src,z.deck,0,0,1,1.8,1400,0)
z.nextTask=now+1.2
end
return true
end
else z.deck,z.boarded=nil,nil end
end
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
if boat and z.swimming and dist2(z.pos,Swim.boats[boat].p)<14^2 and Swim.board(src,z,boat) then return true end
if now<z.nextTask then return true end
if boat and z.swimming and (blocked or dist2(z.pos,Swim.boats[boat].p)<5.5^2) then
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
function Pack.scanSeats()
local bodies=C.riseDead and not Pack.full()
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
local near=p and dist2(p,origin)<=C.bodies^2
if not near or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)~=false then continue end
local id=model(v)
if not id then continue end
if not call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id) then
if not near then continue end
City.holdFlight(v,id)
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
if bodies and near then noticeBody(h,pos(h) or p,v) end
else
if C.police and not City.officer and not City.street[h] and not City.units[h]
and call("PED::_IS_PED_A_COP","h->b",h) then
City.officer=ambient(h)
end
if seat==-1 then driver=h end
end
end
end
if C.outbreak and C.crime and driver and not blocked and not City.incursion and not City.crews[v]
and not City.street[driver] and not City.units[driver] and not exposed[driver] and dist2(origin,p)>15^2
and dist2(origin,p)<68^2 and call("PED::_IS_PED_A_COP","h->b",driver)==false then
local who=ambient(driver)
if who then City.candidate={h=driver,id=who,v=v,vehicleId=id,at=now} end
end
if traffic and driver and not blocked and (not City.incursion or City.incursion.h~=driver) then City.evacuate(v,p,driver) end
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
if not scan and not Pack.pool then return end
local kind=World.POOL_PED
local total=call("VISE::_POOL_SNAPSHOT","i32->i32",kind) or 0
local start=if Pack.pool and Pack.poolIndex<total then Pack.poolIndex else 0
local stop=math.min(total,start+18)
if start==0 or not City.reading then City.reading={} end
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
if Pack.ob and Pack.ob.plume then Air.casualty(h,Pack.ob.plume) end
City.measure(h)
crowd[h],animals[h],Pack.patrols[h]=nil,nil,nil
if h==player or cases[h] or feedingOn[h] or Doors.claims[h] or not exists(h) then continue end
local p=pos(h)
if not p or dist2(origin,p)>radius^2 then continue end
if Pack.dead(h) then
noticeBody(h,p)
elseif not (exposed[h] and exposed[h].wake) and (walking(h) or ((hunting or player) and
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
Wave.model=id
end
elseif hunting and C.animals and walking(h) and call("PED::IS_PED_HUMAN","h->b",h)==false
and call("PED::IS_PED_A_PLAYER","h->b",h)==false
and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false then
local animalId=model(h)
if animalId then animals[h]={id=animalId,pos=p,animal=true,seen=now} end
end
end
end
if not Pack.pool then
City.people,City.reading=City.reading,nil
City.publish()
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
and (not Pack.full() or exposed[h]) and dist2(origin,v.pos) <= (range+3.0)^2 and exists(h) then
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
q.force=math.clamp((call("ENTITY::GET_ENTITY_SPEED","h->f32",src) or 0)/7,0,1)
rams[src]=q
if C.blood then call("GRAPHICS::_REQUEST_SCRIPTED_DECAL_TEXTURES","i32->",-904046344) end
return true
end
function Doors.occupant(q,door)
if door>3 then return nil end
local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",q.v,door-1)
if h==player and not Doors.claims[h] and not attacks[h] and not meals[h] and not rams[h]
and now>=(Pack.hero.bittenUntil or 0) and call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h)==true then
return h,playerModel
end
if h==player or not exists(h) or cases[h] or feedingOn[h] or Doors.claims[h] or attacks[h]
or (Pack.full() and not exposed[h]) or (exposed[h] and exposed[h].wake)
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
if not h or src==h or (attacks[player] and attacks[player].target==h) then return end
ram.pull={target=h,id=id,door=door,at=now}
Doors.claims[h]=ram
if src==player then ready=now+4.2 end
end
function Doors.release(src,ram)
if cases[src] and not meals[src] then
local z=cases[src]
Pack.resume(z)
if not ram.pull then z.carAfter=now+4.5+math.abs(math.sin(z.phaseOffset))*2 end
end
if ram.pull and Doors.claims[ram.pull.target]==ram then
Doors.claims[ram.pull.target]=nil
if src==player and not meals[src] then ready=now+0.15 end
end
rams[src]=nil
end
function Doors.pull(src,r)
local a=r.pull
local h=a.target
if now-a.at>3.95 or (src~=player and not C.spread) or not exists(h) or (if h==player then src==player or model(h)~=a.id else not ambient(h,a.id))
or cases[h] or feedingOn[h] or Doors.claims[h]~=r or (exposed[h] and exposed[h].wake)
or (Pack.full() and not exposed[h]) then return false end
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
a.retry=now+0.86
if src~=player then call("TASK::TASK_STAND_STILL","h,i32->",src,550) end
return true
end
if call("PED::IS_PED_SITTING_IN_ANY_VEHICLE","h->b",h)~=false then
if not exists(r.v) or model(r.v)~=r.id or (call("ENTITY::GET_ENTITY_SPEED","h->f32",r.v) or 99)>1.4
or call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.v,a.door-1)~=h then return false end
if a.retry and now>=a.retry then
a.retry=if now-a.at<2.5 then now+0.85 else nil
call("VEHICLE::SET_VEHICLE_DOOR_OPEN","h,i32,b,b->",r.v,a.door,false,false)
call("TASK::TASK_LEAVE_ANY_VEHICLE","h,i32,i32->",h,0,0)
end
return true
end
if not walking(h) then return true end
if exists(r.v) and model(r.v)==r.id and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",r.v,a.door-1)==h then return true end
local d=dist2(from,p)
if d>1.55^2 then
if src~=player and now>=(a.step or 0) then
call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",src,h,450,0.54,3.4)
a.step=now+0.40
end
return true
end
if not sight(src,h,from,p) then return true end
call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(from.x-p.x,p.y-from.y)))
if h==player then
if d>1.36^2 or not cases[src] or model(src)~=cases[src].id then return true end
if not a.bite then a.bite=now;return true end
if now-a.bite<0.24 then return true end
Pack.hero.bittenUntil=now+6
stain(src,FACE)
stain(h,CHEST_L)
call("PED::APPLY_DAMAGE_TO_PED","h,i32,i32,h,b,u32->",h,18,0,src,false,0)
notice("Pulled out and bitten",true)
return false
end
if startMeal(src,h,{id=a.id,pos=p},r) then
vise.log("Night Fever VI | pulled occupant | seat "..(a.door-1).." | "..(if src==player then "player" else "AI"))
end
return false
end
local function impact(src,q,ram)
local v=q.v
Doors.breakGlass(src,q,ram)
local old=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v) or 1.0
local hit=if q.part=="bonnet" then 0.21 elseif q.part=="boot" then 0.19 else 0.15
hit*=1+0.55*(ram.force or 0)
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
if r.punch then
local p=if exists(src) then pos(src) else nil
if not z or z~=r.owner or not p or z.ghost or not C.cars or dt>1.15 or model(src)~=z.id
or not exists(r.v) or model(r.v)~=r.id or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",r.v)
or (call("ENTITY::GET_ENTITY_SPEED","h->f32",r.v) or 99)>3.5 then Doors.release(src,r)
elseif dt>=0.42 and not r.done then
local x,y,height=call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS","h,v3->v3",r.v,p.x,p.y,p.z)
if height and math.abs(x)<1.3 and y>=0 and y<=r.y1+0.18 and height>0.25 and height<2.5
and sight(src,r.v,p,pos(r.v),true) then
r.done=true
call("VEHICLE::SMASH_VEHICLE_WINDOW","h,i32->",r.v,6)
stain(src,HANDS)
z.carAfter=now+0.55
end
end
continue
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
elseif q.window==6 and q.d>0.4 and q.d<2.45 and now>=(z.hoodAt or 0)
and (Doors.occupant(q,0) or Doors.occupant(q,1)) and walking(src) then
z.hoodAt,z.actionUntil=now+6,now+0.95
call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(-q.tx,q.ty)))
call("TASK::TASK_JUMP","h,b->",src,true)
local speed=math.clamp((q.d+1.2)/0.61,2.8,5.4)
call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",src,q.tx*speed,q.ty*speed,4.6)
q.start,q.owner,q.punch,q.src=now,z,true,src
rams[src]=q
return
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
function Pack.breach()
if now<(City.gateNext or 0) or Wave.near<4 then return end
City.gateNext=now+0.48
if not City.gates then
City.gates={}
if vise.mm3_64 then
for _,name in ipairs({"prop_gate_airport_01","prop_gate_farm_01a","prop_gate_military_01",
"prop_gate_prison_01","prop_gate_docks_ld","prop_gate_frame_01","prop_gate_cult_01_l",
"prop_gate_cult_01_r","prop_fnclink_03gate5","prop_fnclink_02gate1","prop_fnclink_02gate2",
"prop_fnclink_03gate1","prop_fnclink_03gate2","prop_fnclink_03gate3","prop_fnclink_03gate4",
"prop_fnclink_06gate2","prop_fnclink_06gate3","prop_gate_docks_ld","prop_am_gate_01a"}) do
local ok,m=pcall(vise.mm3_64,name)
if ok and m then City.gates[string.upper(tostring(m))]=true end
end
end
end
local tested=0
for h,z in pairs(Pack.slice("gates",8,true)) do
if z.phase~="hunt" or z.held or z.swimming or not z.pos or not exists(h) then continue end
local o=World.get_nearest_object(z.pos,4.8)
if not exists(o) or not call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",o) then continue end
local u=City.street[o]
local id=model(o)
local own=u and u.id==id and u.kind=="barrier"
if not own and (not City.gates[string.upper(tostring(id))] or call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",o)~=false) then continue end
if call("ENTITY::IS_ENTITY_ATTACHED","h->b",o) or (call("ENTITY::GET_ENTITY_SPEED","h->f32",o) or 99)>0.4 then continue end
local p=pos(o)
if not p then continue end
local n,x,y=0,0,0
for k,a in pairs(cases) do
if a.phase=="hunt" and not a.away and not a.paused and not a.held and not a.missing and a.pos
and dist2(p,a.pos)<4.6^2 and exists(k) and model(k)==a.id then
n+=1; x+=p.x-a.pos.x; y+=p.y-a.pos.y
end
end
if n>=4 then
local len=math.max(1,math.sqrt(x*x+y*y))
call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",o,false)
call("ENTITY::SET_ENTITY_DYNAMIC","h,b->",o,true)
call("PHYSICS::ACTIVATE_PHYSICS","h->",o)
call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",o,3.1*x/len,3.1*y/len,0.65)
call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",o,-3.7*y/len,3.7*x/len,0)
City.gateNext=now+4
return
end
tested+=1
if tested>=2 then break end
end
end
local function hunt(scan)
local hunters=Pack.slice("hunt",if pack>85 then 6 else 4,scan)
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
if z.phase~="hunt" or z.held or z.ghost or now<(z.actionUntil or 0) or z.paused or rams[src] or attacks[src] or meals[src] then continue end
if not exists(src) or model(src)~=z.id then continue end
if (now<z.nextBite or now<(z.detourUntil or 0)) and not z.swimming then
if not z.roam and not z.target then Pack.walk(src,z,false) end
continue
end
local probes=0
local best,score=nil,(if Grid.night() then C.hunt*1.7 else C.hunt*1.18)^2
if C.spread and (not Pack.full() or exposedCount>0) then
local shortlist={}
for h,v in pairs(crowd) do
if cases[h] or feedingOn[h] or Doors.claims[h] or (Pack.full() and not exposed[h]) then continue end
local d=dist2(z.pos,v.pos)
if d>=score or math.abs(v.pos.z-z.pos.z)>=(if z.swimming or v.wet then 15 else 5.5)
or (shortlist[5] and d>=shortlist[5].d) then continue end
if (not z.swimming and d>=(if Grid.night() then 12 else 5)^2 and claims[h] and claims[h]~=src)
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
if not best and C.spread and (not Pack.full() or exposedCount>0)
and dist2(z.pos,origin)>C.release^2 and now>=(z.probeAt or 0) then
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
if best then claims[best],z.stride=src,nil end
if Swim.pursue(src,z,best) then continue end
if not best then
z.runUntil=0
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
if z.vehicle then z.stride=nil end
if rams[src] then busy+=1 end
continue
end
z.roam,z.vehicle,z.lookCar=nil,nil,0
local v=crowd[best] or animals[best]
if score<7.0^2 then
local here,there=pos(src),pos(best)
if not here or not there then continue end
z.pos,v.pos,score=here,there,dist2(here,there)
end
if C.tackle and C.sprint and not v.animal and not v.wet and score>2.2^2 and score<4.8^2
and (z.charge==best or (Grid.night() and (call("ENTITY::GET_ENTITY_SPEED","h->f32",src) or 0)>2.6)) and now>=(z.leapAfter or 0)
and math.abs(v.pos.z-z.pos.z)<1.1 and walking(src) and walking(best) and ambient(best,v.id)
and sight(src,best,z.pos,v.pos) then
local dx,dy=v.pos.x-z.pos.x,v.pos.y-z.pos.y
local k=math.min(7.3,math.sqrt(score)*1.8)/math.sqrt(score)
call("ENTITY::SET_ENTITY_HEADING","h,f32->",src,math.deg(math.atan2(-dx,dy)))
call("TASK::TASK_JUMP","h,b->",src,true)
call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",src,dx*k,dy*k,2.6)
z.leapAfter,z.charge,z.chargeUntil,z.target,z.actionUntil=now+3.6,best,now+1.6,best,now+0.23
Bite.following[src]=nil
continue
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
local dist=math.sqrt(score)
local speed=math.clamp(2.60+dist*0.14,2.60,4.4)
if C.sprint and dist>1.30 then
speed=City.speed()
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
z.target,z.nextTask=best,now+(if rush then 0.72 elseif dist<14 then 0.93 else 1.54)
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
return call("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == false
and call("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == false
and call("VISE::_IS_MISSION_ACTIVE", "->b") == false
end
local function tick()
if player and C.outbreak and Pack.ob and N.available() then 
local dm,traffic=City.densities(Pack.ob)
call("PED::SET_PED_DENSITY_MULTIPLIER_THIS_FRAME","f32->",dm)
call("PED::SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME","f32,f32->",dm,dm)
City.cap(if City.jammed(Pack.ob) then C.jamCars else 1)
City.reach(City.jam==true)
call("VEHICLE::SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME","f32->",traffic)
if City.jammed(Pack.ob) then optionalNative("VEHICLE::_SET_VEHICLE_DENSITY_MULTIPLIER_ON_ROADS_THIS_FRAME","f32->",traffic) end
end
local start=I.just_pressed(C.zombie) or (not player and I.is_down and I.is_down(C.zombie) and not Pack.zHeld)
Pack.zHeld=I.is_down and I.is_down(C.zombie)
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
local zoneOk,zoneErr=pcall(City.zoneRun,Pack.ob)
if not zoneOk then report("quarantine zone",zoneErr); pcall(City.zoneReset) end
City.census()
Grid.run(Pack.ob)
local streetOK,streetErr=pcall(City.service)
if not streetOK then report("street service",streetErr) end
Air.run()
updateRams()
updateBlood()
scanCrowd(scan)
Pack.respond()
if scan then react() end
if bite and onFoot and now>=ready then Bite.tap={expires=now+0.42,nextTry=now} end
if Bite.tap and now>=Bite.tap.nextTry then
if now>Bite.tap.expires then
Bite.tap=nil
notice(if Pack.full() then "Infection limit reached." else "Face a pedestrian within "..C.biteReach.." m.")
elseif now>=ready then
bite=true
Bite.tap.nextTry=now+0.075
end
end
if scan or bite then
if bite and afloat and Swim.playerBite() then bite=false end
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
if not onFoot then notice("Swim within reach and face a swimmer.")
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
if not z.ghost and not z.missing and not z.away then mark(z.pos, z.phase) end
end
end
hunt(scan)
if scan then Pack.breach() end
updatePoses(onFoot)
end
vise.events.on("vise.mods.restore_all", function() restore = true end)
vise.on_unload(function(reason)
Grid.unmark()
if reason ~= "shutdown" then reset(true) end
Radar.unload()
end)
vise.on_tick(function() Grid.seek() end)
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
function Air.draw(w,h,ob)
if ob and ob.plume and C.strikeGlow and C.airRaids and C.outbreak then
local plume=ob.plume
local dt=now-plume.start
if dt<0.6 then
UI.draw_rect(0,0,w,h,1,0.99-0.15*dt,0.96-0.26*dt,0.88*math.clamp(1-dt/0.6,0,1)^2,0)
end
end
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
label(x+15,y+9,if s.manual then "COBALT  /  LIVE STRIKE" elseif s.nuclear then "DOWNTOWN  /  NUCLEAR STRIKE" else "COBALT  /  AIRSTRIKE",alert)
label(x+width-64,y+9,if left>0 then string.format("T-%02d",left) else "LIVE",white)
label(x+15,y+29,string.format("SECTOR %03d    %d m %s    /    %s",s.cell,s.distance or 0,s.bearing or "",
    if left>9 then "TAKE COVER" elseif left>0 then "JETS INBOUND" else "IMPACTS"),white)
UI.draw_rect(x+15,y+54,width-30,4,0.31,0.19,0.13,1,2)
UI.draw_rect(x+15,y+54,(width-30)*math.clamp((s.due-now)/s.seconds,0,1),4,alert[1],alert[2],alert[3],1,2)
if left>0 then s.rendered=true end
end
function Grid.draw(w,h,ob)
if not Grid.live then return end
if C.towerFires and UI.draw_image then
for i,p in ipairs(Grid.smoke or {}) do
local side=h*p.s
UI.draw_image(if i%2==1 then "NightFeverVI/plume-a.png" else "NightFeverVI/plume-b.png",
    p.x*w-side*0.5,p.y*h-side*0.60,side,side*1.2,0.028+p.heat,0.026+p.heat*0.22,0.025,p.alpha)
end
end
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
function Nation.tracked()
local n=Pack.pending
for _,z in pairs(cases) do if z.phase~="grab" then n+=1 end end
return n
end
function Nation.menu(ob)
if not ob or not C.outbreak then return end
UI.text(string.format("THREAT  %d / 6 stars    RIOTS  %d / 3",ob.stars or 0,ob.riotLevel or 0))
UI.text(if ob.grounded then "Civilian departures suspended" else "Civilian flights open")
UI.text(ob.line1)
UI.text(ob.line2)
UI.text(ob.line3)
UI.text("Military   "..ob.mil)
local s=ob.city
if s then
UI.text("Infected statewide   "..Nation.num(s.reserve+Nation.tracked()).."   Off screen   "..Nation.num(s.reserve))
UI.text("District reserves   Here "..Nation.num(s.cells[s.here or 1]).."   Downtown "..Nation.num(s.cells[8]))
if UI.button(if s.show then "Hide district counts" else "Show district counts") then s.show=not s.show end
if s.show then
UI.text("North at top    * Your district    D Downtown")
for row=4,0,-1 do
local cells={}
for col=1,5 do
local i=5*row+col
table.insert(cells,(if s.here==i then "*" else "")..(if i==8 then "D" else "")..Nation.num(s.cells[i]))
end
UI.text(table.concat(cells,"   /   "))
end
end
end
local law,army,air,armor,rioters=0,0,0,0,0
for _,u in pairs(City.units) do if u.role=="police" then law+=1 elseif not u.civil then army+=1 end end
for _ in pairs(City.riot) do rioters+=1 end
for _,u in pairs(City.crews) do
if u.driver and u.kind=="cruiser" then law+=1 elseif u.driver and u.kind=="heli" then air+=1 elseif u.driver and u.kind=="tank" then armor+=1 end
end
UI.text(string.format("Local response   Police %d   Guard %d   Armor %d   Helicopters %d",law,army,armor,air))
UI.text("Military planes  "..tostring(City.num("plane")).."    Quarantine  "..(if City.site then "Active" else "Off"))
UI.text(string.format("Screening line %d    Rioters %d",if City.site then #City.site.line else 0,rioters))
if City.busy then UI.text("Crowded area   /   Slowing new arrivals") end
if City.live and not City.jam then
local cars=0
for _ in pairs(City.routes) do cars+=1 end
UI.text(string.format("Outbound orders %d",cars))
end
if ob.gridDown and C.blackout then UI.text("Grid offline") end
UI.text("Growth over last hour   "..Nation.num(math.abs(ob.growth or 0))..(if (ob.growth or 0)<0 then " down" else " up"))
UI.text("Containment   "..(if ob.cobalt then "Cobalt authorized" elseif ob.failed then "Failed" elseif ob.strain then "Perimeter failing" else "Conventional response"))
UI.text("Leonida   "..ob.scorched.." of 25 sectors hit")
if UI.button(if ob.show then "Hide broadcasts" else "Recent broadcasts") then ob.show=not ob.show end
if ob.show then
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
Grid.draw(w,h,Pack.ob)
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
local lines={}
for _,f in ipairs({City.zonePanel,City.riotPanel,City.riotPanelMore,City.panel}) do local t=f(); if t then table.insert(lines,t) end end
UI.draw_rect(x,y,430,if Pack.ob and C.outbreak then 195+18*#lines else 117,0.035,0.054,0.052,0.92,8)
UI.draw_rect(x,y+12,3,29,lime[1],lime[2],lime[3],1,1)
label(x+15,y+10,if City.people then "LOCAL HUMANS   "..Nation.num(City.humans) else "COUNTING NPCs...",white)
local s=Pack.ob and Pack.ob.city
label(x+203,y+10,"INFECTED  "..Nation.num((if s then s.reserve else 0)+Nation.tracked()).." / 25,000",lime)
label(x+15,y+32,string.format("LOCAL INFECTED  %d     BITES  %d     SPREAD  %d",City.infected or 0,bites,spread),muted)
local text = if now < untilTime then message
    elseif Pack.full() then "Infection limit reached."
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
label(x+15,y+150,"QUARANTINE "..(if City.site or City.zoneUp() then "ACTIVE" else "OFF").."    /    "..(if Pack.ob.grounded then "FLIGHTS HELD" else "FLIGHTS OPEN"),muted)
label(x+15,y+168,"MILITARY   /   "..Pack.ob.mil..(if Grid.live and C.blackout then "    GRID OFF" else ""),white)
for i,t in ipairs(lines) do label(x+15,y+168+18*i,t,lime) end
end
end)
UI.on_menu(function()
UI.window("Night Fever VI", function()
UI.text("Free roam   /   " .. (if player then "Zombie" else "Human"))
if UI.button(if player then "Return to human" else "Become a zombie") then toggle = true end
UI.separator()
if player then
UI.text(if City.people then string.format("LOCAL   Humans %d    Infected %d",City.humans,City.infected) else "Counting loaded NPCs...")
UI.text("Loaded NPCs   "..((City.humans or 0)+(City.infected or 0)).."    Player excluded")
if UI.button(if City.jamTest then "Stop gridlock test" else "Test gridlock") then City.jamTest=not City.jamTest end
if City.jamTest and not City.jam then
UI.text(if not C.outbreak then "Turn on Outbreak response to preview the gridlock." elseif Pack.ob and (Pack.ob.cobalt or Pack.ob.collapse) then "The jam is over at this stage. Start a new outbreak." else "Starting...")
end
if City.jam then UI.text(if City.jamTest then "EVACUATION GRIDLOCK   /   PREVIEW" else "EVACUATION GRIDLOCK") end
for _,l in ipairs(City.verdict()) do UI.text(l) end
UI.separator()
City.zoneMenu(UI)
UI.separator()
if UI.button(if City.riotTest then "Stop riot test" else "Test a riot") then City.riotTest=not City.riotTest end
if City.riotSince then for _,l in ipairs(City.riotLines()) do UI.text(l) end end
UI.separator()
else UI.text("Become a zombie to test riots and the gridlock.") end
local ob=Pack.ob
if ob and C.outbreak and C.airRaids then
if ob.strike or ob.manual then
if (not ob.strike or now<ob.strike.due) and UI.button("Cancel Cobalt strike") then ob.cancel=true end
elseif ob.armed and now<ob.armed then
UI.text("Live damage ahead. NPCs can die. Cars and buildings can be destroyed.")
if UI.button("Confirm live strike") then ob.manual=true; ob.armed=nil end
if UI.button("Disarm") then ob.armed=nil end
elseif UI.button("Arm Operation Cobalt") then ob.armed=now+12 end
end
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
C.crime = UI.checkbox("Civilian crime and police pursuit",C.crime)
C.ambience = UI.checkbox("Distant sirens, static and wind",C.ambience)
C.poses = UI.checkbox("Zombie stance and bite motion", C.poses)
C.blood = UI.checkbox("Bite wounds and blood", C.blood)
C.bleeding = UI.checkbox("Brief native bleeding after contact", C.bleeding)
C.marks = UI.checkbox("Neck and jaw decals", C.marks)
C.collapse = UI.checkbox("Collapse during the turn", C.collapse)
C.dismember = UI.checkbox("Repeated bites tear limbs off", C.dismember)
local noise=UI.checkbox("Biting and zombie sounds",C.sounds)
if noise~=C.sounds then C.sounds=noise; pcall(function() vise.storage.set("sounds",if noise then "on" else "off") end) end
if C.sounds then UI.text(if heard.ok then "Sounds are playing" elseif heard.failed then "Sound files did not play. Copy the NightFeverVI folder too." else "No bite heard yet") end
C.hud = UI.checkbox("Outbreak HUD", C.hud)
C.markers = UI.checkbox("Show markers", C.markers)
C.mapBlips = UI.checkbox("Show zombies on the map", C.mapBlips) 
if C.mapBlips then
C.mapSites=UI.checkbox("Mark recent infection sites",C.mapSites)
UI.text("Gold diamond  New or turning    +  Infection site")
UI.text("Red dot  Hunter    Ring  Last seen")
local stats=Radar.stats
if stats then
UI.text(string.format("%d located   %d recent",stats.total,stats.recent))
UI.text(if stats.waypoint then "Map detail around your waypoint" else "Set a waypoint to inspect an area")
if Radar.pageCount>1 then
C.mapPage=UI.slider_int("Individual pin page",C.mapPage,1,Radar.pageCount)
UI.text("Bullseyes group infected on other pages")
end
end
end
C.pad = UI.checkbox("Controller shortcuts", C.pad)
UI.text("Statewide infection limit   25,000")
C.cityRate=UI.slider_int("District spread % (0 pauses growth)",C.cityRate,0,200)
C.hourly=UI.slider_int("New infections per wave (0=off)",C.hourly,0,5)
UI.text("Small waves use nearby civilians. No catch-up waves.")
C.outbreak = UI.checkbox("Outbreak response",C.outbreak)
UI.text("Stars 1-3   500 / 1,250 / 2,500")
UI.text("Stars 4-6   5,000 / 7,500 / 12,500")
UI.text("Cobalt eligible at 17,500   Collapse at 22,500")
C.bulletins = UI.checkbox("Emergency bulletins and news",C.bulletins)
C.gridlock = UI.checkbox("Evacuation gridlock at 8,500 infected",C.gridlock)
if C.gridlock then C.jamCars=UI.slider_int("Gridlock traffic (1=normal)",C.jamCars,1,4)
C.jamMax=UI.slider_int("Most vehicles loaded in the gridlock",C.jamMax,80,400)
C.jamExtra=UI.slider_int("Cars the mod may add",C.jamExtra,0,150)
UI.text("Everyone heads for "..City.point_.name)
if UI.button("Send everyone to my map waypoint") then City.pick="waypoint" end
if UI.button("Send everyone to where I stand") then City.pick="here" end
if UI.button("Send everyone to the military base") then City.pick="base" end
end
C.blackout = UI.checkbox("Blackout at 12,500 infected",C.blackout)
if C.blackout then
C.nightOff=UI.checkbox("Cut street, window and sign lights at night (experimental, moves the game clock)",C.nightOff)
if C.nightOff then C.moonlight=UI.slider_int("Moonlight during the blackout",C.moonlight,1,40) end
C.buildingLights=UI.checkbox("Black out building fixtures and skyline glow",C.buildingLights)
C.hidePosts = UI.checkbox("Switch off street lights (hides the posts)",C.hidePosts) end
C.towerFires = UI.checkbox("Building fires and smoke at 12,500",C.towerFires)
if C.towerFires then
C.towerCount = UI.slider_int("Burning towers",C.towerCount,3,10)
C.buildingCount = UI.slider_int("Burning smaller buildings",C.buildingCount,3,20)
C.flameLimit = UI.slider_int("Most flames at once",C.flameLimit,9,40)
C.fireScale = UI.slider_int("Tower fire size (next fires)",C.fireScale,1,15)
end
UI.text("Lighting options")
C.fireGlow = UI.checkbox("Light from the nearest fire",C.fireGlow)
C.nearLamps = UI.checkbox("Switch off nearby lamps",C.nearLamps)
if C.nearLamps then
C.allObjects = UI.checkbox("Darken every nearby object",C.allObjects)
C.lampLimit = UI.slider_int("Most lamps at once",C.lampLimit,10,300)
end
if Grid.skip and next(Grid.skip) and UI.button("Try skipped steps again") then Grid.allow() end
if player then
if Grid.live then for _,l in ipairs(Grid.status(Pack.ob)) do UI.text(l.text) end 
else UI.text("Blackout at six stars. Current threat "..City.level().."/6") end
else UI.text("Blackout and fires start at 12,500 infected.") end
C.airRaids = UI.checkbox("Cobalt airstrikes after containment fails",C.airRaids)
C.warning = UI.slider_int("Strike warning in seconds",C.warning,15,90)
C.strikeGlow = UI.checkbox("Strike flash and glow",C.strikeGlow)
C.growHours = UI.slider_int("Zombie growth every game hours (0=off)", C.growHours or 3, 0, 12)
C.dismemberAfter = UI.slider_int("Bites per limb torn off", C.dismemberAfter, 2, 12)
UI.text("Protocols follow the statewide total.")
UI.text("Xbox   LS + RS toggle    RS bite    LB + RS scratch")
UI.text("RB + RS headbutt")
UI.text("Z Zombie    0 Human    B Bite    L Scratch    H Headbutt")
C.fastScratch = UI.checkbox("Fast scratches (5-60 game minutes)", C.fastScratch)
UI.text(if C.fastScratch then "New scratches take 5-60 minutes." else "New scratches take 2-4 game hours.")
end, {x=48,y=130,w=410,auto_resize=true,bg={0.04,0.07,0.06,0.96}})
end)
end
vise.log("Night Fever VI 1.29.0 | Community | ready | Z zombie, 0 human, B bite, L scratch, H headbutt | bite tracks " ..
    (if hasMotion then "loaded" else "unavailable, using basic pose"))
