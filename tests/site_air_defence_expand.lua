-- Exercise actual construction functions against a minimal native DCS mock.
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local source=f:read("*a");f:close()
local function section(a,b) local first=assert(source:find(a,1,true));local last=assert(source:find(b,first+#a,true));return source:sub(first,last-1) end
BLUE=2;country={id={CJTF_BLUE=1}};math.atan2=math.atan2 or math.atan
local units,groups={},{}
local failSpawn=false
local delayedDestroy=false
local delayedSpawn=false
local spawning=nil
local retiring=nil
Unit={Category={GROUND_UNIT=2},getByName=function(n)return units[n]end,getDescByName=function()return {category=2}end}
Group={getByName=function(n)return groups[n]end}
function point(p)return p and type(p.x)=="number" and type(p.z)=="number"end
function finite(n)return type(n)=="number"end
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function footprint()return 10 end
Fleet={ground={}}
function Fleet.ground.spawn(_,name,rows,p)
    if failSpawn then failSpawn=false;return false,nil end
    assert(not groups[name]);local g={name=name,members={}}
    function g:isExist()return groups[self.name]==self end
    function g:getName()return self.name end
    function g:getUnits()return self.members end
    function g:destroy()
        if delayedDestroy then retiring=self;return end
        for _,u in ipairs(self.members) do units[u.name]=nil end;groups[self.name]=nil
    end
    if delayedSpawn then spawning={name=name,group=g,units={}} else groups[name]=g end
    for _,row in ipairs(rows) do
        assert(not units[row.name]);local u={name=row.name,kind=row.type,x=row.x,z=row.y,angle=row.heading,ammo=4,life=100}
        function u:isExist()return units[self.name]==self end
        function u:getName()return self.name end
        function u:getTypeName()return self.kind end
        function u:getCoalition()return BLUE end
        function u:getLife()return self.life end
        function u:getLife0()return 100 end
        function u:getVelocity()return {x=0,y=0,z=0}end
        function u:getPoint()return {x=self.x,y=0,z=self.z}end
        function u:getPosition()return {x={x=math.cos(self.angle),z=math.sin(self.angle)}}end
        function u:getAmmo()return {{count=self.ammo,desc={typeName="game store"}}}end
        function u:getGroup()return g end
        if delayedSpawn then spawning.units[u.name]=u else units[u.name]=u end;g.members[#g.members+1]=u
    end
    return true,g
end
function Fleet.ground.verify(name,expected,side)
    local g=groups[name];if not g then return nil end
    local seen={};for _,u in ipairs(g.members) do if expected[u.name]~=u.kind then return nil end;seen[u.name]=true end
    for n in pairs(expected) do if not seen[n] then return nil end end;return g
end
ground={hq=5,radius=2000,limit=100,manual={a=true,b=true},records={},recipes={a={native="a",airDefence=true,points=2},b={native="b",airDefence=true,points=3}}}
function ground.name(i)return "Stasi Blue Ground "..i end
function ground.sitePosition(_,p)return p.x~=999 end
territoryCapture={byId={[5]={owner="blue",x=0,z=0,radius=2000}}}
garrison={inside=function(site,p)return distance(site,p)<=site.radius^2 end}
function ground.buildLimit()return ground.limit end
function ground.siteAvailable()return 100 end
local ack,detail
function debugAck(_,status,message)ack=status;detail=message end
assert(load(section('function ground.ammoSignature','function ground.observe()')))()
assert(load(section('function ground.manualDeploy','ground.fireOrders={}')))()
local base={getPoint=function()return {x=0,z=0}end}
local function deploy(recipe,x,z)
    return ground.manualDeploy(base,{site=0,request="test",items={{recipe=recipe,x=x,z=z,heading=90}}})
end
local function countGroups()local count=0;for _ in pairs(groups) do count=count+1 end;return count end
assert(deploy("a",10,20) and ack=="applied" and countGroups()==1)
assert(deploy("b",15,25) and ack=="applied" and countGroups()==1 and #ground.records==2)
local u1=units[ground.name(1).." 1"];local u2=units[ground.name(2).." 1"]
assert(u1:getGroup()==u2:getGroup() and u1.x==10 and u1.z==20 and u2.x==15 and u2.z==25)
assert(ground.records[1].manualGroup==1 and ground.records[2].manualGroup==2)
local group=u1:getGroup()
assert(deploy("a",999,30) and ack=="rejected" and #ground.records==2 and u1:getGroup()==group and group:isExist())
failSpawn=true
assert(deploy("a",40,30) and ack=="rejected" and #ground.records==2 and countGroups()==1 and not ground.blocked)
u1=units[ground.name(1).." 1"];u1.ammo=2
assert(deploy("a",40,30) and ack=="applied" and #ground.records==3 and countGroups()==2 and u1.ammo==2 and detail:find("until save/rehost",1,true))
print("Individual expansion, preflight, rollback, and expended-equipment fallback passed")


-- Interleaved purchase batches belong to the same saved zone, not the base.
ground.records={};units={};groups={};ground.recipes.c={native="c",points=1};ground.manual.c=true
local clock=0
local function settle()
    for i=1,120 do
        if not ground.pendingZone then return end
        clock=clock+1;ground.zoneMergePoll(clock,true)
    end
    error("Zone transaction never settled")
end
local function deployZone(zone,recipe,x,z)
    local ok=ground.manualDeploy(base,{site=0,deployZone=zone,request="test",items={{recipe=recipe,x=x,z=z,heading=90}}})
    settle()
    return ok
end
assert(deployZone(1,"a",10,20) and ack=="applied")
local name1=ground.zoneGroupName(5,1)
assert(deployZone(2,"a",100,200) and ack=="applied")
local group2=groups[ground.zoneGroupName(5,2)]
delayedDestroy=true
assert(ground.manualDeploy(base,{site=0,deployZone=1,request="test",items={{recipe="c",x=50,z=60,heading=90}}}))
assert(ack=="queued" and #ground.records==2 and ground.records[1].regrouping)
clock=clock+1;ground.zoneMergePoll(clock,true)
assert(retiring and groups[name1] and #ground.records==2)
clock=clock+1;ground.zoneMergePoll(clock,true)
assert(groups[name1] and #ground.records==2)
delayedDestroy=false;retiring:destroy();retiring=nil
delayedSpawn=true
clock=clock+2;ground.zoneMergePoll(clock,true)
assert(spawning and not groups[name1] and #ground.records==2 and ground.records[1].regrouping)
clock=clock+2;ground.zoneMergePoll(clock,true)
assert(ground.pendingZone and #ground.records==2)
delayedSpawn=false;groups[spawning.name]=spawning.group
for name,u in pairs(spawning.units) do units[name]=u end
spawning=nil
settle()
assert(ack=="applied")
assert(countGroups()==2 and #groups[name1]:getUnits()==2 and group2==groups[ground.zoneGroupName(5,2)])
assert(ground.records[1].zone==1 and ground.records[2].zone==2 and ground.records[3].zone==1)
assert(ground.records[3].manualGroup==3)
local stable=groups[name1]
units[ground.name(1).." 1"].ammo=2
assert(not deployZone(1,"b",40,40) and ack=="rejected" and #ground.records==3 and groups[name1]==stable and countGroups()==2)
units[ground.name(1).." 1"].ammo=4
failSpawn=true
assert(deployZone(1,"b",40,40) and ack=="rejected" and #ground.records==3 and countGroups()==2)
assert(load(section("function ground.restoreRecords","-- Paid neutral-site game charters")))()
for _,r in ipairs(ground.records) do r.spawned=false end
units={};groups={}
local restore=ground.restoreRecords(ground.records[1],{})
assert(#restore==2 and restore[1].id==1 and restore[2].id==3)
assert(ground.spawn(base,restore,true) and #groups[name1]:getUnits()==2)
print("Stable zone identity, delayed native removal and creation, rollback and rehost passed")
-- Native wire parser must understand the same independent batch and zone IDs.
ground.cost=function() return 0 end
assert(load(section("function ground.parse","function ground.say")))()
local parsed=assert(ground.parse("1:5:a:1:10:20:0:10000@1Z1|2:5:a:1:100:200:0:10000@2Z2|3:5:c:1:50:60:0:10000@3Z1",100))
assert(parsed[1].zone==1 and parsed[2].zone==2 and parsed[3].zone==1 and parsed[3].manualGroup==3)
assert(not ground.parse("1:5:a:1:10:20:0:10000@1Z129",100))
print("Native saved-zone wire passed")
