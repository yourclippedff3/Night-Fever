-- Night Fever VI 1.29.0. Street riots: nearby civilians fight in pairs.
-- The fight order follows the Riot Mode in Kerosene (MIT, ACDevkit and contributors),
-- whose authors report it working in the game: block other reactions, plain attack
-- order, and give the order again whenever the game says the person is not fighting.
local M={}
local WAYS={"fists","fists, forced","baseball bats"}
local BAT=0x29E48687 -- from the item catalog published with Kerosene
function M.install(City,g)
local call,exists,ambient,walking,dist2=g.call,g.exists,g.ambient,g.walking,g.dist2
City.riotArmed={}
local function calm(h,r)
    City.riot[h]=nil
    if h==g.player() or g.cases()[h] or g.exposed()[h] or not City.valid(h,r) or not ambient(h,r.id) then return end
    call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,46,false)
    call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,5,false)
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false)
    call("TASK::CLEAR_PED_TASKS","h,b,b->",h,false,false)
    if walking(h) then call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,0,0) end
end
function City.calmAll() for h,r in pairs(City.riot) do calm(h,r) end end
function City.resetRiot()
    City.riotTest,City.riotSeen,City.riotSince,City.riotSay=false,nil,nil,nil
    City.riotWay,City.riotTries,City.riotHits,City.riotArmed=1,0,0,{}
end
City.resetRiot()
local function health(h) return call("ENTITY::GET_ENTITY_HEALTH","h->i32",h) or 0 end
local function attack(h,r,now)
    local way=City.riotWay
    r.next=now+2
    if r.way~=way then
        r.way,r.told,r.best=way,now,0
        call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
        call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,46,true) -- always fights
        call("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,5,true) -- fists against a weapon
        if way==2 then call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
        else call("TASK::CLEAR_PED_TASKS","h,b,b->",h,false,false) end
        if way==3 and not City.riotArmed[h] then
            City.riotArmed[h]=r.id
            call("VISE::_GIVE_ITEM_TO_PED","h,u32,i32->i32",h,BAT,1)
        end
    end
    if way==2 then call("PED::REGISTER_TARGET","h,h,b->",h,r.other,true) end
    call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,r.other,0,0,0,0)
end
-- 0 told only, 1 the game accepted the fight, 2 swinging or shooting, 3 someone got hurt.
local function progress(h,r)
    local n=0
    if call("PED::IS_PED_IN_COMBAT","h,h->b",h,r.other)==true then n=1 end
    if call("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==true or call("PED::IS_PED_SHOOTING","h->b",h)==true then n=2 end
    if health(h)<r.health then r.hurt=true end
    if r.hurt and n>0 then n=3 end
    return n
end
function City.unrest(ob)
    local now,crowd=g.clock(),g.crowd()
    local level=City.riots(ob.pct)
    local active=level>0 and not ob.collapse
    local tell={0,0,0,0}
    for h,r in pairs(City.riot) do
        if not active or now>=r.untilTime or not City.valid(h,r) or not ambient(h,r.id) or g.cases()[h] or g.exposed()[h]
        or not exists(r.other) or g.cases()[r.other] or not ambient(r.other,r.otherId) then calm(h,r); continue end
        if now>=(r.look or 0) then r.n,r.look=progress(h,r),now+0.25 end
        local n=r.n
        tell[n+1]+=1
        r.best=math.max(r.best or 0,n)
        if n>=2 and not r.scored then r.scored=true; City.riotHits+=1 end
        -- Nobody swinging after nine seconds: this way failed for this person.
        if r.best<2 and now-r.told>9 and not r.failed then r.failed=true; City.riotTries+=1 end
        if r.way~=City.riotWay then r.failed,r.scored=nil,nil end
        if r.way~=City.riotWay or (n==0 and now>=r.next) then attack(h,r,now) end
    end
    if City.riotTries>=4 and City.riotHits==0 and City.riotWay<#WAYS then
        g.log("Night Fever VI 1.29.0 | riot | "..WAYS[City.riotWay].." did not start a fight, trying "..WAYS[City.riotWay+1])
        City.riotWay+=1
        City.riotTries=0
    end
    local seen=City.riotSeen or {}
    City.riotSeen=seen
    local count=tell[1]+tell[2]+tell[3]+tell[4]
    seen.count,seen.accepted,seen.fighting,seen.hurt=count,tell[2]+tell[3]+tell[4],tell[3]+tell[4],tell[4]
    seen.most=math.max(seen.most or 0,seen.fighting)
    if active and not City.riotSince then City.riotSince=now elseif not active then City.riotSince=nil; seen.most=0 end
    if active and now>=(City.riotSay or 0) then
        City.riotSay=now+10
        g.log("Night Fever VI 1.29.0 | riot check | "..table.concat(City.riotLines()," | "))
    end
    if not active or now<City.nextRiot then return end
    City.nextRiot=now+1
    local free,why={},{far=0,busy=0,off=0,law=0}
    for h,r in pairs(crowd) do
        if h==g.player() or City.riot[h] or g.cases()[h] or g.exposed()[h] then continue end
        if dist2(g.origin(),r.pos)>68^2 then why.far+=1; continue end
        if (City.incursion and City.incursion.h==h) or (City.caller and City.caller.h==h) or g.feedingOn()[h]
        or (City.street[h] and (City.street[h].kind~="civilian" or City.street[h].joined)) then why.busy+=1; continue end
        if City.units[h] or g.patrols()[h] then why.law+=1; continue end
        if r.wet or not exists(h) or not ambient(h,r.id) or not walking(h) then why.off+=1; continue end
        if call("PED::_IS_PED_A_COP","h->b",h) or (call("WEAPON::IS_PED_ARMED","h,i32->b",h,7) and City.riotArmed[h]~=r.id) then why.law+=1; continue end
        table.insert(free,{h=h,r=r})
        if #free>=60 then break end
    end
    seen.free,seen.why=#free,why
    local room=level*14+4-count
    if room<=0 then return end
    -- The closest pairs start first.
    local list,taken={},{}
    for i=1,#free do for k=i+1,#free do
        local a,b=free[i].r.pos,free[k].r.pos
        if math.abs(a.z-b.z)<2.5 and dist2(a,b)<=24^2 then table.insert(list,{a=free[i],b=free[k],d=dist2(a,b)}) end
    end end
    table.sort(list,function(x,y) return x.d<y.d end)
    local started=0
    for _,p in ipairs(list) do
        local a,b=p.a,p.b
        if taken[a.h] or taken[b.h] then continue end
        taken[a.h],taken[b.h]=true,true
        for _,f in ipairs({{a,b},{b,a}}) do
            local me,foe=f[1],f[2]
            g.witnesses()[me.h]=nil
            if City.march then City.march[me.h]=nil end
            local r={id=me.r.id,other=foe.h,otherId=foe.r.id,untilTime=now+45,health=health(me.h),told=now}
            City.riot[me.h]=r
            attack(me.h,r,now)
        end
        started+=1
        if started>=(if count<16 then 6 else 2) or started*2>=room then break end
    end
    -- Anyone left without a partner joins the nearest fight.
    local joined=0
    for _,f in ipairs(free) do
        if joined>=3 or started*2+joined>=room then break end
        if taken[f.h] then continue end
        local foe,best=nil,20^2
        for h,r in pairs(City.riot) do
            local c=crowd[h]
            local d=if c and h~=f.h then dist2(f.r.pos,c.pos) else 1e9
            if d<best then foe,best=h,d end
        end
        if not foe then continue end
        g.witnesses()[f.h]=nil
        if City.march then City.march[f.h]=nil end
        local r={id=f.r.id,other=foe,otherId=City.riot[foe].id,untilTime=now+45,health=health(f.h),told=now}
        City.riot[f.h]=r
        attack(f.h,r,now)
        joined+=1
    end
    City.nextRiot=now+(if count<16 then 1 else 4/level)
end
function City.riotLines()
    local s=City.riotSeen or {}
    local told,ok_,fight,hurt=s.count or 0,s.accepted or 0,s.fighting or 0,s.hurt or 0
    local out={}
    local age=g.clock()-(City.riotSince or g.clock())
    table.insert(out,if fight>=4 then "WORKING: people are fighting" elseif fight>0 then "STARTING: the first people are fighting"
        elseif (s.most or 0)>0 then "between fights, more coming"
        elseif (s.free or 0)<2 and told==0 then (if age<12 then "Looking for people..." else "STEP 1 FAILED: nobody near is free")
        elseif told==0 then "STEP 1 FAILED: people are too far apart"
        elseif ok_==0 then (if age<12 then "Told to fight, waiting for the game" else "STEP 2 FAILED: the game ignores the order")
        elseif age<12 then "The game accepted the fight, closing in" else "STEP 3 FAILED: accepted, nobody swings")
    table.insert(out,string.format("Told to fight %d   Accepted %d   Fighting %d   Hurt %d   Using %s",told,ok_,fight,hurt,WAYS[City.riotWay]))
    local w=s.why
    if w then table.insert(out,string.format("Free people %d   Too far %d   Busy %d   Seated or down %d   Police or armed %d",s.free or 0,w.far,w.busy,w.off,w.law)) end
    return out
end
function City.riotPanel()
    if not City.riotTest then return nil end
    if not City.riotSince then return "RIOT TEST    /  starting" end
    return "RIOT TEST  /  "..City.riotLines()[1]
end
function City.riotPanelMore()
    if not City.riotTest or not City.riotSince then return nil end
    return (string.gsub(City.riotLines()[2],"   Using .*$",""))
end
end
return M
