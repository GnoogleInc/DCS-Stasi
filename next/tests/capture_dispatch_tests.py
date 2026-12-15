"""Exercise real capture-order code with an isolated DCS controller fixture."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
source=(ROOT/'rebuild/lua/ground_construction.lua').read_bytes()
a=source.index(b'function ground.captureOrder(')
b=source.index(b'function ground.closeDraft(',a)
fixture=b'''
local BLUE=2
local ground={recipes={m113={points=10,native="M-113"}},packages={m113={"m113"}},hq=131,limit=8}
local target={id=1,name="Fixture",owner="neutral",x=5000,z=5000}
local territoryCapture={byId={target}}
local garrison={inside=function(s,p)return p.x==s.x and p.z==s.z end}
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local checkpointRequested=false
local messages,spawns,tasks,controllerCalls,mode,supply
local function warn(_)end
function ground.say(s) messages[#messages+1]=s end
function ground.available()return supply end
function ground.name(id)return "Ground "..id end
function ground.planPositions()return {{id=#ground.records+1,recipe="m113",alive=true}}end
function ground.spawn(_,records)
    if mode=="spawn_fail" then return false,"fixture" end
    spawns=spawns+1;supply=supply-10;records[1].spawned=true;return true
end
local controller={setTask=function(_,task)
    tasks[#tasks+1]=task
    if mode=="task_error" then error("fixture") end
    if mode=="task_rejected" then return false end
end}
local group={getName=function()return "Ground 1" end,isExist=function()return true end,getSize=function()return 1 end,
    getController=function()
        controllerCalls=controllerCalls+1
        if mode=="wait" then return nil end
        if mode=="controller_error" then error("fixture") end
        return controller
    end}
local unit={isExist=function()return true end,getLife=function()return 100 end,getCoalition=function()return BLUE end,
    getTypeName=function()return "M-113" end,getPlayerName=function()if mode=="occupied" then return "Pilot" end end,
    getGroup=function()return group end,getPoint=function()return {x=1000,z=1000}end}
local Unit={getByName=function()if mode~="missing" then return unit end end}
local land={getHeight=function()return 0 end,getSurfaceType=function()return mode=="water" and 2 or 1 end}
local base={getPoint=function()return {x=0,z=0}end}
'''
assertions=b'''
local checks=0
local function check(ok)checks=checks+1;assert(ok,"check "..checks)end
local function reset(m)
    ground.records={};ground.queue={};messages={};spawns=0;tasks={};controllerCalls=0;mode=m;supply=20
    target.owner="neutral";checkpointRequested=false
end
local function order(vehicle)return {capture=true,vehicle=vehicle,x=5000,z=5000}end
local function tick(t)return ground.captureOrder(base,table.remove(ground.queue,1),t)end
reset("wait")
check(ground.captureOrder(base,order(),100)==true)
check(spawns==1 and supply==10 and #ground.records==1 and checkpointRequested)
check(#tasks==0 and controllerCalls==0 and #ground.queue==1 and ground.queue[1].vehicle==1)
check(not tick(102) and #ground.queue==1 and #tasks==0 and spawns==1)
check(not tick(104) and ground.queue[1].dispatchUntil==120)
mode="controller_error";check(not tick(106) and #ground.queue==1)
mode="ready";check(tick(108) and #ground.queue==0 and #tasks==1 and spawns==1 and supply==10)
check(tasks[1].params.route.points[2].x==5000 and tasks[1].params.route.points[2].y==5000)
check(messages[#messages]:find("ordered to",1,true)~=nil)
reset("wait");ground.captureOrder(base,order(),100);check(not tick(120) and #tasks==0 and #ground.queue==0 and spawns==1)
check(messages[#messages]:find("Retry with capture 1",1,true)~=nil)
mode="ready";check(ground.captureOrder(base,order(1),122) and #tasks==1 and spawns==1)
for _,m in ipairs({"occupied","task_error","task_rejected"}) do
    reset(m);ground.captureOrder(base,order(),100);tick(102)
    check(#ground.queue==0 and spawns==1 and supply==10)
    check(#tasks==(m=="occupied" and 0 or 1))
    check(messages[#messages]:find("No confirmed route",1,true)~=nil)
end
reset("ready");ground.captureOrder(base,order(),100);target.owner="blue";check(not tick(102) and #tasks==0 and spawns==1)
reset("ready");supply=0;check(not ground.captureOrder(base,order(),100) and spawns==0 and #ground.queue==0)
reset("water");check(not ground.captureOrder(base,order(),100) and spawns==0)
reset("spawn_fail");check(ground.captureOrder(base,order(),100) and spawns==0 and #ground.queue==0 and #ground.records==0)
reset("ready");check(not ground.captureOrder(base,order(1),100) and spawns==0 and #tasks==0)
print(string.format("%d capture dispatch assertions passed",checks))
'''
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'capture.lua'
    path.write_bytes(fixture+source[a:b]+assertions)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
