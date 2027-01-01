-- Operation Cobalt. One live pass, bounded debris and damage, no camera-space smoke.
local Cobalt={}
function Cobalt.new(ctx:any)
    local call,fx,api,world=ctx.call,ctx.optional,ctx.api,ctx.world
    local exists,model,pos,dist2=ctx.exists,ctx.model,ctx.pos,ctx.dist2
    local D:any={}
    local zone:any=nil
    local models={}
    local shelters={}
    local function asset(name)
        if not api.mm3_64 then return nil end
        if models[name]==nil then
            local ok,id=pcall(api.mm3_64,"prop_am_"..name)
            models[name]=ok and id and call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",id) and id or false
        end
        return models[name] or nil
    end
    local function matches(h,id)
        return exists(h) and string.upper(tostring(model(h)))==string.upper(tostring(id))
    end
    local function intact(q)
        return q.h and matches(q.h,q.id)
    end
    local function release(q)
        if not q.req then return end
        local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",q.req)
        if state==2 and matches(h,q.id) then q.h=h end
        call("VISE::_CREATE_RELEASE","u32->b",q.req)
        q.req=nil
    end
    local function same(q)
        if not intact(q) then return false end
        local p=pos(q.h)
        return p and dist2(p,q)<1
    end
    function D.clear()
        if not zone then return end
        local a=zone
        zone=nil
        if not api.native.available() then return end
        for _,q in ipairs(a.parts) do
            release(q)
            if intact(q) then call("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(q.h)) end
        end
        for _,q in ipairs(a.hidden) do
            if same(q) then
                call("ENTITY::SET_ENTITY_VISIBLE","h,b->",q.h,true)
                call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",q.h,true,true,false)
            end
        end
        for _,id in ipairs(a.fx) do
            if fx("GRAPHICS::DOES_PARTICLE_FX_LOOPED_EXIST","i32->b",id) then
                fx("GRAPHICS::STOP_PARTICLE_FX_LOOPED","i32,b->",id,false)
            end
        end
    end
    function D.active() return zone~=nil end
    local function flat(p,q) return (p.x-q.x)^2+(p.y-q.y)^2 end
    local function bounds(h)
        local lo,hi=buffer.create(64),buffer.create(64)
        if not call("ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX","h,buf,buf->",h,lo,hi) then return nil end
        local x,y,z=buffer.readf32(lo,0),buffer.readf32(lo,4),buffer.readf32(lo,8)
        local w,d,t=buffer.readf32(hi,0)-x,buffer.readf32(hi,4)-y,buffer.readf32(hi,8)-z
        if w>0.1 and d>0.1 and t>0.1 and w<150 and d<150 and t<400 then
            return {w=w,d=d,t=t,x=x+w/2,y=y+d/2,z=z}
        end
        return nil
    end
    local function ground(x,y,z)
        local b,v=buffer.create(16),buffer.create(16)
        if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+18,b,v) then
            local level=buffer.readf32(b,0)
            if math.abs(level-z)<4 then return level end
        end
        return nil
    end
    -- Probe one potential lot at a time. Reject roads, slopes, occupied and obstructed sites.
    local function lot(a)
        a.attempt+=1
        local angle=a.attempt*2.39996
        local r=25+a.attempt*17%42
        local x,y=a.x+r*math.cos(angle),a.y+r*math.sin(angle)
        local p={x=x,y=y,z=a.z}
        if flat(p,ctx.origin())<50^2 then return end
        for _,s in ipairs(a.sites) do if flat(p,s)<28^2 then return end end
        p.z=ground(x,y,a.z)
        if not p.z or call("PATH::IS_POINT_ON_ROAD","v3->b",x,y,p.z)~=false then return end
        if world.get_nearest_vehicle(p,10) or world.get_nearest_ped(p,10,ctx.player())
            or world.get_nearest_object(p,6) then return end
        for _,u in ipairs({-6,6}) do
            for _,v in ipairs({-6,6}) do
                local z=ground(x+u,y+v,p.z)
                if not z or math.abs(z-p.z)>0.55 or call("PATH::IS_POINT_ON_ROAD","v3->b",x+u,y+v,z)~=false then return end
            end
        end
        p.index=#a.sites+1
        table.insert(a.sites,p)
        for floor=0,2 do
            for side=-1,1,2 do
                table.insert(a.parts,{site=p,id=a.steel,floor=floor,side=side})
            end
        end
        if a.roof then table.insert(a.parts,{site=p,id=a.roof,floor=3,side=0}) end
    end
    local function move(h,x,y,z,pitch,roll,heading)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,x,y,z,true,true,false,0.0)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,pitch,roll,heading,2,true)
    end
    local function build(a,q,h)
        local s=q.site
        q.h=h
        a.owned[h]=true
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
        local box=bounds(h)
        if not a.box then
            a.box=if box and math.min(box.w,box.d)<5 and math.max(box.w,box.d)<13 and box.t<5 then box
                else {w=2.5,d=6.1,t=2.6,x=0,y=0,z=0}
        end
        local b=a.box
        local cap=if q.side==0 and box then box else b
        local dx,dy=0,0
        if b.w<=b.d then dx=q.side*(b.w+0.04)*0.5 else dy=q.side*(b.d+0.04)*0.5 end
        q.x,q.y,q.z=s.x+dx-cap.x,s.y+dy-cap.y,s.z+q.floor*b.t-cap.z
        q.base=s.z-cap.z
        move(h,q.x,q.y,q.z,0,0,0)
        s.ready=(s.ready or 0)+1
    end
    -- Early manual passes can precede the blackout survey. Probe real walls from
    -- the target in small batches and require a second hit at another height.
    local function contact(a,x,y,z)
        local id=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE","v3,v3,i32,h,i32->i32",
            a.x,a.y,z,a.x+180*x,a.y+180*y,z,17,ctx.player(),7)
        if not id or id==0 then return nil end
        local hit,at,n,e=buffer.create(16),buffer.create(32),buffer.create(32),buffer.create(32)
        if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",id,hit,at,n,e,false)~=2
            or buffer.readu32(hit,0)==0 then return nil end
        for _,gap in ipairs({4,8}) do
            local dx,dy=buffer.readf32(at,0)-a.x,buffer.readf32(at,gap)-a.y
            local d=dx*x+dy*y
            if d>17 and d<=180 and math.abs(dx*y-dy*x)<0.8 and math.abs(buffer.readf32(at,2*gap)-z)<0.8 then
                return {x=a.x+dx-x,y=a.y+dy-y,z=z}
            end
        end
        return nil
    end
    local function survey(a,t)
        if #a.walls>=4 or a.ray>=48 or t<a.nextRay then return end
        a.nextRay=t+0.14
        local angle=a.ray*2.39996
        local x,y=math.cos(angle),math.sin(angle)
        a.ray+=1
        local low=contact(a,x,y,a.z+13)
        if not low or flat(low,ctx.origin())<40^2 then return end
        for _,w in ipairs(a.walls) do if flat(w,low)<42^2 then return end end
        local high=contact(a,x,y,a.z+36)
        if not high or flat(high,low)>9^2 then return end
        local roof=contact(a,x,y,a.z+66)
        if not roof or flat(roof,low)>12^2 then
            roof={x=(high.x+low.x)*0.5,y=(high.y+low.y)*0.5,z=a.z+24}
        end
        low.hits={high,roof,{x=low.x,y=low.y,z=low.z}}
        table.insert(a.walls,low)
    end
    local function prepare(a,t)
        survey(a,t)
        if not a.steel then return end
        if #a.sites<3 and a.attempt<96 and t>=a.search then
            lot(a)
            a.search=t+0.10
        end
        local q=a.parts[a.cursor]
        if not q then return end
        if q.req then
            local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",q.req)
            if state==2 and matches(h,q.id) then build(a,q,h)
            elseif state~=3 and t<q.expire then return end
            call("VISE::_CREATE_RELEASE","u32->b",q.req)
            q.req=nil
        else
            local s=q.site
            q.req=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",q.id,s.x,s.y,s.z+1+q.floor*2.6,false)
            if q.req and q.req~=0 then q.expire=t+2; return end
            q.req=nil
        end
        a.cursor+=1
    end
    function D.begin(s)
        D.clear()
        for _,name in ipairs({"barrier_hut_01a","gazebo_01a","gazebo_02a","busstop_02a","busstop_03a",
            "busstop_04a","tickets_kiosk_amloco_01a","scaffold_01a","construction_lift_tower_01a","crane_tower_section_01a"}) do
            local id=asset(name)
            if id then shelters[string.upper(tostring(id))]=true end
        end
        local p=s.target
        zone={x=p.x,y=p.y,z=p.z,heavy=s.nuclear,radius=if s.nuclear then 168 else 88,
            steel=asset("container_bilgeco_01a") or asset("container_jetsam_01a"),roof=asset("barrier_hut_01a"),
            attempt=0,cursor=1,search=0,sites={},walls={},ray=0,nextRay=0,parts={},owned={},fx={},hidden={},events={},seen={},
            cars=0,broken=0,buildings=0,spots=s.bombs,probe=0,nextProbe=0,candidates={},check=1,due=s.due}
    end
    local function plume(a,p,scale,smoke)
        if #a.fx>=30 then return end
        fx("GRAPHICS::USE_PARTICLE_FX_ASSET","u32->",api.joaat("core"))
        local id=fx("GRAPHICS::_START_PTFX_LOOPED_AT_COORD","u32,v3,v3,f32,b,b,b,b,i32->i32",
            api.joaat(if smoke then "ent_amb_smoke_foundry" else "ent_amb_fire_bonfire"),
            p.x,p.y,p.z,0,0,0,scale,false,false,false,false,0)
        if smoke and (not id or id==0) then
            fx("GRAPHICS::USE_PARTICLE_FX_ASSET","u32->",api.joaat("core"))
            id=fx("GRAPHICS::_START_PTFX_LOOPED_AT_COORD","u32,v3,v3,f32,b,b,b,b,i32->i32",
                api.joaat("ent_amb_fire_bonfire"),p.x,p.y,p.z,0,0,0,scale*0.68,false,false,false,false,0)
        end
        if id and id~=0 then
            table.insert(a.fx,id)
            fx("GRAPHICS::SET_PARTICLE_FX_LOOPED_FAR_CLIP_DIST","i32,f32->",id,1800)
            if smoke then fx("GRAPHICS::SET_PARTICLE_FX_LOOPED_COLOUR","i32,f32,f32,f32,b->",id,0.035,0.032,0.03,false) end
        end
    end
    local function blast(p,power,shake)
        if dist2(ctx.origin(),p)<30^2 then return end
        call("FIRE::ADD_EXPLOSION","v3,i32,f32,b,b,f32->",p.x,p.y,p.z,12,power,true,false,shake)
    end
    local function event(a,at,p,kind)
        table.insert(a.events,{at=at,p=p,kind=kind})
    end
    local function shock(a,t)
        a.start=t
        a.untilTime=t+100
        for _,q in ipairs(a.parts) do
            if q.req then
                release(q)
                if intact(q) then build(a,q,q.h) end
            end
        end
        for _,s in ipairs(a.sites) do
            if s.ready then
                s.drop=t+0.55+s.index*0.82
                event(a,s.drop,{x=s.x,y=s.y,z=s.z+1.4},"base")
                if s.ready>=5 then event(a,s.drop+0.48,{x=s.x,y=s.y,z=s.z+2.4*a.box.t},"base") end
                event(a,s.drop+1.2,s,"ruin")
            end
        end
        local n=0
        for _,wall in ipairs(a.walls) do
            n+=1
            for i,point in ipairs(wall.hits) do event(a,t+0.55+n*0.7+i*0.43,point,"wall") end
        end
        for _,tower in ipairs(ctx.grid.towers or {}) do
            if n>=4 then break end
            local duplicate=false
            for _,wall in ipairs(a.walls) do if flat(wall,tower)<42^2 then duplicate=true; break end end
            if duplicate then continue end
            if not tower.here and flat(a,tower)<(a.radius+55)^2 and tower.z>tower.base+8 then
                n+=1
                for i=1,3 do
                    local f=tower.fires[math.ceil(#tower.fires*i/3)]
                    local at=f or {x=tower.x,y=tower.y,z=tower.base+(tower.z-tower.base)*i*0.28}
                    event(a,t+0.55+n*0.7+i*0.43,at,"wall")
                end
                if n>=4 then break end
            end
        end
        plume(a,a,if a.heavy then 10 else 5,false)
        event(a,t+0.52,a,"ruin")
        api.log(string.format("Night Fever VI | Cobalt hit | %d modular sites | %d facades",#a.sites,n))
    end
    function D.impact(s,b)
        local a=zone
        if not a then return end
        if not a.start then shock(a,ctx.clock()) end
        if b.core then blast(b,6,0.72)
        else blast(b,if b.big then 6 else 2.5,if b.big then 0.52 else 0.18) end
    end
    local function wreck(a,h,p,id)
        if a.cars>=24 or h==call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ctx.player(),false)
            or call("VEHICLE::IS_THIS_MODEL_A_CAR","u64->b",id)~=true then return end
        a.cars+=1
        local d=math.max(1,math.sqrt(flat(p,a)))
        local speed=5+18*math.max(0,1-d/a.radius)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,(p.x-a.x)/d*speed,(p.y-a.y)/d*speed,speed*0.65)
        call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",h,2,3.5,0.8)
        call("VEHICLE::SMASH_VEHICLE_WINDOW","h,i32->",h,0)
        call("VEHICLE::SMASH_VEHICLE_WINDOW","h,i32->",h,1)
        call("VEHICLE::SET_VEHICLE_BODY_HEALTH","h,f32->",h,0.05)
        call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH","h,f32->",h,0)
        call("VEHICLE::SET_VEHICLE_UNDRIVEABLE","h,b->",h,true)
        call("ENTITY::SET_ENTITY_RENDER_SCORCHED","h,b->",h,true)
    end
    local function props(a,h,p,id,t)
        if a.broken>=80 or call("ENTITY::IS_ENTITY_VISIBLE","h->b",h)~=true then return end
        local fixed=call("ENTITY::IS_ENTITY_STATIC","h->b",h)
        local shell=shelters[string.upper(tostring(id))]
        local b=if fixed and a.buildings<6 then bounds(h) else nil
        if b and b.w>=7 and b.d>=7 and b.t>=9 and b.w<=72 and b.d<=72 and math.abs(b.x)+math.abs(b.y)<6
            and math.abs(p.z+b.z-a.z)<12 then shell=true end
        local margin=if b then 10+math.sqrt(b.w^2+b.d^2)*0.5 else 22
        if shell and fixed and a.buildings<6 and flat(p,ctx.origin())>margin^2
            and call("ENTITY::GET_ENTITY_COLLISION_DISABLED","h->b",h)==false then
            a.buildings+=1
            local bottom=p.z+(if b then b.z else 0)
            local height=if b then b.t else 4
            local delay=t+0.23*a.buildings
            for i=1,3 do
                event(a,delay+i*0.34,{x=p.x,y=p.y,z=bottom+height*(1-i*0.29)},"wall")
            end
            event(a,delay+1.14,{x=p.x,y=p.y,z=p.z,h=h,id=id,base=bottom,margin=margin,height=height},"fall")
        end
        if call("ENTITY::DOES_ENTITY_HAVE_PHYSICS","h->b",h)~=true then return end
        local health=call("OBJECT::GET_OBJECT_FRAGMENT_DAMAGE_HEALTH","h,b,b->f32",h,false,false)
        if health and health>0 then
            call("OBJECT::_SET_OBJECT_ENABLE_FRAGMENT_BREAKING","h,b->",h,true)
            call("OBJECT::BREAK_ALL_OBJECT_FRAGMENT_BONES","h->",h)
            call("ENTITY::SET_ENTITY_RENDER_SCORCHED","h,b->",h,true)
            a.broken+=1
        end
    end
    local function eligible(h)
        return call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
            and call("ENTITY::IS_ENTITY_ATTACHED","h->b",h)==false
    end
    -- Bound work to one nearby candidate at a time while the environment is intact.
    -- Never snapshot the object pool or fetch new handles in a blast frame.
    local function observe(a,t)
        if t<a.nextProbe or a.probe>=#a.spots*2 then return end
        local p=a.spots[1+math.floor(a.probe/2)]
        local car=a.probe%2==0
        a.probe+=1
        a.nextProbe=t+0.14
        local h=if car then world.get_nearest_vehicle(p,32) else world.get_nearest_object(p,28)
        if not h or a.owned[h] or a.seen[h] or not exists(h) then return end
        if car then
            if call("ENTITY::IS_ENTITY_A_VEHICLE","h->b",h)~=true then return end
        elseif call("ENTITY::IS_ENTITY_AN_OBJECT","h->b",h)~=true then return end
        if not eligible(h) then return end
        local id=model(h)
        if not id then return end
        a.seen[h]=true
        table.insert(a.candidates,{h=h,id=id,car=car})
    end
    local function apply(a,t)
        if t<a.start+0.4 or t<(a.nextCheck or 0) then return end
        local q=a.candidates[a.check]
        if not q then return end
        a.check+=1
        a.nextCheck=t+0.12
        if a.owned[q.h] or not intact(q) or not eligible(q.h) then return end
        local p=pos(q.h)
        if not p or flat(p,a)>a.radius^2 or math.abs(p.z-a.z)>(if q.car then 18 else a.radius)
            or dist2(p,ctx.origin())<16^2 then return end
        if q.car then wreck(a,q.h,p,q.id)
        else props(a,q.h,p,q.id,t) end
    end
    local function rubble(a,p)
        for i=1,3 do
            local id=asset("rub_rubble_0"..i.."a") or asset("rub_debris_01a")
            if not id then continue end
            local x,y=p.x+4*math.sin(i*2.1),p.y+4*math.cos(i*2.1)
            local req=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",id,x,y,p.base,false)
            if req and req~=0 then
                table.insert(a.parts,{req=req,id=id,debris=true,x=x,y=y,z=p.base,angle=i*109})
            end
        end
    end
    -- Lower a collisionless duplicate. Never move or delete the map original.
    local function facade(a,p)
        local heading=call("ENTITY::GET_ENTITY_HEADING","h->f32",p.h)
        if not heading or not call("STREAMING::IS_MODEL_IN_CDIMAGE","u64->b",p.id) then return end
        local req=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",p.id,p.x,p.y,p.z,false)
        if req and req>0 then
            table.insert(a.parts,{req=req,id=p.id,facade=p,heading=heading,deadline=ctx.clock()+1.6})
        end
    end
    local function sink(a,q,t)
        local p=q.facade
        if q.req then
            local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",q.req)
            if state==2 and matches(h,q.id) then
                q.h,q.start=h,t
                a.owned[h]=true
                call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
                call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
                call("ENTITY::SET_ENTITY_RENDER_SCORCHED","h,b->",h,true)
            elseif state~=3 and t<q.deadline then return end
            call("VISE::_CREATE_RELEASE","u32->b",q.req)
            q.req=nil
        end
        if not intact(q) then q.done=true; return end
        local u=math.clamp((t-q.start)/math.clamp(math.sqrt(p.height/5),1,4.8),0,1)
        if u>=1 or flat(p,ctx.origin())<=p.margin^2 then
            call("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(q.h))
            q.h=nil
            q.done=true
            return
        end
        local d=math.max(1,math.sqrt(flat(a,p)))
        local drift=math.min(9,p.height*0.16)*u*u
        move(q.h,p.x+(p.x-a.x)*drift/d,p.y+(p.y-a.y)*drift/d,
            p.z-(p.height+3)*u*u,7*u,16*u*u,q.heading+3*u)
    end
    local function runEvent(a,e)
        local p=e.p
        if e.kind=="fall" then
            if not same(p) or not eligible(p.h) or flat(p,ctx.origin())<=p.margin^2 then return end
            if call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",p.h,false,false,false) then
                table.insert(a.hidden,p)
                if call("ENTITY::SET_ENTITY_VISIBLE","h,b->",p.h,false) then
                    facade(a,p)
                    rubble(a,p)
                    local base={x=p.x,y=p.y,z=p.base+1}
                    blast(base,4,0.27)
                    plume(a,base,6,true)
                end
            end
        elseif e.kind=="ruin" then
            plume(a,p,if p==a then 12 else 5,true)
        else
            blast(p,4,0.28)
            plume(a,p,if e.kind=="base" then 4 else 3,false)
            if e.kind=="wall" then plume(a,p,3,true) end
        end
    end
    local function collapse(a,q,t)
        if q.done then return end
        if q.facade then sink(a,q,t); return end
        if q.debris then
            local state,h=call("VISE::_CREATE_RESULT","u32->i32,h",q.req)
            if state==2 and matches(h,q.id) then
                q.h=h
                a.owned[h]=true
                call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
                call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
                move(h,q.x,q.y,q.z,0,0,q.angle)
                call("ENTITY::SET_ENTITY_RENDER_SCORCHED","h,b->",h,true)
            elseif state~=3 and t<a.start+14 then return end
            call("VISE::_CREATE_RELEASE","u32->b",q.req)
            q.req=nil
            q.done=true
            return
        end
        if not q.h or not q.site.drop then q.done=true; return end
        local dt=t-q.site.drop-q.floor*0.17-(q.side+1)*0.048
        if dt<0 then return end
        if not intact(q) then q.done=true; return end
        if not q.loose then
            q.loose=true
            call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",q.h,false,false,false)
            call("ENTITY::SET_ENTITY_RENDER_SCORCHED","h,b->",q.h,true)
        end
        -- Each floor falls under gravity, with a separate outward impulse and landing angle.
        local dir=q.site.index*2.4+q.floor*0.76+(if q.side<0 then math.pi else 0)
        local lift=if q.floor==0 then 3.4 else 1.1
        local height=math.max(0,q.z-q.base)
        local endTime=(lift+math.sqrt(lift^2+19.62*height))/9.81
        local age=math.min(dt,endTime)
        local f=age/endTime
        local drift=age*(3.3+q.floor)
        local sink=math.min(0.7,f^2*0.65)
        move(q.h,q.x+math.cos(dir)*drift,q.y+math.sin(dir)*drift,
            q.z+lift*age-4.905*age*age-sink,
            math.sin(dir)*f*21,math.cos(dir)*f*32,math.sin(dir*2)*f*68)
        q.done=dt>=endTime
    end
    function D.tick(s)
        local a=zone
        if not a then return end
        local t=ctx.clock()
        if flat(ctx.origin(),a)>540^2 or (a.untilTime and t>=a.untilTime) then D.clear(); return end
        if not a.start then
            if not s then D.clear()
            elseif t<a.due-2 then observe(a,t); prepare(a,t) end
            return
        end
        if t-a.start<9 then
            apply(a,t)
        elseif not a.logged then
            a.logged=true
            api.log(string.format("Night Fever VI | Cobalt aftermath | %d shells hidden | %d fragments hit | %d cars wrecked",#a.hidden,a.broken,a.cars))
        end
        for _,q in ipairs(a.parts) do collapse(a,q,t) end
        if t>=(a.nextEvent or 0) then
            for i,e in ipairs(a.events) do
                if e.at<=t then
                    table.remove(a.events,i)
                    if t-e.at<4 then runEvent(a,e) end
                    a.nextEvent=t+0.075
                    break
                end
            end
        end
    end
    function D.cancel()
        if zone and not zone.start then D.clear() end
    end
    return D
end
return Cobalt

