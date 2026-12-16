-- Both game transport modes share the verified arrival-to-infantry handoff.
ground={captureJobs={},records={},hq=1,limit=300,packages={capture_team={"a","b","c","d"}}}
local unit={getID=function()return 4 end,getLife=function()return 1 end,getPoint=function()return {x=1,y=0,z=1}end}
local destroyed=0
local group={getID=function()return 5 end,destroy=function()destroyed=destroyed+1 end}
local arrived=false
BLUE=2
Fleet={aircraft={lookup=function()return unit,nil,false,group end,stationary=function()return arrived end}}
territoryCapture={byId={[7]={name="Test site",owner="neutral"}}}
garrison={inside=function()return true end}
function distance()return 0 end
function debugAck(_,result)assert(result=="applied")end
function log()end
function ground.say()end
function ground.planPositions()
    local rows={}
    for i=1,4 do rows[i]={id=#ground.records+i}end
    return rows
end
function ground.spawn(_,rows,restore,fieldCargo)assert(#rows==4 and not restore and fieldCargo);return true end
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local source=f:read("*a");f:close()
assert(load(assert(source:match("(function ground.capturePoll.-)function ground.poll"))))()
for _,air in ipairs({false,true})do
    arrived=false
    ground.captureJobs[7]={request="test",group="group",name="unit",model="test",air=air,dest={x=1,z=1},started=0}
    assert(ground.capturePoll({},6))
    local before=#ground.records
    assert(not ground.capturePoll({},8) and #ground.records==before)
    arrived=true
    assert(ground.capturePoll({},10) and #ground.records==before+4 and not ground.captureJobs[7])
end
assert(destroyed==2)
print("Ground and helicopter game arrival handoff passed")
