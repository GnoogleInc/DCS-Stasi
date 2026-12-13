-- Data-only transport. Record position is the stable AS serial number.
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
    local key,session,seconds,rows,flight,hash=packet:match("^(%x+);(%x+);(%d+);([^;]+);([^;]+);(%x+)$")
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
    if flight~="none" then
        local id,kind=flight:match("^(%x+):([%w%-]+)$")
        if not id or #id~=32 or not supplierTypes[kind] then return "invalid" end
        debugQueue[1]={id=id,kind=kind,action="supplier",quantity=1}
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
    local data=table.concat(rows,"|")..";"..table.concat(results,"|")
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
