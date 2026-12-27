-- Single helicopter ferry. Native DCS owns the final landing and taxi.
function supplierOptions.startHelicopter(b,q,now,info)
    local slot=supplierSlot()
    local origin,why=supplierOptions.offshoreOrigin(b,slot)
    if not origin then return false,why end
    local bp=b:getPoint()
    local dx,dz=bp.x-origin.x,bp.z-origin.z
    local length=math.sqrt(dx*dx+dz*dz)
    if not finite(length) or length<1000 then return false,"helicopter route unavailable" end
    local peak=bp.y
    local n=math.ceil(length/1000)
    for i=0,n do
        local t=i/n
        local h=land.getHeight({x=origin.x+dx*t,y=origin.z+dz*t})
        if not finite(h) then return false,"helicopter terrain unavailable" end
        peak=math.max(peak,h)
    end
    local altitude=peak+600
    local speed=math.min(65,supplierOptions.transitSpeed(info)*0.8)
    local heading=math.atan2(dz,dx)
    local start={x=origin.x,y=altitude,z=origin.z}
    local first=flightPoint(start);first.speed=speed;first.speed_locked=true
    for i,cmd in ipairs({"SetImmortal","SetInvisible","SetUnlimitedFuel"}) do
        first.task.params.tasks[i]={enabled=true,auto=false,id="WrappedAction",number=i,params={action={id=cmd,params={value=true}}}}
    end
    local stop=flightPoint(bp);stop.type="Land";stop.action="Landing";stop.airdromeId=b:getID();stop.speed=25
    stop.speed_locked=false;stop.ETA_locked=false
    debugFlightSerial=debugFlightSerial+1
    local unitName=string.format("Stasi Ferry %03d",debugFlightSerial)
    local name=unitName.." Flight"
    local skins=supplierOptions.liveries[q.kind:lower()]
    local data={name=name,task="Transport",route={points={first,stop}},units={{name=unitName,type=q.kind,
        livery_id=skins and #skins>0 and skins[(debugFlightSerial-1)%#skins+1] or nil,
        x=start.x,y=start.z,alt=start.y,speed=speed,heading=heading,skill="Excellent",
        payload={pylons={},fuel=tonumber(info.desc.fuelMassMax) or 1000,flare=0,chaff=0,gun=0}}}}
    local f={id=q.id,kind=q.kind,aircraft=true,airStart=true,helicopter=true,name=name,unitName=unitName,
        started=now,deadline=now+math.ceil(length/speed*2)+2700,state="spawning",slot=slot,maxSpeed=0,goArounds=0}
    q.dispatchedOrders={q};debugFlights[name]=f
    flightReport(f,"spawning")
    local ok,g=Fleet.aircraft.spawn(country.id.CJTF_BLUE,Group.Category.HELICOPTER,data)
    if not ok or not g then
        flightReport(f,"uncertain_spawn")
        return false,"native helicopter spawn uncertain"
    end
    flightReport(f,"inbound")
    return true,"helicopter dispatched; verified landing handoff required"
end

