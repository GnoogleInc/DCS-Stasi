-- DCS game route profiles. These are gameplay presets, not aircraft doctrine.
-- All flight levels use BARO (MSL) and all speeds use DCS m/s.
enemyAir.waypointPresets={
    cap={level=5000,transit=165,station=140,landing=90,clearance=1500},
    qrf={level=5000,transit=180,station=140,landing=90,clearance=1500},
    strike={level=2200,transit=150,station=145,landing=90,clearance=1500},
    bomber={level=6500,transit=180,station=175,landing=90,clearance=1500},
    awacs={level=5000,transit=165,station=165,landing=90,clearance=1500},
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
function enemyAir.planWaypoints(info,role,urgency,origin,target,home,slowReturn,legs)
    local preset=enemyAir.waypointPresets[role]
    if not preset or not info or not origin or not target or not home then return nil end
    for _,p in ipairs({origin,target,home}) do
        if not finite(p.x) or not finite(p.z) then return nil end
    end
    local outbound,back
    if legs then
        outbound=-math.huge;back=-math.huge
        for i=2,#legs do
            local height=enemyAir.routeTerrain(legs[i-1],legs[i])
            if not height then return nil end
            outbound=math.max(outbound,height)
        end
        back=outbound
    else
        outbound,back=enemyAir.routeTerrain(origin,target),enemyAir.routeTerrain(target,home)
    end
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
-- Generic bounded game-map obstacle router. All exclusions are fictional
-- scenario geometry, not actual weapon envelopes. Nodes are abstract map
-- corners; the same function works for any circular game obstacle.
function enemyAir.gameSegmentClear(a,b,obstacles,allowExit)
    local dx,dz=b.x-a.x,b.z-a.z
    local norm=dx*dx+dz*dz
    for _,o in ipairs(obstacles) do
        local ax,az=a.x-o.x,a.z-o.z
        local bx,bz=b.x-o.x,b.z-o.z
        local radius2=o.radius*o.radius
        if allowExit and ax*ax+az*az<radius2 then
            if bx*bx+bz*bz<radius2 or ax*dx+az*dz<0 then return false end
        else
            local t=norm>0 and math.max(0,math.min(1,-(ax*dx+az*dz)/norm)) or 0
            local x,z=ax+t*dx,az+t*dz
            if x*x+z*z<radius2 then return false end
        end
    end
    return true
end
function enemyAir.gameDetour(a,b,obstacles)
    if enemyAir.gameSegmentClear(a,b,obstacles,true) then
        for _,o in ipairs(obstacles) do if distance(a,o)<o.radius^2 then return {a,b},true end end
        return {a,b},false
    end
    local nodes={a,b}
    for _,o in ipairs(obstacles) do
        if distance(b,o)<o.radius^2 then return nil end
        local offset=o.radius*1.25
        for _,dx in ipairs({-offset,offset}) do
            for _,dz in ipairs({-offset,offset}) do nodes[#nodes+1]={x=o.x+dx,z=o.z+dz} end
        end
    end
    local cost,prev,done={[1]=0},{},{}
    for _=1,#nodes do
        local best
        for i=1,#nodes do if not done[i] and cost[i] and (not best or cost[i]<cost[best]) then best=i end end
        if not best or best==2 then break end
        done[best]=true
        for i=2,#nodes do
            if not done[i] and i~=best and enemyAir.gameSegmentClear(nodes[best],nodes[i],obstacles,best==1) then
                local nextCost=cost[best]+math.sqrt(distance(nodes[best],nodes[i]))
                if not cost[i] or nextCost<cost[i] then cost[i]=nextCost;prev[i]=best end
            end
        end
    end
    if not cost[2] then return nil end
    local result,i={},2
    while i do table.insert(result,1,nodes[i]);i=prev[i] end
    return result,true
end
function enemyAir.gameDiversionRoute(p,target,home,baseId,info,oldPlan,tasks,obstacles,wasDiverted)
    local outbound,changed=enemyAir.gameDetour(p,target,obstacles)
    local inbound,backChanged=enemyAir.gameDetour(target,home,obstacles)
    if not outbound or not inbound then return nil,"blocked" end
    if not changed and not backChanged and not wasDiverted then return nil,"clear" end
    local legs={}
    for _,v in ipairs(outbound) do legs[#legs+1]=v end
    for i=2,#inbound do legs[#legs+1]=inbound[i] end
    local plan=enemyAir.planWaypoints(info,oldPlan.role,oldPlan.urgency,p,target,home,false,legs)
    if not plan then return nil,"blocked" end
    -- Clone the original work task, only update its existing orbit altitude.
    local function copy(t)
        if type(t)~="table" then return t end
        local dst={}
        for k,v in pairs(t) do dst[k]=copy(v) end
        if dst.id=="Orbit" and dst.params then dst.params.altitude=plan.altitude;dst.params.speed=plan.station end
        return dst
    end
    local route={enemyAir.routePoint(p,p.y,plan.speed,tasks.start)}
    for i=2,#outbound-1 do route[#route+1]=enemyAir.routePoint(outbound[i],plan.altitude,plan.speed,tasks.start) end
    local workSpeed=(plan.role=="cap" or plan.role=="qrf") and plan.speed or plan.station
    route[#route+1]=enemyAir.routePoint(target,plan.altitude,workSpeed,copy(tasks.work))
    for i=2,#inbound-1 do route[#route+1]=enemyAir.routePoint(inbound[i],plan.altitude,plan.returnSpeed,tasks.finish) end
    route[#route+1]={type="Land",action="Landing",airdromeId=baseId,x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=plan.landing,task=tasks.finish}
    return route,plan
end
function enemyAir.gameReturnDiversion(p,home,baseId,info,slow,hold,obstacles)
    local path=enemyAir.gameDetour(p,home,obstacles)
    if not path then return nil end
    local plan=enemyAir.planWaypoints(info,"returning","routine",p,home,home,slow,path)
    if not plan then return nil end
    local route={enemyAir.routePoint(p,p.y,plan.speed,hold)}
    for i=2,#path-1 do route[#route+1]=enemyAir.routePoint(path[i],plan.altitude,plan.speed,hold) end
    route[#route+1]={type="Land",action="Landing",airdromeId=baseId,x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=plan.landing,task=hold}
    return route,plan
end
function enemyAir.logWaypointPlan(id,plan)
    log("red waypoint plan "..debugSession.." "..id.." "..plan.role.." "..plan.urgency.." "..math.floor(plan.altitude).." "..math.floor(plan.speed).." "..math.floor(plan.station))
end
