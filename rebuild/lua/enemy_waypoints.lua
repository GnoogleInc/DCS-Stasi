-- DCS game route profiles. These are gameplay presets, not aircraft doctrine.
-- All flight levels use BARO (MSL) and all speeds use DCS m/s.
enemyAir.waypointPresets={
    cap={level=5000,transit=165,station=140,landing=90,clearance=1500},
    qrf={level=5000,transit=180,station=140,landing=90,clearance=1500},
    strike={level=2200,transit=150,station=145,landing=90,clearance=1500},
    bomber={level=6500,transit=180,station=175,landing=90,clearance=1500},
    recon={level=4500,transit=55,station=55,landing=35,clearance=1500},
    delivery={level=1200,transit=55,station=55,landing=30,clearance=500},
    returning={level=3000,transit=130,station=130,landing=90,clearance=1000},
}
function enemyAir.routeUrgency(qrf,now)
    if not qrf then return "routine" end
    local age=campaignOffset+math.floor(now-started)-qrf.at
    return age>=0 and age<=180 and "priority" or "routine"
end
function enemyAir.waypointSpeed(info,wanted,fallback)
    local d=info.desc or {}
    local min,max=tonumber(d.speedMin),tonumber(d.speedMax)
    local validMin=finite(min) and min>0
    local validMax=finite(max) and max>0
    if not validMax then wanted=fallback end
    local lo=validMin and min*1.15 or 1
    if info.mode=="large" then lo=math.max(lo,160) end
    local hi=validMax and max*0.85 or math.huge
    if hi<lo then return nil end
    return math.max(lo,math.min(hi,wanted))
end
-- A bounded centreline terrain query; never a tactical path search. Choose a
-- conservative common altitude across both legs, including routine return.
function enemyAir.routeTerrain(a,b)
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    local n=math.max(2,math.min(128,math.ceil(length/2500)))
    local highest=-math.huge
    for i=0,n do
        local t=i/n
        local ok,h=pcall(land.getHeight,{x=a.x+dx*t,y=a.z+dz*t})
        if not ok or not finite(h) then return nil end
        highest=math.max(highest,h)
    end
    return highest
end
function enemyAir.planWaypoints(info,role,urgency,origin,target,home,slowReturn)
    local preset=enemyAir.waypointPresets[role]
    if not preset or not info or not origin or not target or not home then return nil end
    for _,p in ipairs({origin,target,home}) do
        if not finite(p.x) or not finite(p.z) then return nil end
    end
    local outbound,back=enemyAir.routeTerrain(origin,target),enemyAir.routeTerrain(target,home)
    if not outbound or not back then return nil end
    local slow=role=="recon" or role=="delivery" or info.mode=="helicopter" or slowReturn
    local fallback=slow and 55 or 130
    local preferred=urgency=="priority" and role=="qrf" and preset.transit+30 or preset.transit
    if slow and role=="returning" then preferred=55 end
    local cruise=enemyAir.waypointSpeed(info,preferred,fallback)
    local station=enemyAir.waypointSpeed(info,slow and 55 or preset.station,fallback)
    local returning=enemyAir.waypointSpeed(info,fallback,fallback)
    if not cruise or not station or not returning then return nil end
    local level,clearance=preset.level,preset.clearance
    if info.mode=="helicopter" and role=="returning" then level,clearance=1200,500 end
    local altitude=math.max(level,outbound+clearance,back+clearance)
    if finite(origin.y) then altitude=math.max(altitude,origin.y) end
    local ceiling=tonumber((info.desc or {}).Hmax)
    if finite(ceiling) and ceiling>0 then
        if altitude>ceiling then return nil end
    end
    return {role=role,urgency=urgency,altitude=altitude,speed=cruise,station=station,returnSpeed=returning,
        landing=info.mode=="helicopter" and 30 or slowReturn and 35 or preset.landing}
end
function enemyAir.routePoint(p,alt,speed,task)
    return {type="Turning Point",action="Turning Point",x=p.x,y=p.z,alt=alt,alt_type="BARO",
        speed=speed,speed_locked=true,ETA_locked=false,task=task}
end
function enemyAir.routeMiddle(a,b)
    local dx,dz=b.x-a.x,b.z-a.z
    if dx*dx+dz*dz<16000^2 then return nil end
    return {x=(a.x+b.x)/2,z=(a.z+b.z)/2}
end
-- Keep all existing DCS tasks on their original semantic waypoints. Native
-- takeoff and landing are left unlocked and are always performed by DCS.
function enemyAir.sortieRoute(departure,target,home,baseId,plan,start,work,finish)
    local route={departure}
    local mid=enemyAir.routeMiddle({x=departure.x,z=departure.y},target)
    if mid then route[#route+1]=enemyAir.routePoint(mid,plan.altitude,plan.speed,start) end
    local speed=(plan.role=="cap" or plan.role=="qrf") and plan.speed or plan.station
    route[#route+1]=enemyAir.routePoint(target,plan.altitude,speed,work)
    mid=enemyAir.routeMiddle(target,home)
    if mid then route[#route+1]=enemyAir.routePoint(mid,plan.altitude,plan.returnSpeed,finish) end
    route[#route+1]={type="Land",action="Landing",airdromeId=baseId,x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=plan.landing,task=finish}
    return route
end
function enemyAir.returnRoute(p,home,baseId,plan,hold)
    local route={enemyAir.routePoint(p,p.y,plan.speed,hold)}
    local mid={x=(p.x+home.x)/2,z=(p.z+home.z)/2}
    if (p.x-home.x)^2+(p.z-home.z)^2>1000^2 then
        route[#route+1]=enemyAir.routePoint(mid,plan.altitude,plan.speed,hold)
    end
    route[#route+1]={type="Land",action="Landing",airdromeId=baseId,x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=plan.landing,task=hold}
    return route
end
function enemyAir.logWaypointPlan(id,plan)
    log("red waypoint plan "..debugSession.." "..id.." "..plan.role.." "..plan.urgency.." "..math.floor(plan.altitude).." "..math.floor(plan.speed).." "..math.floor(plan.station))
end
