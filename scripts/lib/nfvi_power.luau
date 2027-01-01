-- Night Fever VI 1.29.0. Night with the power off.
-- Street lights, windows and signs are normally scheduled by the game clock.
-- This copies tonight's lighting values, holds them, and moves the game clock
-- to noon so that the schedules switch off. The outbreak keeps its own time.
-- Whether every light in this build follows the clock has not been confirmed.
local Power={}
Power.__index=Power
local layer,extra="nfvi_night","nfvi_found"
local need={"light_dir_mult","sun_intensity","moon_intensity","sun_illuminance","moon_illuminance","ambient_sky"}
-- Names from VISE 1.2.2's verified table, then public GTA V timecycle names.
-- Names this build does not have are skipped.
local copied={
    "sun_col_r","sun_col_g","sun_col_b","light_dir_mult","ambient_sky","sun_scatter_r","sun_scatter_g","sun_scatter_b",
    "sky_scatter_r","sky_scatter_g","sky_scatter_b","fog_density","fog_height","fog_falloff","fog_density_layer_1",
    "fog_volume_mult","sky_col_r","sky_col_g","sky_col_b","sky_intensity","haze","fog_shadow","bloom","desaturation",
    "exposure","exposure_tweak","contrast","color_temp","color_tint",
    "postfx_exposure_min","postfx_exposure_max","light_natural_amb_down_col_r","light_natural_amb_down_col_g",
    "light_natural_amb_down_col_b","light_natural_amb_down_intensity","light_natural_amb_up_col_r",
    "light_natural_amb_up_col_g","light_natural_amb_up_col_b","light_natural_amb_up_intensity",
    "light_natural_amb_up_intensity_mult","light_directional_amb_col_r","light_directional_amb_col_g",
    "light_directional_amb_col_b","light_directional_amb_intensity","light_directional_amb_intensity_mult",
    "sky_zenith_col_r","sky_zenith_col_g","sky_zenith_col_b","sky_zenith_col_inten","sky_azimuth_east_col_inten",
    "sky_azimuth_west_col_inten","sky_azimuth_transition_col_inten","sky_hdr","sky_stars_iten","sky_plane_inten"
}
-- Guessed names of fixed-light controls. Found ones are logged and set to 0.
local heads={"emissive","light_emissive","emissive_light","emissive_night","building_emissive","window_emissive","window","window_light",
    "window_lights","building_light","building_lights","light_artificial","artificial_light","artificial_lights","street_light",
    "street_lights","streetlight","streetlights","lod_light","lod_lights","light_lod","distant_light","distant_lights",
    "light_distant","far_lights","city_light","city_lights","neon","night_lights"}
local tails={"","_intensity","_mult","_multiplier","_intensity_mult","_intensity_multiplier","_scale","_intensity_scale",
    "_brightness","_strength","_global_mult","_night_mult"}
-- These would also affect car lights, so they are only logged.
local watch={"local_light_intensity","local_light_mult","local_lights_mult","local_lights_intensity","light_local_mult",
    "light_intensity_mult","lights_intensity_mult","light_mult","lights_mult","light_range_mult","sprite_brightness","sprite_size"}

function Power.new(x)
    return setmetatable({x=x,on=false,state="waiting for night",found={},at=0,cursor=0,nextCar=0,cars={}},Power)
end
local function value(api,key)
    local ok,v=pcall(api.timecycle.get_var,key)
    v=ok and type(v)=="table" and v.game_value
    return if type(v)=="number" and v==v and math.abs(v)<1e9 then v else nil
end
local function hold(api,id,key,v)
    local ok,done=pcall(api.timecycle.set_var,{id=id,var=key,value=v,blend=0,alpha=1,fade_seconds=0})
    return ok and done==true
end
local function release(api,id) pcall(api.timecycle.reset_var,id,nil,0) end

-- Year, month (from 0), day, hour and minute of the outbreak while the game
-- clock is held, or nil when the game clock is right.
function Power:clock()
    if not self.on then return nil end
    local b=self.base
    local minute=b.minute+math.floor((self.now-b.at)*1000/b.ms)
    local y,mo,d=b.y,b.mo,b.d
    for _=1,math.floor(minute/1440) do
        d+=1
        local days=({31,if y%4==0 and (y%100~=0 or y%400==0) then 29 else 28,31,30,31,30,31,31,30,31,30,31})[mo+1]
        if d>days then d=1; mo+=1 end
        if mo>11 then mo=0; y+=1 end
    end
    minute%=1440
    return y,mo,d,math.floor(minute/60),minute%60
end
function Power:noon()
    return self.x.call("CLOCK::SET_CLOCK_TIME","i32,i32,i32,b->",11,0,0,false)
end
function Power:moon(level)
    -- The sun stands in for the moon at a few times its usual strength.
    self.level=level
    return hold(self.x.api,layer,"sun_illuminance",math.max(self.lux,0.05)*level)
end
function Power:start(level)
    local x=self.x
    local api,call=x.api,x.call
    local tc=api.timecycle
    self.tried=true
    if not tc or not tc.get_var or not tc.set_var or not tc.reset_var then self.state,self.bad="FAILED, this VISE has no lighting control",true; return end
    local seen={}
    for _,k in ipairs(need) do
        seen[k]=value(api,k)
        if not seen[k] then
            local ok,s=pcall(tc.status)
            self.state,self.bad="FAILED, VISE cannot read the lighting ("..tostring(ok and s).."): "..k,true
            return
        end
    end
    local y,mo,d=call("CLOCK::GET_CLOCK_YEAR","->i32"),call("CLOCK::GET_CLOCK_MONTH","->i32"),call("CLOCK::GET_CLOCK_DAY_OF_MONTH","->i32")
    local h,m=call("CLOCK::GET_CLOCK_HOURS","->i32"),call("CLOCK::GET_CLOCK_MINUTES","->i32")
    if not (y and mo and d and h and m) or mo<0 or mo>11 then self.state,self.bad="FAILED, no game clock",true; return end
    local ms=call("CLOCK::GET_MILLISECONDS_PER_GAME_MINUTE","->i32")
    self.lux=seen.moon_illuminance
    local values={}
    for _,k in ipairs(copied) do values[k]=value(api,k) end
    values.sun_intensity=seen.moon_intensity
    values.sun_scatter_mult=value(api,"sun_scatter_mult")
    local n,good=0,self:moon(level)
    for k,v in pairs(values) do
        if hold(api,layer,k,v) then n+=1 elseif k=="light_dir_mult" or k=="sun_intensity" or k=="ambient_sky" then good=false end
    end
    if not good or not self:noon() then
        release(api,layer)
        self.state,self.bad="FAILED, the game refused the lighting",true
        return
    end
    self.base={y=y,mo=mo,d=d,minute=h*60+m,at=self.now,ms=if ms and ms>=100 and ms<=600000 then ms else 5000}
    self.on,self.bad,self.cars,self.check=true,false,{},self.now+2
    self.state="on, "..n.." lighting values held"
    api.log(string.format("Night Fever VI | power off | clock %02d:%02d held at noon | %d values | moon %.4f | sun %.1f | sky %.4f | exposure %s",
        h,m,n,self.lux,seen.sun_illuminance,seen.ambient_sky,tostring(values.exposure)))
end
function Power:finish()
    if not self.on then return end
    local y,mo,d,h,m=self:clock()
    self.on=false
    local call=self.x.call
    if d~=self.base.d then call("CLOCK::SET_CLOCK_DATE","i32,i32,i32->",d,mo,y) end
    call("CLOCK::SET_CLOCK_TIME","i32,i32,i32,b->",h,m,0,false)
    release(self.x.api,layer)
    self.cars={}
    self.state="waiting for night"
    self.x.api.log(string.format("Night Fever VI | power off ended | clock back to %02d:%02d",h,m))
end
-- Drivers switch their headlights off at noon, so switch them on again.
-- Handles come from this tick's snapshot and are never used later.
function Power:headlights(origin)
    local x=self.x
    if self.now<self.nextCar or not x.world.POOL_VEHICLE then return end
    self.nextCar=self.now+0.1
    local total=x.call("VISE::_POOL_SNAPSHOT","i32->i32",x.world.POOL_VEHICLE) or 0
    if self.cursor>=total then self.cursor=0 end
    for i=self.cursor,math.min(self.cursor+7,total-1) do
        local v=x.call("VISE::_POOL_SNAPSHOT_AT","i32,i32->h",x.world.POOL_VEHICLE,i)
        if not v or (self.cars[v] or 0)>self.now or not x.exists(v) then continue end
        local p=x.pos(v)
        if not p or x.dist2(p,origin)>220^2 then continue end
        if not x.exists(x.call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",v,-1)) then continue end
        x.call("VEHICLE::SET_VEHICLE_LIGHTS","h,i32->",v,2)
        self.cars[v]=self.now+12
    end
    self.cursor+=8
end
-- Look for fixed-light controls, three names a tick, once a session.
function Power:scan()
    local api=self.x.api
    if self.scanned or not api.timecycle or not api.timecycle.get_var then return end
    local sets=#heads*#tails
    for _=1,3 do
        self.at+=1
        local i=self.at
        local key
        if i<=sets then key=heads[math.ceil(i/#tails)]..tails[(i-1)%#tails+1]
        elseif i<=sets+#watch then key=watch[i-sets]
        else
            self.scanned=true
            local line="Night Fever VI | light controls found | "..#self.found
            for _,f in ipairs(self.found) do
                local more=string.format(" | %s=%.3f%s",f.key,f.value,if f.zero then "" else " (left alone)")
                if #line+#more>240 then api.log(line); line="Night Fever VI | light controls" end
                line..=more
            end
            api.log(line)
            return
        end
        local v=value(api,key)
        if v then table.insert(self.found,{key=key,value=v,zero=i<=sets}) end
    end
end
function Power:step(now,origin,late,level)
    self.now=now
    if self.on and not late then self:finish() end
    if late and not self.on and not self.tried then self:start(level) end
    if not late then self.tried=false; if not self.bad then self.state="waiting for night (21:00 to 05:00)" end end
    if self.on then
        if level~=self.level then self:moon(level) end
        if now>=self.check then
            self.check=now+2
            local h=self.x.call("CLOCK::GET_CLOCK_HOURS","->i32")
            if h and (h<10 or h>14) then self:noon() end
        end
        self:headlights(origin)
    end
    self:scan()
    if self.scanned and not self.zeroed then
        self.zeroed=0
        for _,f in ipairs(self.found) do if f.zero and hold(self.x.api,extra,f.key,0) then self.zeroed+=1 end end
    end
end
function Power:stop()
    self:finish()
    if (self.zeroed or 0)>0 then release(self.x.api,extra) end
    self.zeroed=nil
    self.tried,self.bad=false,false
end
return Power
