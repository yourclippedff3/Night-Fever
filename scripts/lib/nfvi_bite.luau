-- Night Fever VI | original procedural upper-body accent for the shared edition.
-- Sample the gesture once when the module loads. Keep root motion, balance
-- and feet entirely under game control. All rotations are local xyzw.
local tracks: {[string]:{number}}={}
local function put(name:string,x:number,y:number,z:number)
    local keys=tracks[name]
    if not keys then keys={}; tracks[name]=keys end
    local a=math.sqrt(x*x+y*y+z*z)
    local half=math.rad(a)*0.5
    local k=if a>0 then math.sin(half)/a else 0
    table.insert(keys,x*k)
    table.insert(keys,y*k)
    table.insert(keys,z*k)
    table.insert(keys,math.cos(half))
end
local function ease(x:number)
    local f=math.clamp(x,0,1)
    return f*f*(3-2*f)
end
for frame=0,48 do
    local t=frame/48
    local brace=ease(t/0.20)*(1-ease((t-0.55)/0.32))
    local pull=ease((t-0.23)/0.09)*(1-ease((t-0.43)/0.12))
    local load=ease(t/0.11)*(1-ease((t-0.11)/0.14))
    local recoil=ease((t-0.42)/0.14)*(1-ease((t-0.56)/0.31))
    local twist=2.5*brace-5.0*recoil
    local lean=4*pull-2*load-3*recoil
    put("SKEL_Spine2",0,0.4*twist,0.45*lean)
    put("SKEL_Spine3",0,0.6*twist,0.55*lean)
    put("SKEL_Neck0",-0.9*twist,twist,4*pull-3*load-3*recoil)
    put("SKEL_Head",twist,0.8*twist,6*pull-4*recoil)
    put("SKEL_L_UpperArm",0,-4*pull,6*brace-4*recoil)
    put("SKEL_R_UpperArm",0,5*pull,3*brace-6*recoil)
    put("SKEL_L_Forearm",-2*brace,0,11*pull+8*recoil)
    put("SKEL_R_Forearm",2*brace,0,9*pull+11*recoil)
end
return tracks
