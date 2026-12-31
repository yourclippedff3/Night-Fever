-- Prepended to the unmodified plugin by Run.ps1. Test handles have the VISE width.
local tickFn, unloadFn, hudFn, menuFn, restoreFn
local timer, key, trigger, lStick = 10000, "", false, false
local lbHeld,rbHeld=false,false
local vehicles={}
local mission, cutscene, switching, available, overlay = false, false, false, true, true
local function handle(i) return string.format("P%015d", i) end
local me = handle(1)
local peds, pool, orders, logs, audioCalls, snapshots, validation = {}, {}, {}, {}, {}, 0, {}
local worldClock=1300
local scratchRoll
local baseMath=math
local math=setmetatable({random=function(lo,hi)
    if scratchRoll and ((lo==5 and hi==60) or (lo==120 and hi==240)) then return scratchRoll end
    return baseMath.random(lo,hi)
end},{__index=baseMath})
local function ped(n,x,y)
    local h = handle(n)
    peds[h] = {x=x,y=y,z=0,model="m"..n}
    table.insert(pool,h)
    return h
end
ped(1,0,0)
peds[me].player = true
local function native(name,sig,h,b,c,d,e,f,g,...)
    validation.callsThisTick=(validation.callsThisTick or 0)+1
    local v = peds[h]
    if name=="MAP::BLIP_ADD_FOR_ENTITY" or name=="MAP::BLIP_ADD_FOR_COORDS" then
        validation.blips=(validation.blips or 0)+1
        return validation.blips
    end
    if name=="MAP::IS_WAYPOINT_ACTIVE" then return validation.focus~=nil end
    if name=="MAP::_GET_WAYPOINT_COORDS" then return validation.focus.x,validation.focus.y,0 end
    if name=="MAP::SET_BLIP_SPRITE" or name=="MAP::_BLIP_OVERRIDE_COLOUR" or name=="HUD::SET_BLIP_SCALE"
        or name=="MAP::_BLIP_SET_TEXT_BY_HASH" or name=="MAP::SET_BLIP_COORDS" then return true end
    if name=="MAP::GET_BLIP_COORDS" then
        if validation.retire==h then return 0,0,0 end
        return 10,20,1
    end
    if name=="MAP::DOES_BLIP_EXIST" then return validation.retire~=h end
    if name=="MAP::REMOVE_BLIP" then
        validation.removedBlips=(validation.removedBlips or 0)+1
        return
    end
    if name=="VEHICLE::SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME" then validation.density=h; return end
    if string.find(name,"DENSITY_MULTIPLIER_THIS_FRAME") then return end
    if name=="GRAPHICS::DISABLE_LODLIGHTS" then validation.grid=h; return end
    if name=="VISE::_POOL_SNAPSHOT" and h==2 then return #(validation.objects or {}) end
    if name=="VISE::_POOL_SNAPSHOT_AT" and h==2 then return validation.objects[b+1] end
    if name=="ENTITY::IS_ENTITY_AN_OBJECT" then return v.prop end
    if name=="ENTITY::_GET_ARE_ANY_ENTITY_LIGHTS_ON" then return v.lit end
    if name=="GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY" then
        assert(v.prop and v.lit and not v.mission)
        v.intensity=b
        return
    end
    if name=="PED::GET_VEHICLE_PED_IS_USING" then return v.riding end
    if name=="TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2" then
        assert(v.car and e>0 and f==0 and g==0x104083)
        v.destination={x=b,y=c,z=d}
        v.orders=(v.orders or 0)+1
        return
    end
    if name=="PED::SET_PED_ARMOUR" or name=="PED::SET_PED_ACCURACY" or name=="PED::SET_PED_COMBAT_ABILITY"
        or name=="PED::SET_PED_COMBAT_MOVEMENT" then assert(not v.player); return end
    if name=="WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED" then
        assert(not v.player and b==0xADBC0C67 and c==0x066532DD)
        v.cop=true
        return
    end
    if validation.crisis then
        if name=="STREAMING::IS_MODEL_IN_CDIMAGE" or name=="VEHICLE::IS_THIS_MODEL_A_PLANE"
            or name=="STREAMING::IS_MODEL_A_PED" then return true end
        if name=="MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD" then
            buffer.writef32(d,0,0)
            return not validation.noGround
        end
        if name=="VISE::_CREATE_VEHICLE_TRACKED" then
            if validation.noJet then return nil end
            validation.planes=(validation.planes or 0)+1
            local req=42000+validation.planes
            peds[handle(req)]={model=h,x=b,y=c,z=d,prop=true}
            return req
        end
        if name=="ENTITY::DELETE_ENTITY" then
            local id=buffer.readstring(h,0,16)
            assert(peds[id].prop)
            peds[id]=nil
            validation.retired=(validation.retired or 0)+1
            return
        end
        if name=="VEHICLE::CONTROL_LANDING_GEAR" or name=="VEHICLE::SET_VEHICLE_ENGINE_ON" then assert(v.prop); return end
        if name=="GRAPHICS::DRAW_LIGHT_WITH_RANGE" then return end
        if name=="FIRE::ADD_EXPLOSION" then validation.impacts=(validation.impacts or 0)+1; return end
        if name=="FIRE::START_SCRIPT_FIRE" then validation.fires=(validation.fires or 0)+1; return validation.fires end
    end
    if validation.stageSmoke and (name=="FIRE::ADD_EXPLOSION" or name=="FIRE::START_SCRIPT_FIRE") then
        return 1
    end
    if validation.stageSmoke and (name=="VISE::_CREATE_OBJECT_TRACKED" or name=="VISE::_CREATE_VEHICLE_TRACKED"
        or name=="VISE::_CREATE_PED_TRACKED") then
        validation.stageRequests=(validation.stageRequests or 0)+1
        return nil
    end
    if name=="STREAMING::IS_MODEL_IN_CDIMAGE" then return h=="0xBAFF145FB9690614" end
    if name=="VISE::_CREATE_OBJECT_TRACKED" then
        validation.created=(validation.created or 0)+1
        local req=1000+validation.created
        peds[handle(req)]={model=h,x=b,y=c,z=d,prop=true}
        return req
    end
    if name=="PATH::GET_SAFE_COORD_FOR_PED" then
        assert(sig=="v3,b,buf,i32->b" and d and f==0)
        if validation.noGround then return false end
        buffer.writef32(e,0,h)
        buffer.writef32(e,4,b)
        buffer.writef32(e,8,c-0.9)
        return true
    end
    if name=="VISE::_CREATE_PED_TRACKED" then
        assert(sig=="u64,v3,f32->u32")
        validation.respawns=(validation.respawns or 0)+1
        local req=3000+validation.respawns
        validation.spawn={req=req,id=h,x=b,y=c,z=d,time=timer+150}
        return req
    end
    if name=="VISE::_CREATE_RESULT" then
        local a=validation.spawn
        if a and a.req==h then
            if a.time>timer then return 1,nil end
            validation.spawn=nil
            if validation.failLoad then return 3,nil end
            local new=ped(h,a.x,a.y)
            peds[new].model,peds[new].z,peds[new].mission=a.id,a.z,true
        end
        return 2,handle(h)
    end
    if name=="VISE::_CREATE_RELEASE" then
        if validation.spawn and validation.spawn.req==h then validation.spawn=nil end
        return true
    end
    if name=="OBJECT::DELETE_OBJECT" then
        local id=buffer.readstring(h,0,16)
        assert(peds[id].prop)
        peds[id]=nil
        validation.deleted=(validation.deleted or 0)+1
        return
    end
    if name=="ENTITY::SET_ENTITY_COLLISION" or name=="ENTITY::FREEZE_ENTITY_POSITION"
        or name=="OBJECT::_SET_OBJECT_SCALE" or name=="ENTITY::SET_ENTITY_ROTATION" then
        assert(v.prop)
        if name=="ENTITY::SET_ENTITY_ROTATION" then validation.strip=true end
        return
    end
    if name=="CLOCK::GET_CLOCK_DAY_OF_MONTH" then return 1+math.floor(worldClock/1440)%31 end
    if name=="CLOCK::GET_CLOCK_YEAR" then return 2026 end
    if name=="CLOCK::GET_CLOCK_MONTH" then return 9 end
    if name=="CLOCK::GET_CLOCK_HOURS" then return math.floor(worldClock/60)%24 end
    if name=="CLOCK::GET_CLOCK_MINUTES" then return worldClock%60 end
    if name=="PED::_BLOCK_PED_CLEANUP_FOR_TIME" then
        assert(not v.player and b>0 and b<=8)
        v.kept=(v.kept or 0)+1
        return
    end
    if name=="ENTITY::SET_ENTITY_AS_MISSION_ENTITY" then v.mission=true return end
    if name=="ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED" then
        peds[buffer.readstring(h,0,16)].mission=false
        return
    end
    if name=="ENTITY::GET_ENTITY_HEALTH" then return v.health or 100 end
    if name=="ENTITY::GET_ENTITY_MAX_HEALTH" then return v.maxhp or 100 end
    if name=="ENTITY::SET_ENTITY_MAX_HEALTH" then v.maxhp=b return end
    if name=="PED::APPLY_DAMAGE_TO_PED" then
        assert(sig=="h,i32,i32,h,b,u32->" and v.animal and not v.dead and peds[d] and not peds[d].animal and b>0)
        v.health=math.max(0,(v.health or 100)-b)
        v.dead=v.health==0
        v.hits=(v.hits or 0)+1
        return
    end
    if name=="ENTITY::SET_ENTITY_HEALTH" then
        assert(not v.player and not v.animal)
        if b<=0 then assert(sig=="h,i32,h,b,b->" and peds[c]) end
        v.health=b
        if b==0 then v.dead=true end
        return
    end
    if name=="ENTITY::IS_ENTITY_DEAD" then return v.dead==true and not v.delayedDeath and (v.health or 100)<=0 end
    if name=="PED::_BLOCK_PED_GETUP_FOR_TIME" then v.getUp=timer+b return end
    if name=="TASK::TASK_SET_CROUCH_MOVEMENT" then v.crouch=b==1 return end
    if name=="PED::_PED_WAS_KILLED_BY_HEADSHOT" then return v.headshot==true end
    if name=="PED::GET_PED_LAST_DAMAGE_BONE" then
        buffer.writeu32(b,0,v.hit or 0)
        return v.hit~=nil
    end
    if name=="PED::GET_PED_CAUSE_OF_DEATH" then return 0 end
    if name=="ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY" then return v.shooter end
    if name=="ENTITY::IS_ENTITY_A_PED" then return v~=nil end
    if name=="PED::_IS_PED_A_COP" then return v.cop==true end
    if name=="TASK::TASK_COMBAT_PED" then
        assert(v.cop and peds[b] and not peds[b].player and sig=="h,h,u32,i32,i32,i32->")
        v.threat=b
        return
    end
    if name=="LAW::_REQUEST_POLICE_SPAWN_AT_COORDS" then
        assert(sig=="v3,v3,u32,h,i32,b->b")
        local suspect=...
        assert(peds[suspect] and not peds[suspect].player)
        validation.suspect=suspect
        validation.calls=(validation.calls or 0)+1
        return true
    end
    if name=="WEAPON::GET_CURRENT_PED_WEAPON" then buffer.writeu32(b,0,1001) return true end
    if name=="WEAPON::IS_WEAPON_A_GUN" then return h==1001 end
    if name=="PED::IS_PED_SHOOTING" then return v.shooting==true end
    if name=="ENTITY::_GET_LAST_DAMAGE_AMOUNT_BY_TYPE" then return 0 end
    if name=="PED::RESURRECT_PED" or name=="PED::REVIVE_INJURED_PED" then
        if name=="PED::RESURRECT_PED" then v.revivals=(v.revivals or 0)+1 end
        if v.rejectRise and (v.revivals or 0)<=v.rejectRise then return end
        v.dead=false
        return
    end
    if name=="PED::IS_PED_RUNNING_MOBILE_PHONE_TASK" then return v.phone==true end
    if name=="PED::IS_PED_USING_ANY_SCENARIO" then return v.busy==true end
    if name=="PED::_IS_PED_USING_HAND_ITEM" then return v.item==true end
    if name=="PED::IS_PED_IN_MELEE_COMBAT" then return false end
    if name=="WEAPON::IS_PED_ARMED" then return v.armed==true end
    if name=="WEAPON::SET_CURRENT_PED_WEAPON" then v.armed=false return end
    if name=="TASK::CLEAR_PED_SECONDARY_TASK" then v.phone=false v.busy=false return end
    if name=="TASK::_TASK_CLEAR_ITEM_INTERACTION_SECONDARY" then v.item=false return end
    if name=="TASK::TASK_FLEE_PED" then v.flee=true return end
    if name=="TASK::TASK_HANDS_UP" then v.plead=true return end
    if name=="TASK::TASK_TURN_PED_TO_FACE_ENTITY" then v.watch=true return end
    if name=="ENTITY::SET_ENTITY_NO_COLLISION_ENTITY" then
        assert(peds[b] and h~=b and c==true)
        validation.pairFrames=(validation.pairFrames or 0)+1
        return
    end
    if name=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then
        assert(not v.player and not v.wall and not v.riding)
        v.warps=(v.warps or 0)+1
        if not v.stuck then v.x,v.y,v.z=b,c,d end
        return
    end
    if name=="ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE" then
        local angle=math.rad(v.heading or 0)
        return v.x-0.15*math.sin(angle),v.y+0.15*math.cos(angle),v.z+0.56+(v.neckOffset or 0)
    end
    if name=="PLAYER::PLAYER_PED_ID" then return me end
    if name=="STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS" then return switching end
    if name=="ANIMSCENE::_IS_CUTSCENE_PLAYING" then return cutscene end
    if name=="VISE::_IS_MISSION_ACTIVE" then return mission end
    if name=="MISC::GET_GAME_TIMER" then return timer end
    if name=="VISE::_SHOW_HINT" then return 1 end
    if name=="VISE::_POOL_SNAPSHOT" then
        snapshots += 1
        return if h==1 then #vehicles else #pool
    end
    if name=="VISE::_POOL_SNAPSHOT_AT" then return (if h==1 then vehicles else pool)[b+1] end
    if name=="VISE::_POOL_FIND_NEAREST" then
        local closest, r = nil, e*e
        for _, who in ipairs(if h==1 then vehicles else pool) do
            if who~=f and peds[who] then
                local dist=(peds[who].x-b)^2+(peds[who].y-c)^2
                if dist < r then closest, r = who, dist end
            end
        end
        return closest
    end
    if name=="ENTITY::DOES_ENTITY_EXIST" then return v~=nil end
    if name=="ENTITY::GET_ENTITY_MODEL" then return v.model end
    if name=="ENTITY::GET_ENTITY_COORDS" then return v.x,v.y,v.z end
    if name=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if name=="ENTITY::GET_ENTITY_HEADING" then return 0 end
    if name=="ENTITY::SET_ENTITY_HEADING" then v.heading=b return end
    if name=="PED::GET_PED_BONE_COORDS" then return v.x,v.y,v.z+0.65 end
    if name=="PED::GET_PED_BONE_INDEX" then return 7 end
    if name=="ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME" then return if v.noJoints then -1 else 7 end
    if name=="ENTITY::_BREAK_ENTITY_FRAGMENT_AT_BONE" then
        validation.severed = validation.severed or {}
        table.insert(validation.severed,{h,b})
        return
    end
    if name=="ENTITY::_IS_FRAGMENT_BONE_BROKEN" then
        validation.breakConfirmed = validation.breakConfirmed or {}
        validation.breakConfirmed[h]=true
        return true
    end
    if name=="PED::_SET_BLEEDING_WOUND_EFFECT_ON_PED" then
        assert(sig=="h,i32,i32,v3,v3,f32->" and (c==14283 or c==21030 or c==14))
        v.wound,v.tag=true,c
        return
    end
    if name=="PED::_UPDATE_BLEEDING_WOUND_EFFECT_ON_PED" then
        assert(b>=0 and b<=1)
        v.amount=b
        v.wound=b>0
        return
    end
    if name=="TASK::TASK_WANDER_IN_AREA" then
        assert(not v.player and not v.riding and not v.animal and not v.dead and sig=="h,v3,f32,f32,f32,b->")
        assert(e>0 and e<=(if v.cop then 22 else 3) and type(b)=="number" and type(c)=="number" and type(d)=="number")
        v.roams=(v.roams or 0)+1
        v.path={x=b,y=c,z=d}
        return
    end
    if name=="TASK::TASK_WANDER_STANDARD" then
        assert(not v.player and not v.riding and not v.animal and not v.dead)
        v.roams=(v.roams or 0)+1
        return
    end
    if name=="ENTITY::IS_ENTITY_A_VEHICLE" then return v.car or v.boat end
    if name=="ENTITY::GET_ENTITY_SPEED" then return v.speed or 0 end
    if name=="VEHICLE::IS_THIS_MODEL_A_CAR" then return h=="test-car" end
    if name=="VEHICLE::IS_THIS_MODEL_A_BOAT" then return h=="test-boat" end
    if name=="VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS" then return v.capacity or 3 end
    if name=="ENTITY::IS_ENTITY_IN_WATER" then return v.floating==true end
    if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then
        assert((v.car or v.boat) and sig=="h,i32->h" and b>=-1 and b<(v.capacity or 3))
        return v.seats and v.seats[b]
    end
    if name=="VEHICLE::IS_VEHICLE_WINDOW_INTACT" then
        assert(v.car and sig=="h,i32->b")
        return not (v.broken and v.broken[b])
    end
    if name=="VEHICLE::SMASH_VEHICLE_WINDOW" then
        assert(v.car and sig=="h,i32->" and b>=0 and b<=7)
        v.attempts=(v.attempts or 0)+1
        if not v.armoured then
            v.broken=v.broken or {}
            v.broken[b]=true
        end
        return
    end
    if name=="VEHICLE::SET_VEHICLE_DOOR_OPEN" then
        local rider=v.seats and peds[v.seats[b-1]]
        assert(v.car and sig=="h,i32,b,b->" and ((v.broken and v.broken[b]) or (rider and rider.revivals and not rider.dead)))
        v.openedDoors=v.openedDoors or {}
        v.openedDoors[b]=true
        v.open=b
        return
    end
    if name=="ENTITY::SET_ENTITY_VELOCITY" then
        assert(not v.riding and sig=="h,v3->" and b*b+c*c<14)
        if v.player then
            assert(d==0 and not v.swimming and not v.dead and b*b+c*c<=2.86^2)
            v.stepsIn=(v.stepsIn or 0)+1
        end
        if v.fell and d<0 then v.tug=true end
        if d==0 and not v.stuck then
            v.x+=b*(validation.frameTime or 0.05)
            v.y+=c*(validation.frameTime or 0.05)
        end
        return
    end
    if name=="TASK::TASK_WANDER_SWIM" then
        assert(sig=="h,f32->" and (v.swimming or v.diving) and b>0 and not v.player)
        v.swims=(v.swims or 0)+1
        return
    end
    if name=="PED::IS_PED_SWIMMING_UNDER_WATER" then return v.diving==true end
    if name=="PED::_GET_PED_UNDERWATER_BREATH_REMAINING" then
        if v.noBreath then return nil end
        return math.max(0,(v.airLimit or 12)-(v.airUsed or 0))
    end
    if name=="PED::_GET_PED_UNDERWATER_BREATH_CONSUMED" then return v.airUsed or 0 end
    if name=="PED::SET_PED_MAX_TIME_UNDERWATER" then
        assert(sig=="h,f32->" and b>0)
        v.airLimit=b
        return
    end
    if name=="ENTITY::_GET_ENTITY_LOCAL_BOUNDING_BOX" then
        buffer.writef32(b,0,-1) buffer.writef32(b,4,-2) buffer.writef32(b,8,-0.7)
        buffer.writef32(c,0,1) buffer.writef32(c,4,2) buffer.writef32(c,8,0.85)
        return
    end
    if name=="ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS" then
        if v.side then return c-v.y,v.x-b,d-v.z end
        return b-v.x,c-v.y,d-v.z
    end
    if name=="ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS" then
        if v.side then return v.x-c,v.y+b,v.z+d end
        return v.x+b,v.y+c,v.z+d
    end
    if name=="VEHICLE::GET_VEHICLE_BODY_HEALTH" then return v.bodyHealth or 1 end
    if name=="VEHICLE::SET_VEHICLE_BODY_HEALTH" then assert(v.car and not v.mission and b>=0 and b<=1) v.bodyHealth=b return end
    if name=="VEHICLE::GET_VEHICLE_ENGINE_HEALTH" then return v.engineHealth or 1 end
    if name=="VEHICLE::SET_VEHICLE_ENGINE_HEALTH" then assert(v.car and b>=0 and b<=1) v.engineHealth=b return end
    if name=="VEHICLE::GET_VEHICLE_PETROL_TANK_HEALTH" then return v.petrolHealth or 1 end
    if name=="VEHICLE::SET_VEHICLE_PETROL_TANK_HEALTH" then assert(v.car and b>=0 and b<=1) v.petrolHealth=b return end
    if name=="VEHICLE::SET_VEHICLE_UNDRIVEABLE" then v.undriveable=true return end
    if name=="PED::_IS_BLOODY" then return v.bloody==true end
    if name=="PED::APPLY_PED_DAMAGE_PACK" then
        v.stains=v.stains or {}
        v.stains[b]=true
        return
    end
    if name=="PED::_CLEAR_PED_SPECIFIC_DAMAGE_PACK" then v.stains[b]=nil return end
    if name=="GRAPHICS::_REQUEST_SCRIPTED_DECAL_TEXTURES" then
        assert(h==-904046344)
        validation.preloaded=true
        return
    end
    if name=="GRAPHICS::ADD_DECAL" then
        assert(validation.preloaded)
        assert(peds[e] and h==-904046344 and sig=="i32,v3,h,v3,f32,f32,f32,f32,f32,f32,f32,f32,b,b,b,b->i32")
        validation.marks=(validation.marks or 0)+1
        peds[e].marks=(peds[e].marks or 0)+1
        return validation.marks
    end
    if name=="GRAPHICS::REMOVE_DECAL" then validation.removed=(validation.removed or 0)+1 return end
    if name=="GRAPHICS::_ADD_BLOOD_POOL_AT_COORDS_WITH_PARAMS" then
        validation.pool=(validation.pool or 0)+1
        return
    end
    if name=="PED::_REQUEST_RAGDOLL_FOR_PED" then
        assert(buffer.len(b)==128 and buffer.readu32(b,0)==0x4349E22B)
        v.fell=true
        v.downUntil=timer+buffer.readi32(b,8)
        return true
    end
    if name=="TASK::IS_PED_GETTING_UP" then return v.rising==true end
    if name=="PED::_GET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then return v.blocked==true end
    if name=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then v.blocked=b return end
    if name=="PED::SET_PED_MOVE_RATE_OVERRIDE" then
        assert(b>=0.60 and b<=1.81)
        v.rate=b
        return
    end
    if name=="PED::_CLEAR_PED_MOVE_RATE_OVERRIDE" then v.rate=nil return end
    if name=="TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY" then
        assert(not v.riding and not v.player and peds[b] and sig=="h,h,v3,f32,i32,i32->")
        if peds[b].car then v.doorPath={v=b,x=c,y=d,speed=f} return end
        if peds[b].boat then
            if not v.swimming and not v.diving then
                assert(f==2.6 and g==1800)
                v.shoreApproach=b
                return
            end
            assert(f>0)
            v.alongside={boat=b,x=c,y=d}
            v.runTo=nil
            return
        end
        v.stagger=true
        v.steps=(v.steps or 0)+1
        return
    end
    if name=="PED::IS_PED_SITTING_IN_ANY_VEHICLE" then return v.riding==true and not v.slumped end
    if name=="PED::GET_VEHICLE_PED_IS_USING" then
        assert(sig=="h,b->h" and b==false)
        return if v.riding then v.carId else nil
    end
    if name=="PED::IS_PED_IN_ANY_VEHICLE" then
        assert(sig=="h,b,b,b->b" and not b and not c and not d)
        return v.riding==true
    end
    if name=="PED::IS_PED_GETTING_INTO_A_VEHICLE" then return v.entering==true end
    if name=="PED::IS_PED_ENTERING_ANY_TRANSPORT" then return v.transport==true end
    if name=="TASK::CLEAR_PED_TASKS_IMMEDIATELY" then
        v.entering,v.transport,v.interrupted=false,false,true
        return
    end
    if name=="TASK::TASK_LEAVE_ANY_VEHICLE" then
        if v.carId then
            local vehicle=peds[v.carId]
            assert(not v.dead and v.riding and vehicle.seats[v.seat]==h and
                ((vehicle.openedDoors and vehicle.openedDoors[v.seat+1]) or (vehicle.speed or 0)>=2.5))
            v.pullAttempts=(v.pullAttempts or 0)+1
            if vehicle.jam then return end
            vehicle.seats[v.seat]=nil
            v.x,v.y=v.exitX,v.exitY
        end
        v.riding,v.exited=false,true
        return
    end
    if name=="ENTITY::IS_ENTITY_A_MISSION_ENTITY" then return v.mission==true end
    if name=="ENTITY::DOES_ENTITY_HAVE_PHYSICS" then return not v.noPhysics end
    if name=="ENTITY::DOES_ENTITY_HAVE_DRAWABLE" then
        validation.rayTarget=v
        return not v.noDrawable
    end
    if name=="ENTITY::HAS_ENTITY_CLEAR_LOS_TO_COORD" then
        local t=validation.rayTarget
        assert(sig=="h,v3,b,b->b" and e==false and f==false and type(b)=="number" and type(d)=="number")
        assert(not v.noPhysics and not t.noPhysics and not t.noDrawable and not (t.animal and t.dead))
        validation.rays=(validation.rays or 0)+1
        if t.hideDuringHold then return false end
        if t.shoulderInRay and d<t.z+0.38 then return false end
        return not t.wall and not v.wall
    end
    if name=="PED::IS_PED_A_PLAYER" then return v.player==true end
    if name=="PED::IS_PED_HUMAN" then return not v.animal end
    if name=="PED::IS_PED_DEAD_OR_DYING" then return v.dead==true end
    if name=="PED::IS_PED_ON_FOOT" then return not v.riding and not v.diving end
    if name=="PED::IS_PED_SWIMMING" then return v.swimming==true end
    if name=="PED::IS_PED_RAGDOLL" then return v.ragdoll==true or timer<(v.downUntil or 0) end
    if name=="PED::CHANGE_PED_STAMINA" then
        assert(h==me and b>0)
        if b==28 then validation.fed = (validation.fed or 0)+1 end
        return true
    end
    if name=="PED::_SET_STAMINA_DEPLETION_MULTIPLIER" or name=="PED::_SET_STAMINA_RECHARGE_MULTIPLIER" then
        assert(h==me)
        return
    end
    if name=="PED::GET_PED_CONFIG_FLAG" or name=="PED::SET_PED_CONFIG_FLAG" then
        assert(v and (b==211 or b==540 or b==209))
        v.flags=v.flags or {[211]=true,[209]=true,[540]=false}
        if name=="PED::GET_PED_CONFIG_FLAG" then assert(sig=="h,i32->b") return v.flags[b] end
        assert(sig=="h,i32,b->" and type(c)=="boolean")
        v.flags[b]=c
        return
    end
    if name=="TASK::TASK_STAND_STILL" or name=="TASK::TASK_GO_TO_ENTITY" then
        assert(v and not v.animal and not v.dead and not v.riding)
        if v.player then
            assert(name=="TASK::TASK_GO_TO_ENTITY" and c==420 and d==0.43 and e==3.2 and peds[b] and not peds[b].wall)
            v.walkAssist=b
        end
        v.runTo=nil
        if name=="TASK::TASK_GO_TO_ENTITY" then
            assert(sig=="h,h,i32,f32,f32->" and (b~=me or d>4 or c<500) and c<=2500)
            validation.chase = {h,b,e}
            if v.simulateChase and (c==2400 or c==420) then v.runTo={h=b,stop=d,speed=e,expires=timer+c} end
            if c==480 and v.standResists then
                v.steppedIn=true
                v.stuck=false
            end
        end
        table.insert(orders,{name,h,b})
        return
    end
    if name=="CAMERA::GET_FINAL_RENDERED_CAM_COORD" then return 0,validation.cameraY or 4,1 end
    if name=="ENTITY::IS_ENTITY_VISIBLE" or name=="ENTITY::IS_ENTITY_ON_SCREEN" then return not v.hidden end
    if name=="GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD" then
        buffer.writef32(d,0,0.50+h*0.105)
        buffer.writef32(e,0,0.35-c*0.18)
        return true
    end
    error("Unexpected native " .. name)
end
local function noop() end
local vise = {
    joaat=function(s) return ({bonnet=11,boot=12,bodyshell=13,FB_Jaw=14})[s] or 1 end,
    log=function(t) table.insert(logs,t) end,
    input={
        just_pressed=function(k) return key==k end,
        pad_just_pressed=function(k) return k=="RS" and trigger end,
        pad_is_down=function(k) return (k=="LS" and lStick) or (k=="LB" and lbHeld) or (k=="RB" and rbHeld) end,
    },
    native={
        available=function() return available end, resolve=function(s)
            if string.find(s,"MOVEMENT_CLIPSET") or string.find(s,"AUDIO::") or s=="ENTITY::SET_ENTITY_SCALE" then return nil end
            return s
        end,
        handle_valid=function(h) return type(h)=="string" and #h==16 end,
        call=native,
    },
    audio={
        play_at=function(path)
            table.insert(audioCalls,path)
            return #audioCalls
        end,
        listener=noop,stop=noop,
    },
    anim={pose={
        set_many=function(h,bones,options)
            assert(peds[h] and options.ttl>0 and options.additive)
            if bones.SKEL_L_UpperArm then validation.reach=true end
            for _, row in pairs(bones) do
                local q=row.rot
                assert(math.abs(q.x^2+q.y^2+q.z^2+q.w^2-1)<0.0001)
            end
            return true
        end,
        clear=noop, clear_all=function() validation.cleared=true end,
    }},
    ui={
        on_hud=function(cb) hudFn=cb end, on_menu=function(cb) menuFn=cb end,
        available=function() return overlay end, viewport_size=function() return 1920,1080 end,
        window=function(_,cb) cb() end, checkbox=function(_,v) return v end,
        slider_int=function(_,v) return v end, button=function() return false end,
        text=noop, separator=noop, same_line=noop, draw_line=function(_,_,_,_,r,g,b,a,t)
            if r>0.1 and b<0.08 and g<0.08 and t>0 and a>0 then validation.stream=true end
        end, draw_rect=function(_,_,_,_,r,g,b,a)
            if r==0.71 and g==0.75 and a>0 then validation.eye=true end
            if r>0.1 and b<0.08 and g<0.08 and a>0 then validation.teeth=true end
        end, draw_text=function(_,_,t)
            if validation.crisis and string.sub(t,1,2)=="T-" then validation.warning=t end
        end,
    },
    events={on=function(_,cb) restoreFn=cb end},
    on_tick=function(cb) tickFn=cb end, on_unload=function(cb) unloadFn=cb end,
}
local function step(ms,k)
    timer += ms
    -- Opt-in game locomotion for close pursuit tests. Travel by task speed,
    -- stopping at its requested radius or when another task takes over.
    for _,v in pairs(peds) do
        local task=v.runTo
        local t=task and peds[task.h]
        if t and timer<task.expires then
            local dx,dy=t.x-v.x,t.y-v.y
            local len=math.sqrt(dx*dx+dy*dy)
            local distance=math.clamp(len-task.stop,0,ms*task.speed/1000)
            if distance>0 then
                v.x+=dx/len*distance
                v.y+=dy/len*distance
                v.ran=true
                if v.shore then v.swimming=v.y>=v.shore end
            end
        end
        if v.airClock and v.diving then
            v.airUsed=(v.airUsed or 0)+ms/1000
            if v.flags and v.flags[211] and v.airUsed>(v.airLimit or 12) then v.dead=true; v.health=0 end
        end
    end
    key = k or ""
    validation.callsThisTick=0
    tickFn(0.033)
    validation.peak=math.max(validation.peak or 0,validation.callsThisTick)
    key, trigger, lStick, lbHeld, rbHeld = "", false, false, false, false
    hudFn()
    for _, line in ipairs(logs) do
        assert(not string.find(line, "stopped") and not string.find(line,"::") and not string.find(line,"| pose |"), line)
    end
end
local function advance(ms)
    while ms > 0 do
        step(math.min(ms,50))
        ms -= 50
    end
end
