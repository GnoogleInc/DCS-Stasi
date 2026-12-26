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
-- Sample each candidate leg in map coordinates.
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
-- Snapshot only the current campaign's observed map exclusions. Stable ordering
-- keeps equal-cost alternatives independent of Lua table iteration order.
function enemyAir.routeZones(now,assignment)
    local zones={}
    if now then
        for id,o in pairs(enemyAir.gameZones or {}) do
            if now>=o.at and now-o.at<300 and not enemyAir.gameZonePermitted(assignment or {},id,o) then
                zones[#zones+1]=o
            end
        end
    end
    table.sort(zones,function(a,b)
        if a.x~=b.x then return a.x<b.x end
        if a.z~=b.z then return a.z<b.z end
        return a.radius<b.radius
    end)
    return zones
end

function enemyAir.routeMargin(a,b,zones)
    -- Prefer open space around reported game zones when the extra distance is small.
    local dx,dz=b.x-a.x,b.z-a.z
    local norm=dx*dx+dz*dz
    local penalty=0
    for _,o in ipairs(zones) do
        local x,z=o.x-a.x,o.z-a.z
        local t=norm>0 and math.min(1,math.max(0,(x*dx+z*dz)/norm)) or 0
        local gap=math.sqrt((x-dx*t)^2+(z-dz*t)^2)-o.radius
        penalty=penalty+math.max(0,o.radius-math.max(0,gap))
    end
    return penalty
end
function enemyAir.routeCorridor(a,b,zones,level,clearance,ceiling,priority)
    local path,changed=enemyAir.gameDetour(a,b,zones)
    if not path then return nil end
    local function evaluate(points)
        local highest,length,margin=-math.huge,0,0
        for i=2,#points do
            local p,q=points[i-1],points[i]
            local h=enemyAir.routeTerrain(p,q)
            if not h then return nil end
            highest=math.max(highest,h+clearance)
            length=length+math.sqrt(distance(p,q))
            margin=math.max(margin,enemyAir.routeMargin(p,q,zones))
        end
        if highest>ceiling then return nil end
        local climb=math.max(0,highest-level)
        return {points=points,length=length,peak=highest,margin=margin,
            score=length+margin*(priority and 0.4 or 2)+climb*(priority and 2 or 7)+(#points-2)*350}
    end
    local best=evaluate(path)
    local d=math.sqrt(distance(a,b))
    if d>=8000 and (not best or best.margin>0 or best.peak>level+250) then
        local width=math.min(18000,d*0.22)
        for _,side in ipairs({-1,1}) do
            local m={x=(a.x+b.x)/2+side*width*(b.z-a.z)/d,z=(a.z+b.z)/2-side*width*(b.x-a.x)/d}
            if enemyAir.gameSegmentClear(a,m,zones,true) and enemyAir.gameSegmentClear(m,b,zones,false) then
                local candidate=evaluate({a,m,b})
                if candidate and (not best or candidate.score<best.score) then best=candidate;changed=true end
            end
        end
    end
    if best then best.detour=changed end
    return best
end

-- Add cruise and arrival gates on long straight sections. Carry the higher
-- terrain floor of both adjoining sections at each internal turning point.
function enemyAir.routeProfile(corridor,level,clearance,slow,arrival)
    local points=corridor.points
    local gates={{p=points[1],alt=0}}
    local spacing=slow and 12000 or 30000
    for i=2,#points do
        local a,b=points[i-1],points[i]
        local d=math.sqrt(distance(a,b))
        local n=math.min(6,math.max(1,math.ceil(d/spacing)))
        if d>=spacing*0.6 then n=math.max(n,2) end
        for j=1,n do
            local p=j==n and b or {x=a.x+(b.x-a.x)*j/n,z=a.z+(b.z-a.z)*j/n}
            local prev=gates[#gates]
            local h=enemyAir.routeTerrain(prev.p,p)
            if not h then return nil end
            local floor=h+clearance
            prev.alt=math.max(prev.alt,floor)
            gates[#gates+1]={p=p,alt=floor,corner=j==n and i<#points}
        end
    end
    local travelled=0
    for i=2,#gates do
        local g=gates[i]
        travelled=travelled+math.sqrt(distance(gates[i-1].p,g.p))
        local desired=level
        if i<#gates and finite(points[1].y) then
            desired=math.min(level,points[1].y+travelled*(slow and 0.08 or 0.12))
        end
        if arrival then
            local remaining=math.sqrt(distance(g.p,points[#points]))
            desired=math.min(desired,(points[#points].y or 0)+remaining*0.065)
        end
        g.alt=math.max(desired,g.alt)
    end
    -- Spread large altitude changes over adjacent waypoints where possible.
    for i=#gates-1,2,-1 do
        local g,nextGate=gates[i],gates[i+1]
        g.alt=math.max(g.alt,nextGate.alt-math.sqrt(distance(g.p,nextGate.p))*0.09)
    end
    if #gates>2 and finite(points[1].y) then
        gates[2].alt=math.max(gates[2].alt,points[1].y-math.sqrt(distance(points[1],gates[2].p))*0.07)
    end
    for i=3,#gates do
        local g,prev=gates[i],gates[i-1]
        g.alt=math.max(g.alt,prev.alt-math.sqrt(distance(g.p,prev.p))*0.07)
    end
    return gates
end

function enemyAir.planWaypoints(info,role,urgency,origin,target,home,slowReturn,options)
    local preset=enemyAir.waypointPresets[role]
    if not preset or not info or not origin or not target or not home then return nil end
    for _,p in ipairs({origin,target,home}) do
        if not finite(p.x) or not finite(p.z) then return nil end
    end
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
    options=options or {}
    local ceiling=tonumber((info.desc or {}).Hmax)
    if not finite(ceiling) or ceiling<=0 then ceiling=math.huge end
    if level>ceiling then level=ceiling end
    local zones=options.obstacles or enemyAir.routeZones(options.now,options.assignment)
    local recovery=role=="returning"
    local outbound=enemyAir.routeCorridor(origin,target,zones,level,clearance,ceiling,urgency=="priority")
    if not outbound then return nil end
    local out=enemyAir.routeProfile(outbound,level,clearance,slow,recovery)
    if not out then return nil end
    local altitude=recovery and out[math.max(2,#out-1)].alt or out[#out].alt
    local back,inbound
    if not recovery then
        inbound=enemyAir.routeCorridor(target,home,zones,level,clearance,ceiling,false)
        if not inbound then return nil end
        back=enemyAir.routeProfile(inbound,level,clearance,slow,true)
        if not back then return nil end
        altitude=math.max(altitude,back[1].alt)
        out[#out].alt=altitude
    end
    for _,list in ipairs({out,back}) do
        for _,g in ipairs(list) do if g.alt>ceiling then return nil end end
    end
    local length=outbound.length+(inbound and inbound.length or 0)
    local detour=outbound.detour or (inbound and inbound.detour) or false
    local approach=enemyAir.waypointSpeed(info,slow and 45 or 115,fallback)
    return {role=role,urgency=urgency,out=out,back=back,length=length,detour=detour,approach=approach,
        pointCount=#out+(back and #back-1 or 0),altitude=altitude,speed=cruise,station=station,returnSpeed=returning,
        landing=info.mode=="helicopter" and 30 or slowReturn and 35 or preset.landing}
end
function enemyAir.routePoint(p,alt,speed,task)
    return {type="Turning Point",action="Turning Point",x=p.x,y=p.z,alt=alt,alt_type="BARO",
        speed=speed,speed_locked=true,ETA_locked=false,task=task}
end
function enemyAir.appendGates(route,gates,speed,task,approach,turnSpeed)
    for i=2,#gates-1 do
        local g=gates[i]
        local wanted=i==#gates-1 and approach or speed
        if g.corner and turnSpeed then wanted=math.min(wanted,turnSpeed) end
        route[#route+1]=enemyAir.routePoint(g.p,g.alt,wanted,task)
    end
end
function enemyAir.appendLanding(route,home,baseId,plan,task)
    route[#route+1]={type="Land",action="Landing",airdromeId=baseId,x=home.x,y=home.z,alt=home.y,alt_type="BARO",speed=plan.landing,task=task}
    return route
end
function enemyAir.sortieRoute(departure,target,home,baseId,plan,start,work,finish)
    local route={departure}
    enemyAir.appendGates(route,plan.out,plan.speed,start,nil,plan.station)
    local speed=(plan.role=="cap" or plan.role=="qrf") and plan.speed or plan.station
    plan.workIndex=#route+1
    route[plan.workIndex]=enemyAir.routePoint(target,plan.altitude,speed,work)
    enemyAir.appendGates(route,plan.back,plan.returnSpeed,finish,plan.approach)
    return enemyAir.appendLanding(route,home,baseId,plan,finish)
end
function enemyAir.returnRoute(p,home,baseId,plan,hold)
    local route={enemyAir.routePoint(p,p.y,plan.speed,hold)}
    enemyAir.appendGates(route,plan.out,plan.speed,hold,plan.approach)
    return enemyAir.appendLanding(route,home,baseId,plan,hold)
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
        for k=0,7 do
            local angle=k*math.pi/4
            local node={x=o.x+math.cos(angle)*o.radius*1.14,z=o.z+math.sin(angle)*o.radius*1.14}
            if enemyAir.gameSegmentClear(node,node,obstacles,false) then nodes[#nodes+1]=node end
        end
    end
    local cost,prev,done,estimate={[1]=0},{},{},{[1]=0}
    for _=1,#nodes do
        local best
        for i=1,#nodes do if not done[i] and cost[i] and (not best or estimate[i]<estimate[best]) then best=i end end
        if not best or best==2 then break end
        done[best]=true
        for i=2,#nodes do
            if not done[i] and i~=best and enemyAir.gameSegmentClear(nodes[best],nodes[i],obstacles,best==1) then
                local nextCost=cost[best]+math.sqrt(distance(nodes[best],nodes[i]))
                if not cost[i] or nextCost<cost[i] then cost[i]=nextCost;prev[i]=best;estimate[i]=nextCost+math.sqrt(distance(nodes[i],b)) end
            end
        end
    end
    if not cost[2] then return nil end
    local result,i={},2
    while i do table.insert(result,1,nodes[i]);i=prev[i] end
    return result,true
end
function enemyAir.gameDiversionRoute(p,target,home,baseId,info,oldPlan,tasks,obstacles,wasDiverted)
    local plan=enemyAir.planWaypoints(info,oldPlan.role,oldPlan.urgency,p,target,home,false,{obstacles=obstacles})
    if not plan then return nil,"blocked" end
    if not plan.detour and not wasDiverted then return nil,"clear" end
    -- Clone the original work task, only update its existing orbit altitude.
    local function copy(t)
        if type(t)~="table" then return t end
        local dst={}
        for k,v in pairs(t) do dst[k]=copy(v) end
        if dst.id=="Orbit" and dst.params then dst.params.altitude=plan.altitude;dst.params.speed=plan.station end
        return dst
    end
    local departure=enemyAir.routePoint(p,p.y,plan.speed,tasks.start)
    return enemyAir.sortieRoute(departure,target,home,baseId,plan,tasks.start,copy(tasks.work),tasks.finish),plan
end
function enemyAir.gameReturnDiversion(p,home,baseId,info,slow,hold,obstacles)
    local plan=enemyAir.planWaypoints(info,"returning","routine",p,home,home,slow,{obstacles=obstacles})
    if not plan then return nil end
    return enemyAir.returnRoute(p,home,baseId,plan,hold),plan
end
function enemyAir.logWaypointPlan(id,plan)
    log("Red route "..id.." length_m="..math.floor(plan.length).." detour="..tostring(plan.detour).." points="..plan.pointCount)
    log("red waypoint plan "..debugSession.." "..id.." "..plan.role.." "..plan.urgency.." "..math.floor(plan.altitude).." "..math.floor(plan.speed).." "..math.floor(plan.station))
end
