-- One inert display on normal mission startup, separate from the player slot.
-- Legacy parking policy: terminal compatibility, reservation, pre/post clearance.
local attempted=false
local displayName="STASI-03a-INERT"
local function report(msg)
    env.info("[STASI-03a] "..msg)
    trigger.action.outText("Stasi 03a | "..msg,12)
end
local function rows()
    local b=Airbase.getByName("Rayak")
    assert(b and b:getID()==32 and b:getCoalition()==coalition.side.BLUE,"Rayak unavailable")
    local out={}
    for _,s in pairs(b:getParking(true) or {}) do
        local p=s.vTerminalPos
        if p and type(s.Term_Index)=="number" then
            out[#out+1]={id=s.Term_Index,kind=s.Term_Type,x=p.x,y=p.y,z=p.z,free=s.TO_AC~=1 and s.TO_AC~=true}
        end
    end
    return out
end
local function clear(s,rad,ignore)
    local free=true
    local p={x=s.x,y=s.y,z=s.z}
    local cats=Object.Category
    local vol={id=world.VolumeType.SPHERE,params={point=p,radius=rad+65}}
    world.searchObjects({cats.UNIT,cats.STATIC,cats.CARGO,cats.SCENERY},vol,function(o)
        if ignore and o:getName()==ignore then return true end
        local q=o:getPoint()
        local box=o:getDesc().box
        -- Unknown bounding box: conservative legacy fallback.
        local r=18
        if box and box.min and box.max then
            r=math.max(3,math.sqrt(math.max(math.abs(box.min.x),math.abs(box.max.x))^2+
                math.max(math.abs(box.min.z),math.abs(box.max.z))^2))
        end
        if not q or (math.abs(p.y-q.y)<32 and not Parking.separated({x=p.x,z=p.z,rad=rad},{x=q.x,z=q.z,rad=r})) then
            free=false;return false
        end
        return true
    end)
    return free
end
local function test()
    if attempted then report("one attempt per mission; restart to repeat");return end
    attempted=true
    local ok,err=pcall(function()
        local blocks={{x=-130183.76,z=4225.82,rad=20}}
        local plan,why=Parking.plan(rows(),blocks,clear)
        if not plan then report("SKIP "..why);return end
        local s=plan.display
        report("candidate "..s.id.." reserved delivery "..plan.large.id..","..plan.small.id)
        -- Fresh native stand query and clearance immediately before the only mutation.
        local found=false
        for _,v in ipairs(rows()) do
            if v.id==s.id and v.free and v.kind==s.kind and v.x==s.x and v.z==s.z then found=true end
        end
        if not found or not clear(s,12) then report("SKIP stand changed");return end
        if StaticObject.getByName(displayName) then report("SKIP display name already exists");return end
        report("BEFORE addStaticObject")
        local object=coalition.addStaticObject(country.id.CJTF_BLUE,{
            name=displayName,type="Su-25T",category="Planes",x=s.x,y=s.z,heading=0,dead=false})
        if not object then report("FAIL no static returned");return end
        report("AFTER addStaticObject; checking next tick")
        timer.scheduleFunction(function()
            local good,why2=pcall(function()
                local u=StaticObject.getByName(displayName)
                if not u or not u:isExist() then report("FAIL missing display");return end
                local p=u:getPoint()
                if (p.x-s.x)^2+(p.z-s.z)^2>16 or not clear(s,12,displayName) then
                    report("FAIL post-spawn clearance; end diagnostic, no automatic cleanup");return
                end
                report("PASS inert display and clearance")
            end)
            if not good then report("FAIL postcheck "..tostring(why2)) end
        end,{},timer.getTime()+2)
    end)
    if not ok then report("FAIL "..tostring(err)) end
end
timer.scheduleFunction(function() test() end,{},timer.getTime()+10)
report("ready; one automatic parking attempt in 10 simulation seconds")
