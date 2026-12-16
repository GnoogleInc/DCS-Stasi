ground={records={[1]={id=1,recipe="test",alive=true,spawned=true}},recipes={test={native="model",fireSupport=true}}}
function ground.name(id)return "Ground "..id end
local task,reset,result
local c={setTask=function(_,t)task=t end,resetTask=function()reset=true end}
local g={isExist=function()return true end,getUnits=function()return {1} end,getController=function()return c end}
local u={isExist=function()return true end,getLife=function()return 1 end,getCoalition=function()return 2 end,getTypeName=function()return "model" end,getGroup=function()return g end,getAmmo=function()return {{count=2}} end}
BLUE=2
Unit={getByName=function()return u end}
function debugAck(_,s)result=s end
local f=assert(io.open("rebuild/lua/ground_construction.lua"));local source=f:read("*a");f:close()
assert(load(assert(source:match("(ground.fireOrders={}.-)function ground.manualMove"))))()
local q={fireUnit=1,request="test",firePoints={{x=1,z=2},{x=3,z=4}}}
assert(ground.fireOrder(q) and result=="applied")
assert(task.id=="ComboTask" and #task.params.tasks==2 and task.params.tasks[1].id=="FireAtPoint")
assert(task.params.tasks[2].params.point.y==4 and ground.fireOrders[1])
q.firePoints={}
assert(ground.fireOrder(q) and reset and not ground.fireOrders[1])
ground.recipes.test.fireSupport=false
assert(not ground.fireOrder(q) and result=="rejected")
print("Native game fire support command fixture passed")
