-- Night Fever VI 1.29.0. Evacuation gridlock: every civilian heads for one place.
-- Handles are only used in the tick the game's own list returned them. Tables
-- keyed by handle hold times and speeds, and are never passed to the game.
local M={}
-- Mile Zero Air Station, Goose Key. Community-placed map position from
-- "GTA VI Landmarks Data" (CC BY 4.0), gtadb.org and contributors.
local BASE={x=-6956.5,y=-6402.9,z=5,name="Mile Zero Air Station"}
local STYLE=0x104083 -- stops behind other cars, for people and at red lights

function M.install(City,C,g)
local call,optional,api,World=g.call,g.optional,g.api,g.world
local exists,pos,model,dist2,ambient,walking=g.exists,g.pos,g.model,g.dist2,g.ambient,g.walking
City.march={}
City.base=BASE
-- The game marks ordinary street cars and drivers as mission entities too, so the
-- population type tells them apart: 7 and up belongs to a mission or a scene.
-- (Kerosene and Leonida Viva both found this in the game.)
function City.story(h)
    local kind=optional("ENTITY::GET_ENTITY_POPULATION_TYPE","h->i32",h)
    if type(kind)=="number" and kind>0 then return kind>=7 end
    return call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)~=false
end
local function driver(h)
    return ambient(h) or h~=g.player() and call("PED::IS_PED_HUMAN","h->b",h)==true and not g.dead(h) and not City.story(h)
end

local function save(text) if api.storage and api.storage.set then pcall(api.storage.set,"evac_point",text) end end
function City.loadPoint()
    City.point_=BASE
    local ok,text=pcall(function() return api.storage.get("evac_point") end)
    local x,y,z=string.match(if ok and type(text)=="string" then text else "","^(-?[%d%.]+),(-?[%d%.]+),(-?[%d%.]+)$")
    if x then City.point_={x=tonumber(x),y=tonumber(y),z=tonumber(z),name="your chosen place"} end
end
function City.pickPoint(how)
    local p
    if how=="base" then City.point_=BASE; save("")
    else
        if how=="here" then p=g.origin()
        elseif call("MAP::IS_WAYPOINT_ACTIVE","->b") then
            local x,y,z=call("MAP::_GET_WAYPOINT_COORDS","->v3")
            if x and y and (x~=0 or y~=0) then p={x=x,y=y,z=z or 0} end
        end
        if not p then g.notice("Set a waypoint on the map first."); return end
        City.point_={x=p.x,y=p.y,z=p.z,name="your chosen place"}
        save(string.format("%.1f,%.1f,%.1f",p.x,p.y,p.z))
    end
    City.routes,City.march={},{}
    g.notice("Everyone now heads for "..City.point_.name..".")
end
function City.jammed(ob)
    return C.outbreak and ob~=nil and (City.jamTest or (C.gridlock and ob.pct>=C.jamAt)) and not ob.collapse and not ob.cobalt
end
-- The game clamps traffic at its normal level unless this cap is raised first.
function City.cap(n)
    if (City.capped or 1)==n then return end
    City.capped=n
    City.capOk=optional("VEHICLE::_SET_VEHICLE_DENSITY_MULTIPLIER_CAP","f32->",n)==true
end
function City.full() return City.seen~=nil and City.seen.total>=C.jamMax end
-- Keeps cars loaded further away than usual while the jam lasts.
function City.reach(on)
    if on then
        City.far=true
        City.farOk=optional("VEHICLE::SET_AMBIENT_VEHICLE_RANGE_MULTIPLIER_THIS_FRAME","f32->",C.jamReach)==true
    elseif City.far then
        City.far=false
        optional("VEHICLE::SET_AMBIENT_VEHICLE_RANGE_MULTIPLIER_THIS_FRAME","f32->",1.0)
    end
end
local function ahead(p)
    local o,t=g.origin(),City.point_
    local dx,dy=t.x-o.x,t.y-o.y
    local d=math.sqrt(dx*dx+dy*dy)
    if d<1 then return 0 end
    return ((p.x-o.x)*dx+(p.y-o.y)*dy)/d
end
-- The front of the line crawls and the back closes up, so it keeps getting longer.
function City.pace(p)
    local s=ahead(p)
    return if s>220 then 1.2 elseif s>50 then 1.8 elseif s>-70 then 2.4 elseif s>-260 then 4 else 8
end
local function honk(v,p)
    local now=g.clock()
    if now<(City.nextHorn or 0) or dist2(p,g.origin())>70^2 then return end
    City.nextHorn=now+0.6+math.random()*1.8
    optional("VEHICLE::_PLAY_VEHICLE_HORN_FOR_DURATION","h,i32->",v,220+math.floor(math.random()^2*1300))
end
function City.drivePoint(v,speed)
    local t=City.point_
    return call("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2","h,v3,f32,i32,i32,f32,f32->",v,t.x,t.y,t.z,speed,0,STYLE,8.0,8.0)
end
-- Checks every loaded vehicle, at any distance, several times a second or so.
-- Returns "sent", "waiting" or nil for a vehicle that is left alone.
local function steer(v,p,h,budget)
    local now=g.clock()
    local crew=City.crews[v]
    if crew then return if crew.kind=="evac" then "sent" else nil end
    if not driver(h) or g.cases()[h] or City.units[h] or g.exposed()[h] or (City.incursion and City.incursion.h==h)
    or call("PED::_IS_PED_A_COP","h->b",h) then return nil end
    honk(v,p)
    if dist2(p,City.point_)<120^2 then return "sent" end
    local r,speed=City.routes[v],City.pace(p)
    if r and r.h==h and now<r.untilTime then
        if r.speed~=speed then
            r.speed=speed
            optional("TASK::SET_DRIVE_TASK_CRUISE_SPEED","h,f32->",h,speed)
        end
        return "sent"
    end
    if budget<=0 then return if r and r.h==h then "sent" else "waiting" end
    if not City.drivePoint(v,speed) then return "waiting" end
    City.routes[v]={h=h,speed=speed,untilTime=now+25+math.random()*15}
    return "sent",true
end
function City.sweepCars()
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_VEHICLE) or 0
    local c=City.fleet or {i=0,sent=0,waiting=0,alone=0,empty=0}
    City.fleet=c
    local mine=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",g.player(),false)
    local budget=3
    for i=c.i,math.min(c.i+9,total-1) do
        local v=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_VEHICLE,i)
        if not exists(v) or v==mine or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true then continue end
        local p,id=pos(v),model(v)
        if not p or not id or not (call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id) or optional("VEHICLE::IS_THIS_MODEL_A_BIKE","u64->b",id)) then continue end
        local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)
        if not exists(h) or g.dead(h) then c.empty+=1; continue end
        local story=not City.crews[v] and City.story(v)
        local state,ordered
        if h~=g.player() and not story then state,ordered=steer(v,p,h,budget) end
        if ordered then budget-=1 end
        if state then c[state]+=1 else c.alone+=1 end
    end
    c.i+=10
    if c.i>=total then City.fleetSeen,City.fleet=c,nil end
end
-- A few people per tick set off on foot, one stretch of pavement at a time.
function City.walkers()
    local now=g.clock()
    if now<(City.nextWalker or 0) then return end
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_PED) or 0
    local i=City.pedIndex or 0
    if i>=total then
        City.pedIndex,City.nextWalker=0,now+0.5
        for h,t in pairs(City.march) do if now>=t+20 then City.march[h]=nil end end
        return
    end
    City.pedIndex=i+3
    for k=i,math.min(i+2,total-1) do
        local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_PED,k)
        if not exists(h) or (City.march[h] and now<City.march[h]) or g.cases()[h] or g.exposed()[h] or g.witnesses()[h] or g.feedingOn()[h] or City.units[h] or City.riot[h]
        or (City.street[h] and City.street[h].kind~="civilian") or (City.street[h] and City.street[h].joined)
        or (City.incursion and City.incursion.h==h) or not ambient(h) or not walking(h) or call("PED::_IS_PED_A_COP","h->b",h) then continue end
        local p=pos(h)
        if not p or dist2(p,g.origin())>C.bodies^2 then continue end
        local hunted=false
        for _,z in pairs(g.cases()) do if z.pos and z.phase=="hunt" and not z.away and dist2(p,z.pos)<24^2 then hunted=true; break end end
        local t=City.point_
        local dx,dy=t.x-p.x,t.y-p.y
        local d=math.sqrt(dx*dx+dy*dy)
        if hunted or d<80 then continue end
        for _,far in ipairs({75,45,25}) do
            local q=City.point(p,dx/d*far,dy/d*far)
            if q then
                call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,q.x,q.y,q.z,3.0,0.0,0.0,false)
                City.march[h]=now+far/1.6
                break
            end
        end
        if (City.march[h] or 0)<=now then City.march[h]=now+12 end
    end
end
-- When the jam ends, drivers and walkers go back to their own business.
function City.unjam()
    City.reach(false)
    if not City.jam then return end
    for i=0,(call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_VEHICLE) or 0)-1 do
        local v=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_VEHICLE,i)
        if not exists(v) or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true then continue end
        local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)
        if exists(h) and ((City.routes[v] and City.routes[v].h==h) or (City.crews[v] and City.crews[v].kind=="evac")) and driver(h) then
            optional("TASK::TASK_VEHICLE_DRIVE_WANDER","h,h,f32,u32,b->",h,v,11.0,STYLE,false)
        end
    end
    for i=0,(call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_PED) or 0)-1 do
        local h=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_PED,i)
        if h and City.march[h] and exists(h) and not g.cases()[h] and not g.exposed()[h] and ambient(h) and walking(h) then
            call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,0,0)
        end
    end
    City.march={}
end
function City.startJam()
    City.before,City.jamAt,City.nextSay,City.tally=City.seen,g.clock(),g.clock()+15,nil
    City.nextHorn,City.nextWalker,City.nextFill,City.pedIndex=0,0,0,0
    City.fleet,City.fleetSeen,City.line=nil,nil,nil
end
-- Spawned cars. A cursor walks along a road that leads toward the base and puts a
-- car in each free spot, lane by lane, so quiet roads and bridges fill up too.
local names={"burrito","buffalo6","stanierg2","emperor"}
local nodeAt,nodeHd=buffer.create(32),buffer.create(16)
local function road(x,y,z)
    buffer.fill(nodeAt,0,0); buffer.fill(nodeHd,0,0)
    if call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING","v3,buf,buf,u32->b",x,y,z,nodeAt,nodeHd,1)~=true then return nil end
    local nx,ny,nz,a=buffer.readf32(nodeAt,0),buffer.readf32(nodeAt,4),buffer.readf32(nodeAt,8),buffer.readf32(nodeHd,0)
    if nx~=nx or a~=a or math.abs(nx)>1e5 or math.abs(ny)>1e5 or math.abs(a)>6.3 or (nx==0 and ny==0) then return nil end
    return {x=nx,y=ny,z=nz,hx=-math.sin(a),hy=math.cos(a)}
end
-- Leaves room in the game's own vehicle and people lists.
local function room()
    if City.full() then return false end
    for _,kind in ipairs({World.POOL_VEHICLE,World.POOL_PED}) do
        local cap=call("VISE::_POOL_GET_CAPACITY","i32->i32",kind)
        local count=call("VISE::_POOL_GET_COUNT","i32->i32",kind)
        if cap and count and cap>0 and count>cap*0.7 then return false end
    end
    return true
end
local function towardBase(n)
    local dx,dy=City.point_.x-n.x,City.point_.y-n.y
    local d=math.sqrt(dx*dx+dy*dy)
    return d>1 and (n.hx*dx+n.hy*dy)/d or 0
end
-- The other half of a divided road, if there is one on that side (1 right, -1 left).
local function across(n,side)
    for _,far in ipairs({10,16,24,32}) do
        local m=road(n.x+n.hy*far*side,n.y-n.hx*far*side,n.z)
        if m and math.abs(m.z-n.z)<3 and math.abs(m.hx*n.hx+m.hy*n.hy)>0.94 then
            local off=((m.x-n.x)*n.hy-(m.y-n.y)*n.hx)*side
            if off>6 and off<36 then return m end
        end
    end
    return nil
end
local function onRoad(n,off) return call("PATH::IS_POINT_ON_ROAD","v3->b",n.x+n.hy*off,n.y-n.hx*off,n.z+0.4)==true end
-- Lanes on the right-hand side for a driver facing the base, as distances right of
-- the road point. On an undivided road that is the right half only.
local function lanes(n,divided)
    if not onRoad(n,0) then return {} end
    local left,right=0,0
    while right<18 and onRoad(n,right+1) do right+=1 end
    while left>-18 and onRoad(n,left-1) do left-=1 end
    local out,stop={},if divided then left+1.5 else (left+right)/2+1.2
    local off=right-1.9
    while off>=stop and #out<5 do table.insert(out,off); off-=3.7 end
    return out
end
-- Faces a road point toward the base and moves to the right-hand half of the road.
local function rightSide(n)
    if towardBase(n)<0 then n.hx,n.hy=-n.hx,-n.hy end
    local divided=false
    for _=1,2 do
        local m=across(n,1)
        if not m then break end
        if m.hx*n.hx+m.hy*n.hy<0 then m.hx,m.hy=-m.hx,-m.hy end
        n,divided=m,true
    end
    divided=divided or across(n,-1)~=nil
    return n,divided
end
local function seed()
    City.seedTry=(City.seedTry or 0)+1
    local o=g.origin()
    local k=City.seedTry%7
    local a,far=City.seedTry*2.39996,if k==1 then 0 else 60+k*50
    local x,y=o.x+math.cos(a)*far,o.y+math.sin(a)*far
    local n=road(x,y,City.ground(x,y,o.z) or o.z)
    if not n or dist2(n,o)>400^2 then return end
    -- Cross streets lead neither toward the base nor away from it.
    if math.abs(towardBase(n))<0.15 then return end
    local divided
    n,divided=rightSide(n)
    City.line={x=n.x,y=n.y,z=n.z,hx=n.hx,hy=n.hy,way=if City.seedTry%2==0 then 1 else -1,lane=0,steps=0,miss=0,divided=divided,lanes=lanes(n,divided)}
end
function City.fillRoad()
    local now=g.clock()
    if now<(City.nextFill or 0) or not City.asset then return end
    City.nextFill=now+0.12
    if #City.order>4 or not City.needed("evac",C.jamExtra) then return end
    if not room() then City.nextFill=now+2; return end
    local l=City.line
    if not l then seed(); return end
    l.lane+=1
    if l.lane>#l.lanes then
        l.lane,l.steps=1,l.steps+1
        local ax,ay=l.x+l.hx*11*l.way,l.y+l.hy*11*l.way
        local n=road(ax,ay,l.z)
        if not n or l.steps>45 then City.line=nil; return end
        -- Road points can face either way: keep this line's direction.
        if n.hx*l.hx+n.hy*l.hy<0 then n.hx,n.hy=-n.hx,-n.hy end
        local off=(n.x-ax)*l.hy-(n.y-ay)*l.hx
        if n.hx*l.hx+n.hy*l.hy<0.7 or math.abs(off)>6 then City.line=nil; return end
        -- Stay on the road's own line between its points.
        local along=(ax-n.x)*n.hx+(ay-n.y)*n.hy
        l.x,l.y,l.z,l.hx,l.hy=n.x+n.hx*along,n.y+n.hy*along,n.z,n.hx,n.hy
        if dist2(l,g.origin())>430^2 then City.line=nil; return end
        l.lanes=lanes(l,l.divided)
        if #l.lanes==0 then l.miss+=1; if l.miss>6 then City.line=nil end; return end
    end
    local side=l.lanes[l.lane]
    if not side then return end
    local q={x=l.x+l.hy*side,y=l.y-l.hx*side,z=l.z}
    local d=dist2(q,g.origin())
    local z=City.ground(q.x,q.y,q.z)
    if z and math.abs(z-q.z)<4 then q.z=z end
    q.z+=0.4
    if d<30^2 or (d<70^2 and not City.hidden(q)) or World.get_nearest_vehicle(q,5) or World.get_nearest_ped(q,2.8,g.player()) then
        l.miss+=1
        if l.miss>24 then City.line=nil end
        return
    end
    for _,list in ipairs({City.order,City.pending}) do
        for _,u in pairs(list) do if u.p and not u.ped and dist2(u.p,q)<5^2 then return end end
    end
    City.fillModel=((City.fillModel or 0)+1)%4
    local id=City.asset(names[City.fillModel+1])
    if id and City.queue("evac",id,q,math.deg(math.atan2(-l.hx,l.hy))%360,false) then l.miss=0 end
end
-- Removes a spawned car that was left far behind or never got a driver.
function City.wipe(v,u)
    local h=u.driver
    local d=h and City.street[h]
    City.street[v],City.crews[v],City.routes[v]=nil,nil,nil
    if d and not g.cases()[h] and not g.exposed()[h] and City.valid(h,d) then
        City.street[h]=nil
        g.unpin(h)
        call("ENTITY::DELETE_ENTITY","buf->",buffer.fromstring(h))
    end
    if City.valid(v,u) and call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",g.player(),false)~=v then
        call("ENTITY::DELETE_ENTITY","buf->",buffer.fromstring(v))
    end
end
-- Counts the cars the game really has loaded near the player, a few per tick.
function City.census()
    local now=g.clock()
    if City.pick then local how=City.pick; City.pick=nil; City.pickPoint(how) end
    if City.jam then City.sweepCars(); City.walkers(); City.fillRoad() end
    local c=City.tally
    if not c then
        if now<(City.nextTally or 0) then return end
        c={i=0,cars=0,driven=0,slow=0,total=0,far={}}
        City.tally=c
    end
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",World.POOL_VEHICLE) or 0
    c.total=total
    for i=c.i,math.min(c.i+7,total-1) do
        local v=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",World.POOL_VEHICLE,i)
        if not exists(v) or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true then continue end
        local p,id=pos(v),model(v)
        if not p or not id or dist2(p,g.origin())>C.jamRange^2 or not call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id) then continue end
        c.cars+=1
        local h=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)
        if h~=g.player() and exists(h) and not g.dead(h) then
            c.driven+=1
            if (call("ENTITY::GET_ENTITY_SPEED","h->f32",v) or 99)<3.2 then
                c.slow+=1
                table.insert(c.far,math.sqrt(dist2(p,g.origin())))
            end
        end
    end
    c.i+=8
    if c.i<total then return end
    table.sort(c.far)
    c.reach=if #c.far>0 then math.floor(c.far[math.max(1,math.floor(#c.far*0.9))]) else 0
    c.far=nil
    City.tally,City.nextTally=nil,now+1.5
    City.seen=c
    if City.jam and now>=(City.nextSay or 0) then
        City.nextSay=now+15
        api.log("Night Fever VI 1.29.0 | gridlock check | "..table.concat(City.verdict()," | "))
    end
end
function City.panel()
    if not City.jam then return if City.jamTest then "GRIDLOCK TEST   /   starting" else nil end
    local f=City.fleetSeen
    return (if City.jamTest then "GRIDLOCK TEST" else "GRIDLOCK").."   /   "..(if f then string.format("%d of %d cars to base",f.sent,f.sent+f.waiting) else "counting").."   /   "..City.num("evac").." added"
end
function City.verdict()
    local c,b=City.seen,City.before
    if not c then return {"Counting cars..."} end
    local out={}
    if City.jam then
        local age=g.clock()-(City.jamAt or 0)
        local more=b~=nil and c.driven>=math.max(b.driven*1.3,b.driven+3)
        local stuck=c.driven>=6 and c.slow>=c.driven*0.5
        table.insert(out,if more and stuck then "GRIDLOCK IS WORKING: more cars, and most are stuck" elseif stuck then "PARTLY WORKING: cars are stuck, but there are not more of them"
            elseif more then "PARTLY WORKING: more cars, but they are still moving" elseif age<60 then string.format("Building up, give it %d more seconds",math.ceil(60-age))
            else "NOT WORKING HERE. Try a wider, busier road.")
        local f=City.fleetSeen
        if f then
            table.insert(out,string.format("Cars heading there   %d of %d",f.sent,f.sent+f.waiting))
            table.insert(out,string.format("Left alone   %d police, army or story   %d empty",f.alone,f.empty))
        end
        table.insert(out,string.format("Cars added by the mod   %d of %d",City.num("evac"),C.jamExtra))
        local walking_=0
        for _ in pairs(City.march) do walking_+=1 end
        local o,t=g.origin(),City.point_
        table.insert(out,string.format("Heading for %s, %.1f km away",t.name,math.sqrt((t.x-o.x)^2+(t.y-o.y)^2)/1000))
        table.insert(out,string.format("Stuck cars reach %d m from you   before %d m",c.reach,if b then b.reach else 0))
        table.insert(out,"People sent on foot   "..walking_)
    end
    local function line(name,k) return name..c[k]..(if City.jam and b then "   before "..b[k] else "") end
    table.insert(out,line("Cars being driven within "..C.jamRange.." m   ","driven"))
    table.insert(out,line("Stuck or crawling   ","slow"))
    table.insert(out,string.format("All vehicles loaded   %d   limit %d%s",c.total,C.jamMax,if c.total>=C.jamMax then ", full" else ""))
    if City.jam then
        if not City.capOk then table.insert(out,"Traffic limit: FAILED, the game refused it") end
        if not City.farOk then table.insert(out,"Longer traffic range: FAILED, the game refused it") end
    end
    return out
end
City.loadPoint()
end
return M
