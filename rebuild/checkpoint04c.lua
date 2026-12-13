-- Data-only transport. Record position is the stable AS serial number.
local worldStamp="template"
local function captureWorld()
    local stands,flight,weather={}, "", ""
    local used={}
    for i,r in ipairs(fleet.records) do
        local stand=r.display and r.display.phase=="visible" and r.display.stand.id or r.homeStand
        if r.state=="occupied" then stand=r.lastStand end
        if (r.state=="available" or r.state=="occupied") and stand and not used[stand] then
            used[stand]=true
            stands[#stands+1]=i..":"..stand
        end
    end
    for _,f in pairs(debugFlights) do
        if not f.finished and f.state=="inbound" and f.resumePoint then
            local p=f.resumePoint
            flight=string.format("%s:%.0f:%.0f:%.0f:%.0f",f.id,p.x,p.y,p.z,p.speed)
        end
    end
    local w=env.mission and env.mission.weather
    if w and w.wind and w.clouds and w.visibility and w.season then
        local a,b,c=w.wind.atGround or {},w.wind.at2000 or {},w.wind.at8000 or {}
        weather=table.concat({w.season.temperature or 29,w.qnh or 760,w.visibility.distance or 80000,w.groundTurbulence or 0,
            a.speed or 0,a.dir or 0,b.speed or 0,b.dir or 0,c.speed or 0,c.dir or 0,w.clouds.base or 2500,w.clouds.thickness or 200,w.clouds.density or 0},":")
    end
    return table.concat(stands,"|")..";"..flight..";"..weather
end
local ready=false
local boot=debugSession
local nextSave,sequenceNo=60,0

local savedStates={a="available",o="occupied",h="held",l="lost",r="removed"}
local function checksum(s)
    local a,b=1,0
    for i=1,#s do a=(a+s:byte(i))%65521;b=(b+a)%65521 end
    return string.format("%08x",b*65536+a)
end
function StasiDebug.restore(packet)
    if ready then return "loaded" end
    local key,session,seconds,rows,flight,stands,position,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);([^;]+);([^;]+);(%x+)$")
    if key~=boot or #session~=32 or checksum(packet:sub(1,-10))~=hash then return "invalid" end
    local restored=Fleet.new()
    if rows~="new" then
        restored={records={},types={},receipts={},next=0}
        for row in rows:gmatch("[^|]+") do
            local code,kind=row:match("^([aohlr]):([%w _/%-%.]+)$")
            if not code or #kind>80 or restored.next>=250 then return "invalid" end
            local r=add(restored,kind)
            -- DCS player slots cannot survive a server restart.
            r.state=code=="o" and "available" or savedStates[code]
        end
        if restored.next<1 then return "invalid" end
    end
    if stands~="none" then
        for item in stands:gmatch("[^|]+") do
            local index,stand=item:match("^(%d+):(%d+)$")
            local r=restored.records[tonumber(index)]
            if not r or r.state~="available" then return "invalid" end
            r.homeStand=tonumber(stand)
        end
    end
    if flight~="none" then
        local id,kind=flight:match("^(%x+):([%w%-]+)$")
        if not id or #id~=32 or not supplierTypes[kind] then return "invalid" end
        debugQueue[1]={id=id,kind=kind,action="supplier",quantity=1}
        if position~="none" then
            local token,x,y,z,speed=position:match("^(%x+):(%-?%d+):(%d+):(%-?%d+):(%d+)$")
            if token~=id then return "invalid" end
            debugQueue[1].resumePoint={x=tonumber(x),y=tonumber(y),z=tonumber(z),speed=tonumber(speed)}
        end
        debugSeen[id]=true
        outcomes[id]="restart"
    end
    fleet=restored
    debugSession=session
    campaignOffset=tonumber(seconds)
    started=timer.getTime()
    nextRamp=started+5
    ready=true
    log("restored "..session.." seconds="..seconds)
    return "loaded"
end
local requestId,lastRequest
function StasiDebug.saveNow(session,id)
    if ready and session==debugSession and #id==32 and id:match("^%x+$") and id~=lastRequest then
        requestId=id;lastRequest=id;checkpointRequested=true
    end
    return "requested"
end
local function checkpoint(now)
    local elapsed=math.floor(now-started)
    if elapsed<nextSave and not checkpointRequested then return end
    local rows,results={},{}
    for i,r in ipairs(fleet.records) do
        assert(r.id==string.format("AS-%03d",i),"serial mismatch")
        rows[i]=r.state:sub(1,1)..":"..r.kind
    end
    for id,state in pairs(outcomes) do results[#results+1]=id..":"..state end
    local data=table.concat(rows,"|")..";"..table.concat(results,"|")..";"..captureWorld()
    sequenceNo=sequenceNo+1
    local prefix="save "..debugSession.." "..sequenceNo.." "
    local n=math.ceil(#data/700)
    for i=1,n do log(prefix..i.." "..data:sub((i-1)*700+1,i*700).."!") end
    log(prefix.."end "..n.." "..(campaignOffset+elapsed).." "..checksum(data)..(requestId and " "..requestId or ""))
    requestId=nil
    if elapsed>=nextSave then nextSave=(math.floor(elapsed/60)+1)*60 end
    checkpointRequested=false
end
missionCommands.addCommandForCoalition(BLUE,"Stasi | Save campaign",nil,function()
    if ready then checkpointRequested=true end
end)
