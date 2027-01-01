-- Night Fever VI 1.17.0. Unloaded districts hold counts, never entity handles.
local CitySim = {}
local downtown = 8 -- Radar.block(Wave.tile({x=-16.9,y=-905}))
local function weight(i)
    if i == downtown then return 8 end
    local col, row = (i-1)%5, math.floor((i-1)/5)
    return if math.abs(col-2)+math.abs(row-1)==1 then 3 else 1
end

function CitySim.new(minute)
    return {cells=table.create(25,0), reserve=0, last=minute, wave=0, nextWalk=0, seq=0}
end

function CitySim.move(s, i, delta)
    if s.cells[i]+delta<0 then return false end
    s.cells[i]+=delta
    s.reserve+=delta
    return true
end

-- One snapshot per step. Migrants cannot cross two district boundaries in a step.
function CitySim.advance(s, minute, here, loaded, ceiling, speed)
    if speed<=0 or (s.reserve==0 and loaded==0) then s.last=minute; return end
    local steps=math.floor((minute-s.last)/10)
    if steps<=0 then return end
    s.last+=steps*10
    for _=1,math.min(steps,6) do
        s.wave+=1
        local old=table.clone(s.cells)
        local room=math.max(0,ceiling-s.reserve)
        local budget=math.min(room,math.ceil((s.reserve+loaded)*speed/400)+2)
        -- Seed from the first confirmed local outbreak, then through other travel hubs.
        local wants,total={},0
        for i,n in ipairs(old) do
            local flow=math.floor(n/60)
            if flow>0 then
                local col=(i-1)%5
                local shift=({1,5,-1,-5})[1+(s.wave+i)%4]
                local j=i+shift
                if j>=1 and j<=25 and not (shift==1 and col==4 or shift==-1 and col==0) then
                    CitySim.move(s,i,-flow)
                    CitySim.move(s,j,flow)
                end
            end
            local density=weight(i)
            local seeds=if i==here then loaded else 0
            local imported=if s.reserve>=12 then density else 0
            wants[i]=(seeds+imported+n^0.65)*density*math.max(0,1-n/(ceiling*density/32+1))
            total+=wants[i]
        end
        if budget>0 and total>0 then
            local carry=(s.wave*0.61803399)%1
            for i,w in ipairs(wants) do
                carry+=budget*w/total
                local add=math.floor(carry)
                carry-=add
                if add>0 then CitySim.move(s,i,add) end
            end
        end
    end
end

function CitySim.goal(n,central)
    if n<=0 then return 0 end
    return math.min(if central then 38 else 16,math.ceil(math.sqrt(n)*(if central then 1.4 else 0.75)))
end

-- Avoid piling up at a fixed radius or repeatedly hitting the same safe point.
function CitySim.walkPoint(s,origin,point,clear)
    for _=1,6 do
        s.seq+=1
        local a=s.seq*2.39996323
        local r=44+(s.seq*23)%62
        local p=point(origin,r*math.cos(a),r*math.sin(a))
        if p then
            local d=(origin.x-p.x)^2+(origin.y-p.y)^2
            if d>=38^2 and d<=110^2 and clear(p) then return p,math.deg(a)%360 end
        end
    end
    return nil,nil
end

-- Only bind variables present in this build. The layer belongs to this script.
local layer="nfvi_buildings"
local variables={
    "light_pollution","light_artificial_ext_mult","light_artificial_int_mult",
    "light_artificial_ext_down_intensity","light_artificial_ext_up_intensity",
    "light_artificial_int_down_intensity","light_artificial_int_up_intensity",
    "light_artificial_ext_down_col_r","light_artificial_ext_down_col_g","light_artificial_ext_down_col_b",
    "light_artificial_ext_up_col_r","light_artificial_ext_up_col_g","light_artificial_ext_up_col_b",
    "light_artificial_int_down_col_r","light_artificial_int_down_col_g","light_artificial_int_down_col_b",
    "light_artificial_int_up_col_r","light_artificial_int_up_col_g","light_artificial_int_up_col_b",
    "building_emissive_multiplier","window_emissive_multiplier","building_lights_mult",
    "lights_on_buildings","light_emissive_mult","light_emissive_scale","light_artificial_mult",
    "emissive_multiplier","emissive_mult","lights_on_ground","lights_on_ground_intensity"
}
local fixtures={
    "light_billboard_01a","light_beacon_01a","light_helipad_02a","light_helipad_rig_06a",
    "light_wall_18a","light_wall_utility_01a","light_wall_utility_02a","floodlight_01b",
    "light_highbay_02a","light_ceiling_recessed_02a","light_ceiling_recessed_03a",
    "light_emergency_01a","ind_light_02b","ind_light_03a","ind_light_04a","ind_light_05a",
    "ind_light_06a","ind_light_07b","sign_neon_benedict_01a","sign_neon_blarneys_01a",
    "sign_neon_cocktail_01a","sign_neon_open_02a","sign_neon_open_03a","sign_neon_open_04a",
    "sign_neon_patriot_01a","sign_neon_patriotbeer_01a"
}

function CitySim.restore(g,api,call)
    local f=g.facade
    if not f then return end
    if api.timecycle and api.timecycle.reset_var then pcall(api.timecycle.reset_var,layer,nil,0) end
    for _,r in ipairs(f.models) do
        if r.p then call("ENTITY::REMOVE_MODEL_HIDE","v3,f32,u64,b->",r.p.x,r.p.y,r.p.z,580.0,r.id,false) end
    end
    g.facade=nil
end

function CitySim.blackout(g,api,call,origin,now)
    if not g.facade then
        local f={models={},cursor=0,next=0,changed=0,hidden=0,check=0}
        g.facade=f
        if api.mm3_64 then
            for _,name in ipairs(fixtures) do
                local ok,id=pcall(api.mm3_64,"prop_am_"..name)
                if ok and type(id)=="string" then table.insert(f.models,{id=id}) end
            end
        end
    end
    local f=g.facade
    if now<f.next then return end
    f.next=now+0.12
    local tc=api.timecycle
    if now>=f.check and tc and tc.get_var and tc.set_var and tc.reset_var then
        f.check=now+8
        local found={}
        for _,key in ipairs(variables) do
            local read,v=pcall(tc.get_var,key)
            if read and v then
                local ok,set=pcall(tc.set_var,{id=layer,var=key,value=0,blend=0,alpha=1,fade_seconds=0})
                if ok and set then table.insert(found,key) end
            end
        end
        f.changed=#found
        if #found>0 then f.check=math.huge end
        if not f.logged or #found>0 then
            api.log("Night Fever VI | building lighting overrides | "..table.concat(found,", "))
            f.logged=true
        end
    end
    if #f.models==0 then return end
    for _=1,2 do
        f.cursor=f.cursor%#f.models+1
        local r=f.models[f.cursor]
        if r.p and (r.p.x-origin.x)^2+(r.p.y-origin.y)^2+(r.p.z-origin.z)^2>175^2 then
            call("ENTITY::REMOVE_MODEL_HIDE","v3,f32,u64,b->",r.p.x,r.p.y,r.p.z,580.0,r.id,false)
            r.p=nil
            f.hidden-=1
        end
        if not r.p and call("ENTITY::CREATE_MODEL_HIDE","v3,f32,u64,b,b->",origin.x,origin.y,origin.z,580.0,r.id,true,false) then
            r.p=origin
            f.hidden+=1
        end
    end
end
return CitySim
