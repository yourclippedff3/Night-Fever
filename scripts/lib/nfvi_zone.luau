-- Night Fever VI 1.29.0. Soldier-run quarantine zones, in the city and at the military
-- base: a guarded gate across the road, a screening line, medical area, isolation
-- area, walls of parked military vehicles on all four sides with fencing in front of
-- them, and traffic held in a queue outside.
-- Holding cars with _BRING_VEHICLE_TO_HALT_MS follows Leonida Viva by XAndromedaXR,
-- whose notes say a new order only takes once the old one has ended.
local M={}
local RIFLE,PISTOL=0x5DD5E66D,0x5875B5DC -- item catalog published with Kerosene
-- Uniforms only. A civilian is never used as a soldier.
local UNIFORMS={"s_m_x_aa_navycombat_00","s_m_x_aa_elitecoastguardheavy_00","s_m_x_aa_coastguardtacticalheavy_00",
    "s_m_x_aa_coastguardtacticallight_00","s_m_x_aa_armoredswat_00"}
local FRONT,REAR,SIDE=-6,36,17.4 -- fence lines
local BARRIERS={{-2.1,FRONT},{0,FRONT},{2.1,FRONT},{-2.1,REAR,180},{0,REAR,180},{2.1,REAR,180}}
local CONES={{-3,-10},{0,-10},{3,-10},{7,20},{7,24},{10,18.5}}
local TENTS={{-9.5,12,0},{-9.5,22,0},{10.5,24,0}}
-- The vehicle walls: models in order of choice, and a length for when the game gives none.
local WALLS={front={"apc","brigade","riot"},rear={"brigade","ridgway","riot"},side={"ridgway","brigade","riot"}}
local LONG=6.6
-- x, y, direction faced in degrees from "out through the gate"
local POSTS={{-1.3,-3.8,0},{1.3,-3.8,0},{-5,-3.8,0},{5,-3.8,0},{-8.6,-3.8,0},{8.6,-3.8,0},{0,33.8,180},{-5,33.8,180},{5,33.8,180},
    {-8.6,33.8,180},{8.6,33.8,180},{-12.4,16,90},{12.4,16,-90},{-7.5,7,0},{8.4,17.5,180},{12.4,8,-90}}
local LINE=8
local CIVILIANS=16

function M.install(City,g)
local call,optional,exists,pos,model,dist2=g.call,g.optional,g.exists,g.pos,g.model,g.dist2
local Z:any=nil -- the zone that stands, or is being built
local find:any=nil -- the search for a level stretch of road

local function ground(x,y,top)
    local b,n=buffer.create(4),buffer.create(16)
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,top,b,n)~=true then return nil end
    local z=buffer.readf32(b,0)
    return if z==z and math.abs(z)<2000 then z else nil
end
local nodeAt,nodeHd=buffer.create(32),buffer.create(16)
local function road(x,y,z)
    buffer.fill(nodeAt,0,0); buffer.fill(nodeHd,0,0)
    if call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING","v3,buf,buf,u32->b",x,y,z,nodeAt,nodeHd,1)~=true then return nil end
    local nx,ny,nz,a=buffer.readf32(nodeAt,0),buffer.readf32(nodeAt,4),buffer.readf32(nodeAt,8),buffer.readf32(nodeHd,0)
    if nx~=nx or a~=a or math.abs(a)>6.3 or (nx==0 and ny==0) or (nx-x)^2+(ny-y)^2>140^2 then return nil end
    return {x=nx,y=ny,z=nz,a=a}
end
local function at(s,x,y)
    local c,n=math.cos(s.a),math.sin(s.a)
    return s.x+x*c-y*n,s.y+y*c+x*n
end
-- Nil where a roof, a wall or a drop is in the way.
local function spot(s,x,y)
    local px,py=at(s,x,y)
    local z=ground(px,py,s.z+40)
    if not z or math.abs(z-s.z)>1.6 then return nil end
    return {x=px,y=py,z=z}
end
-- Looks at a few stretches of road around a point, one per tick, and keeps the clearest.
local function search(x,y,z,rings,where)
    local f={i=0,x=x,y=y,z=z,best=nil,seen={},points={{0,0}},where=where}
    for _,r in ipairs(rings) do
        for k=0,7 do table.insert(f.points,{r*math.cos(k*0.7854),r*math.sin(k*0.7854)}) end
    end
    find=f
end
local function searching()
    local f=find
    f.i+=1
    local q=f.points[f.i]
    if not q then find=nil; return true,if f.best and f.best.score>=20 then f.best else nil end
    local n=road(f.x+q[1],f.y+q[2],f.z)
    local key=n and math.floor(n.x/8)..","..math.floor(n.y/8)
    if not n then return false end
    if f.seen[key] then return false end
    f.seen[key]=true
    local z=ground(n.x,n.y,n.z+40)
    if not z or math.abs(z-n.z)>6 then return false end
    -- The gate faces away from the middle of the base, or toward the player in the city.
    local out=(-math.sin(n.a))*(f.x-n.x)+math.cos(n.a)*(f.y-n.y)
    local s={x=n.x,y=n.y,z=z,a=if (out<0)==(f.where=="base") then n.a+math.pi else n.a,score=0}
    -- Never on top of the player.
    if f.where~="base" then
        local o=g.origin()
        local dx,dy=o.x-s.x,o.y-s.y
        local c,k=math.cos(s.a),math.sin(s.a)
        local across,along=dx*c+dy*k,dy*c-dx*k
        if math.abs(across)<17 and along> -17 and along<35 then return false end
    end
    for _,list in ipairs({BARRIERS,POSTS,TENTS}) do
        for _,p in ipairs(list) do if spot(s,p[1],p[2]) then s.score+=1 end end
    end
    if spot(s,-2,-22) then s.score+=4 end
    -- Straight road ahead and behind, no side streets that let cars in.
    local function paved(x,y) local px,py=at(s,x,y); return call("PATH::IS_POINT_ON_ROAD","v3->b",px,py,s.z)==true end
    for _,y in ipairs({-32,-18,48}) do if paved(0,y) then s.score+=3 end end
    for _,y in ipairs({3,15,27}) do for _,x in ipairs({-21,21}) do if paved(x,y) then s.score-=4 end end end
    if not f.best or s.score>f.best.score then f.best=s end
    return false
end
local function delete(h) call("ENTITY::DELETE_ENTITY","buf->",buffer.fromstring(h)) end
local function forget(h,u)
    if City.units[h]==u then City.units[h]=nil end
    if Z then Z.people[h]=nil end
end
local function remove(h,u)
    forget(h,u)
    if g.cases()[h] or g.exposed()[h] or not City.valid(h,u) then return end
    g.unpin(h)
    delete(h)
end
function City.zoneClear()
    find=nil
    local z=Z
    if not z then return end
    if z.req then
        local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",z.req.id)
        if state==2 and exists(h) and h~=g.player() and string.upper(tostring(model(h)))==string.upper(tostring(z.req.item.id)) then delete(h) end
        call("VISE::_CREATE_RELEASE","u32->b",z.req.id)
    end
    for h,u in pairs(z.people) do remove(h,u) end
    local mine=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",g.player(),false)
    for h,u in pairs(z.things) do if h~=mine and City.valid(h,u) then delete(h) end end
    Z=nil
end
local function pick(names)
    for _,n in ipairs(names) do local id=City.asset and City.asset(n); if id then return id end end
    return nil
end
-- How big a model is, from the point it stands on. Nil when the game does not say.
local low,high=buffer.create(48),buffer.create(48)
local function size(id)
    buffer.fill(low,0,0); buffer.fill(high,0,0)
    optional("MISC::GET_MODEL_DIMENSIONS","u64,buf,buf->",id,low,high)
    local p=if buffer.readf32(high,4)==0 and buffer.readf32(high,16)~=0 then 8 else 4
    local m={x0=buffer.readf32(low,0),y0=buffer.readf32(low,p),z0=buffer.readf32(low,p*2),x1=buffer.readf32(high,0),y1=buffer.readf32(high,p),z1=buffer.readf32(high,p*2)}
    local h=m.z1-m.z0
    return if h==h and h>0.1 and h<12 and m.y1-m.y0<25 and m.x1-m.x0<25 then m else nil
end
local function start(s,where,base)
    City.zoneClear()
    local z={s=s,where=where,base=base,at=g.clock(),queue={},people={},things={},line={},cleared=0,isolated=0,served=0,missing={},noroom={},refused={},want={},have={},uniforms={},held={},stopped=0,
        made=0,wanted=0,failed=0,guards=0,nextLine=0,nextAdmit=g.clock()+14,nextLook=0,lost=0}
    Z=z
    for _,x in ipairs({-11.2,11.2,-10}) do if not z.lane and spot(s,x,FRONT) and spot(s,x,FRONT-6) then z.lane=x end end
    z.lane=z.lane or -11.2
    local function add(kind,names,x,y,turn,label,chosen)
        z.want[label]=(z.want[label] or 0)+1
        local id=chosen or names and pick(names)
        if names and not id then z.missing[label]=(z.missing[label] or 0)+1; return end
        local q=spot(s,x,y)
        if not q then z.noroom[label]=(z.noroom[label] or 0)+1; return end
        table.insert(z.queue,{kind=kind,id=id,p=q,hd=s.a+math.rad(turn),label=label})
        z.wanted+=1
    end
    local barricade={"prop_am_trafficbarricade_02a","prop_barrier_work06a"}
    -- Evenly spaced between a and b, with gaps a car does not fit through.
    -- Trucks never overlap: a row that does not fit grows past the end that has room.
    local function row(kind,id,label,a,b,long,gap,turn,place,grow)
        local n=math.max(1,math.ceil((b-a+gap)/(long+gap)-0.01))
        local between=if n>1 then (b-a-n*long)/(n-1) else 0
        local first=a+long/2
        if kind=="car" and between<0.15 then
            between=0.15
            local over=n*long+(n-1)*between-(b-a)
            first-=if grow==-1 then over elseif grow==1 then 0 else over/2
        end
        for i=0,n-1 do local x,y=place(first+i*(long+between)); add(kind,nil,x,y,turn,label,id) end
    end
    local function across(at_) return function(t) return t,at_ end end
    local function along(at_) return function(t) return at_,t end end
    local l=if z.lane>0 then 1 else -1
    local function wall(names,turn,place,a,b,grow)
        local id=pick(names)
        if not id then add("car",names,0,0,0,"trucks"); return end
        local m=size(id)
        row("car",id,"trucks",a,b,if m then m.y1-m.y0 else LONG,1.4,turn,place,grow)
    end
    -- People pass through a narrow gap in the front wall, beside the road.
    if l<0 then wall(WALLS.front,90,across(0),-10.5,15.5,1) else wall(WALLS.front,90,across(0),-15.5,10.5,-1) end
    wall(WALLS.rear,90,across(30),-15.5,15.5)
    wall(WALLS.side,0,along(-15),2,28)
    wall(WALLS.side,0,along(15),2,28)
    local m=pick(WALLS.front) and size(pick(WALLS.front))
    add("car",WALLS.front,l*(12+(if m then m.y1-m.y0 else LONG)/2),0,90,"trucks")
    for i,t in ipairs(POSTS) do add("guard",nil,t[1],t[2],180-t[3],"soldiers") end
    for _,t in ipairs(BARRIERS) do add("prop",barricade,t[1],t[2],t[3] or 0,"barriers") end
    local panel=pick({"prop_am_fencetech_picket_02_2m"}) or pick(barricade)
    if panel then
        local m=size(panel)
        local w,d=if m then m.x1-m.x0 else 2,if m then m.y1-m.y0 else 0
        local turn=if d>w then 90 else 0
        local long=math.clamp(math.max(w,d),1.2,6)
        local function fence(a,b,t,place) row("prop",panel,"fences",a,b,long,0.05,t+turn,place) end
        for _,y in ipairs({FRONT,REAR}) do
            if y==REAR or l>0 then fence(-SIDE,-3.2,0,across(y)) else fence(-SIDE,z.lane-0.75,0,across(y)); fence(z.lane+0.75,-3.2,0,across(y)) end
            if y==REAR or l<0 then fence(3.2,SIDE,0,across(y)) else fence(3.2,z.lane-0.75,0,across(y)); fence(z.lane+0.75,SIDE,0,across(y)) end
        end
        for _,x in ipairs({-SIDE,SIDE}) do fence(FRONT,REAR,90,along(x)) end
    else add("prop",barricade,0,0,0,"fences") end
    for _,t in ipairs(TENTS) do add("prop",{"prop_am_gazebo_01a","gazebo_01a","prop_am_gazebo_02a","gazebo_02a","prop_tent_military_02"},t[1],t[2],0,"tents") end
    for _,t in ipairs({{-9.5,16.5},{10.5,21}}) do add("prop",{"prop_am_table_picnic_02a"},t[1],t[2],0,"tables") end
    for _,t in ipairs(CONES) do add("prop",{"prop_am_roadcone_light_02a","prop_am_roadcone_02a"},t[1],t[2],0,"cones") end
    for _,n in ipairs(UNIFORMS) do
        local id=pick({n})
        if id and call("STREAMING::IS_MODEL_A_PED","u64->b",id)==true then table.insert(z.uniforms,{id=id,name=n,bad=0}) end
    end
    g.log("Night Fever VI 1.29.0 | quarantine zone | "..where..string.format(" | %.1f %.1f %.1f | %d pieces | uniform %s",s.x,s.y,s.z,z.wanted,
        if z.uniforms[1] then z.uniforms[1].name else "none found"))
end
local function soldier(h,u)
    call("PED::SET_PED_ARMOUR","h,i32->",h,100)
    call("PED::SET_PED_ACCURACY","h,i32->",h,60)
    call("PED::SET_PED_COMBAT_ABILITY","h,i32->",h,2)
    u.gun=RIFLE
    optional("VISE::_GIVE_ITEM_TO_PED","h,u32,i32->i32",h,RIFLE,1)
    u.next,u.armBy=g.clock()+0.8,g.clock()+5
end
-- The game ignores the first "put it in hand" after a give, so ask until it is there.
local hand=buffer.create(16)
local function armed(h,u,now)
    buffer.fill(hand,0,0)
    if call("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",h,hand,0,false) and buffer.readu32(hand,0)==u.gun then
        if not u.inHand then u.inHand=true; optional("WEAPON::SET_PED_CURRENT_WEAPON_VISIBLE","h,b,b,b->",h,true,false,false) end
        u.armNext=now+2
        return
    end
    u.inHand=false
    if now>u.armBy and u.gun==RIFLE then
        u.gun,u.armBy=PISTOL,now+5
        optional("VISE::_GIVE_ITEM_TO_PED","h,u32,i32->i32",h,PISTOL,1)
    end
    call("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,u.gun,true,0,false,false,0)
end
local function refuse(item)
    local z=Z
    item.tries=(item.tries or 0)+1
    if item.kind=="guard" and item.uniform then
        -- A uniform the game will not create goes to the back of the list.
        item.uniform.bad+=1
        table.sort(z.uniforms,function(a,b) return a.bad<b.bad end)
    end
    if item.label and item.tries<(if item.kind=="prop" then 2 else 6) then item.at=g.clock()+1; table.insert(z.queue,item); return end
    z.failed+=1
    if item.label then z.refused[item.label]=(z.refused[item.label] or 0)+1 end
end
local function build()
    local z,now=Z,g.clock()
    local r=z.req
    if r then
        local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",r.id)
        if state~=2 and state~=3 and now-r.at<7 then return end
        call("VISE::_CREATE_RELEASE","u32->b",r.id)
        z.req=nil
        local item=r.item
        if state~=2 or h==g.player() or not exists(h) or string.upper(tostring(model(h)))~=string.upper(tostring(item.id)) then
            refuse(item)
            return
        end
        z.made+=1
        local u={id=model(h),kind=item.kind,p=item.p,hd=item.hd,at=now,next=now+1,role="zone",zone=true,label=item.label}
        call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,item.hd)
        if item.kind=="prop" then
            z.things[h]=u
            optional("OBJECT::PLACE_OBJECT_ON_GROUND_PROPERLY","h,b,b->b",h,false,false)
            call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
            optional("PHYSICS::SET_DISABLE_FRAG_DAMAGE","h,b->",h,true)
            optional("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,true)
        elseif item.kind=="car" then
            z.things[h]=u
            optional("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY","h,b,i32,b->b",h,true,0,false)
            optional("VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",h,true)
            optional("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,true)
            u.settle=now+1
        else
            z.people[h],City.units[h]=u,u
            if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h) then g.pin(h,u.id) end
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
            if item.kind=="guard" then soldier(h,u) else u.civil=true; table.insert(z.line,h) end
        end
        return
    end
    if now<(z.nextMake or 0) then return end
    local item
    for i,q in ipairs(z.queue) do if now>=(q.at or 0) then item=table.remove(z.queue,i); break end end
    if not item then return end
    z.nextMake=now+0.03
    local p=item.p
    local id
    if item.kind=="prop" then id=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",item.id,p.x,p.y,p.z,false)
    elseif item.kind=="car" then
        if g.world.get_nearest_vehicle(p,1.5) then refuse(item); return end
        id=call("VISE::_CREATE_VEHICLE_TRACKED","u64,v3,f32->u32",item.id,p.x,p.y,p.z+0.4,item.hd)
    else
        item.uniform=if item.kind=="guard" then z.uniforms[1] else nil
        item.id=if item.kind=="guard" then item.uniform and item.uniform.id else City.walkModel(City.asset) or g.civil
        if not item.id then
            if item.label then z.missing[item.label]=(z.missing[item.label] or 0)+1 end
            z.failed+=1
            return
        end
        id=call("VISE::_CREATE_PED_TRACKED","u64,v3,f32->u32",item.id,p.x,p.y,p.z+0.3,item.hd)
    end
    if id and id>0 then z.req={id=id,at=now,item=item} else refuse(item) end
end
local function guard(h,u,p,now)
    if now>=(u.armNext or 0) then u.armNext=now+0.5; armed(h,u,now) end
    if u.inHand then Z.holding=(Z.holding or 0)+1 end
    if u.target then City.shoot(h,u,nil) end
    if now<u.next then return end
    u.next=now+1.2+math.random()*0.5
    local best,far=nil,75^2
    for t,c in pairs(g.cases()) do
        if t~=g.player() and c.phase=="hunt" and c.pos and not (c.held or c.ghost or c.missing or c.away or c.paused) then
            local d=dist2(p,c.pos)
            if d<far and exists(t) and g.sight(h,t,p,c.pos) then best,far=t,d end
        end
    end
    if best then
        if u.target~=best or now>=(u.again or 0) then
            u.again=now+4
            u.turned=false
            call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,best,0,0,0,0)
        end
    elseif u.target or dist2(p,u.p)>2.2^2 then
        call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,u.p.x,u.p.y,u.p.z,0.8,0,0,false)
        u.turned=false
        u.next=now+4
    elseif not u.turned then
        u.turned=true
        call("TASK::TASK_STAND_STILL","h,i32->",h,600000)
        call("ENTITY::SET_ENTITY_HEADING","h,f32->",h,u.hd)
    end
    u.target=best
end
local function send(h,u,x,y,r)
    local q=spot(Z.s,x,y)
    local now=g.clock()
    u.next=now+3
    if not q then return end
    call("TASK::TASK_WANDER_IN_AREA","h,v3,f32,f32,f32,b->",h,q.x,q.y,q.z,r,0,0,false)
end
-- People wait on the left, go through the gate one at a time, then to the medical
-- tents, or to the coned-off corner when they fail screening.
local function screening(now)
    local z=Z
    for i=#z.line,1,-1 do if not z.people[z.line[i]] then table.remove(z.line,i) end end
    if z.line[1] and now>=z.nextAdmit then
        local h=z.line[1]
        local u=z.people[h]
        local p=pos(h)
        local gx,gy=at(z.s,z.lane,FRONT-1)
        if p and (p.x-gx)^2+(p.y-gy)^2<3.5^2 then
            table.remove(z.line,1)
            z.served+=1
            z.nextAdmit=now+5
            u.sick=z.served%5==0
            u.stage,u.passed,u.next=1,now,0
            if u.sick then z.isolated+=1 else z.cleared+=1 end
        end
    end
    local civil=0
    for h,u in pairs(z.people) do
        if not u.civil then continue end
        civil+=1
        if now<u.next then continue end
        if not u.stage then
            local i=table.find(z.line,h) or 1
            send(h,u,z.lane,FRONT-1-1.5*(i-1),0.3)
        elseif u.stage==1 then
            send(h,u,z.lane,4.5,0.4)
            if now-u.passed>5 then u.stage=2 end
        elseif u.sick then send(h,u,10.5,24+(z.served%3),1.2); u.next=now+9
        else send(h,u,-9.5,if z.served%2==0 then 12 else 22,2.5); u.next=now+9 end
    end
    if now<z.nextLine then return end
    z.nextLine=now+1.2
    if #z.queue>0 or z.req or (City.nearby or 0)>=112 then return end
    if civil>=CIVILIANS then
        for h,u in pairs(z.people) do
            if u.civil and u.passed and now-u.passed>60 then
                local p=pos(h)
                if p and City.hidden(p) then remove(h,u); break end
            end
        end
    elseif #z.line<LINE then
        local q=spot(z.s,z.lane,FRONT-4-1.5*#z.line)
        if q then table.insert(z.queue,{kind="civilian",p=q,hd=z.s.a}) end
    end
end
-- Another soldier takes an empty post.
local function lose(u)
    if u.civil then return end
    Z.lost+=1
    table.insert(Z.queue,{kind="guard",p=u.p,hd=u.hd,label="soldiers",at=g.clock()+6})
end
local function where(p)
    local s=Z.s
    local dx,dy=p.x-s.x,p.y-s.y
    local c,k=math.cos(s.a),math.sin(s.a)
    return dx*c+dy*k,dy*c-dx*k
end
-- True inside the zone, so the mod does not put its own cars there.
function City.inZone(p)
    if not Z then return false end
    local x,y=where(p)
    return math.abs(x)<SIDE+2 and y>FRONT-9 and y<REAR+9 and math.abs(p.z-Z.s.z)<6
end
-- Cars heading for either end brake and wait. A car caught inside is taken away.
local function traffic(now)
    local z=Z
    local pool=g.world.POOL_VEHICLE
    local total=call("VISE::_POOL_SNAPSHOT","i32->i32",pool) or 0
    local i=z.carIndex or 0
    if i>=total then
        z.carIndex,z.stopped,z.stopping=0,z.stopping or 0,0
        for h,t in pairs(z.held) do if now>t+6 then z.held[h]=nil end end
        return
    end
    z.carIndex=i+24
    local mine=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",g.player(),false)
    for k=i,math.min(i+23,total-1) do
        local v=call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",pool,k)
        if not exists(v) or v==mine or z.things[v] or call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",v)~=true then continue end
        local p=pos(v)
        if not p or math.abs(p.z-z.s.z)>6 or dist2(p,z.s)>100^2 then continue end
        local x,y=where(p)
        local crew=City.crews[v]
        if (crew and crew.kind~="evac") or (not crew and City.story(v)) then continue end
        if y>FRONT-0.5 and y<REAR+0.5 and math.abs(x)<SIDE-0.5 then
            -- Inside: clear it out of the way, driver first.
            if crew then City.wipe(v,crew)
            else
                local d=call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)
                if d==g.player() then continue end
                for _,e in ipairs({d,v}) do
                    if exists(e) and not g.cases()[e] and not City.units[e] then
                        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",e,true,true)
                        delete(e)
                    end
                end
            end
            z.removed=(z.removed or 0)+1
            continue
        end
        if not exists(call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)) then continue end
        local fx,fy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
        if not fx or not fy then continue end
        -- How far ahead, along its own nose, the car meets the fence.
        local lx,ly=fx*math.cos(z.s.a)+fy*math.sin(z.s.a),-fx*math.sin(z.s.a)+fy*math.cos(z.s.a)
        local near,far,side=-1e9,1e9,false
        for _,t in ipairs({{x,lx,-SIDE-1,SIDE+1,true},{y,ly,FRONT,REAR,false}}) do
            if math.abs(t[2])<1e-3 then
                if t[1]<t[3] or t[1]>t[4] then far=-1 end
            else
                local a,b=(t[3]-t[1])/t[2],(t[4]-t[1])/t[2]
                if a>b then a,b=b,a end
                if a>near then near,side=a,t[5] end
                far=math.min(far,b)
            end
        end
        if near>far or far<0 or near>(if side then 18 else 48) then continue end
        z.stopping=(z.stopping or 0)+1
        local gap=near-(if side then 4 else 7)
        if z.held[v] and optional("VEHICLE::IS_VEHICLE_BEING_BROUGHT_TO_HALT","h->b",v)==true then z.held[v]=now; continue end
        -- Ten seconds at a time, so cars are free again soon after the zone is gone.
        optional("VEHICLE::_BRING_VEHICLE_TO_HALT_MS","h,f32,i32,b,b->",v,math.max(if z.held[v] then 0.5 else 1.5,gap),10000,false,false)
        z.held[v]=now
    end
end
local function count(now)
    local z=Z
    if now<(z.nextCount or 0) then return end
    z.nextCount=now+1
    local have={soldiers=z.guards}
    for h,u in pairs(z.things) do
        if not exists(h) or model(h)~=u.id then z.things[h]=nil; continue end
        have[u.label]=(have[u.label] or 0)+1
        if u.settle and now>u.settle then
            u.settle=nil
            call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
        end
    end
    z.have=have
    if now>=(z.nextSay or now+15) then
        g.log("Night Fever VI 1.29.0 | zone check | "..table.concat(City.zoneLines()," | "))
    end
    if not z.nextSay or now>=z.nextSay then z.nextSay=now+15 end
end
local function keep(now)
    local z=Z
    local guards=0
    z.holding=0
    for h,u in pairs(z.people) do
        if not exists(h) or model(h)~=u.id or g.cases()[h] or g.exposed()[h] then
            lose(u)
            forget(h,u)
            continue
        end
        City.units[h]=u
        if g.dead(h) then
            lose(u)
            forget(h,u); g.unpin(h)
            call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",buffer.fromstring(h))
            continue
        end
        if not u.civil then
            guards+=1
            local p=pos(h)
            if p and g.walking(h) then guard(h,u,p,now) end
        end
    end
    z.guards=guards
    screening(now)
    traffic(now)
    count(now)
end

function City.zoneReset()
    City.zoneClear()
    City.zoneNext,City.zoneNone=0,false
end
-- The small checkpoint is only used where no road has room for a full zone.
function City.zoneUp() return Z~=nil or not City.zoneNone end
function City.zoneRun(ob)
    if not ob or not g.player() then return end
    local now=g.clock()
    local o,b=g.origin(),City.base
    local function atBase(r) return (o.x-b.x)^2+(o.y-b.y)^2<r^2 end
    -- 2,500 of 25,000. It stays through small drops, then closes below 1,750.
    local open=ob.pct>=10 and not ob.collapse and not ob.cobalt
    if find then
        if not open then find=nil; return end
        local base=atBase(400)
        local done,best=searching()
        if done then
            City.zoneNone=best==nil
            if best then
                start(best,if base then b.name else "city",base)
                g.notice("Soldiers are setting up a quarantine zone nearby.",true)
            else
                City.zoneNext=now+15
                g.log("Night Fever VI 1.29.0 | quarantine zone | no road with room near the player, trying again")
            end
        end
    end
    if open and not Z and not find and now>=(City.zoneNext or 0) then
        City.zoneNext=now+5
        if atBase(200) then search(b.x,b.y,o.z,{45,90,140},"base") else search(o.x,o.y,o.z,{35,60,85},"city") end
    end
    if not Z then return end
    if ob.collapse or ob.cobalt or ob.pct<7 then City.zoneClear(); return end
    if dist2(o,Z.s)>330^2 then City.zoneClear(); City.zoneNext=now+10; return end
    build()
    if Z then keep(now) end
end
function City.zoneLines()
    local z=Z
    if not z then return {} end
    local out={}
    local n,w=z.have,z.want
    local function of(k) return string.format("%d of %d",n[k] or 0,w[k] or 0) end
    local busy=z.made+z.failed<z.wanted
    local trucks=n.trucks or 0
    table.insert(out,if z.made==0 and z.failed>=4 then "STEP 2 FAILED: the game refused every piece"
        elseif z.guards>=5 and trucks*2>=(w.trucks or 1) then "WORKING: fenced in, soldiers on guard"
        elseif busy and g.clock()-z.at<45 then "SETTING UP...   "..math.min(z.made,z.wanted).." of "..z.wanted
        elseif z.guards==0 then "STEP 3 FAILED: no soldiers on post"
        elseif trucks*2<(w.trucks or 1) then "STEP 4 FAILED: the wall has gaps" else "PART WORKING: too few soldiers")
    table.insert(out,"Soldiers "..of("soldiers").."   Fence "..of("fences").."   Trucks "..of("trucks").."   Rifles "..(z.holding or 0))
    local bad={}
    for _,k in ipairs({"soldiers","fences","barriers","trucks","tents","tables","cones"}) do
        for _,why in ipairs({{z.missing,"not in game"},{z.refused,"refused"},{z.noroom,"no room"}}) do
            local c=why[1][k]
            if c then table.insert(bad,k.." "..c.." "..why[2]) end
        end
    end
    table.insert(out,if #bad>0 then "Failed: "..table.concat(bad,", ") else "Cars held "..z.stopped.."   In line "..#z.line.."   Cleared "..z.cleared.."   Isolated "..z.isolated)
    return out,z
end
function City.zonePanel()
    if not Z then return nil end
    return string.format("%s  /  %d m away",if Z.base then "BASE QUARANTINE ZONE" else "QUARANTINE ZONE",math.sqrt(dist2(g.origin(),Z.s)))
end
function City.zoneMenu(UI)
    local lines,z=City.zoneLines()
    if z then
        UI.text("QUARANTINE ZONE")
        for _,l in ipairs(lines) do UI.text(l) end
        UI.text(string.format("Cars held %d   Cars removed %d   Soldiers lost %d",z.stopped,z.removed or 0,z.lost))
        UI.text(string.format("In line %d   Cleared %d   Isolated %d",#z.line,z.cleared,z.isolated))
        UI.text("Uniform   "..(if z.uniforms[1] then z.uniforms[1].name else "none of the five found in this game version"))
    end
end
end
return M
