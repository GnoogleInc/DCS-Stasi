-- Standalone pure task construction regression, no DCS installation needed.
local source=assert(io.open("rebuild/lua/enemy_patrol.lua","r"))
local text=source:read("*a");source:close()
AI={Option={Air={id={ROE=0},val={ROE={WEAPON_HOLD=4,OPEN_FIRE=2}}}}}
local compile=loadstring or load
local enemy=assert(compile("local enemyAir={}\n"..text.."\nreturn enemyAir"))()
local takeoff,patrol,land=enemy.patrolTasks(false,10,20,100,50)
assert(#takeoff.params.tasks==0 and #patrol.params.tasks==0 and #land.params.tasks==0)
takeoff,patrol,land=enemy.patrolTasks(true,10,20,100,50)
assert(takeoff.params.tasks[1].params.action.params.value==4)
assert(land.params.tasks[1].params.action.params.value==4)
local tasks=patrol.params.tasks
assert(#tasks==3 and tasks[1].params.action.params.value==2)
assert(tasks[2].params.task.id=="EngageTargets")
assert(tasks[2].params.task.params.targetTypes[1]=="Air")
assert(tasks[2].params.stopCondition.duration==180)
assert(tasks[3].params.task.id=="Orbit")
assert(tasks[3].params.stopCondition.duration==180)
for i,t in ipairs(tasks) do assert(t.number==i and t.enabled and not t.auto) end
print("enemy patrol task construction passed")
