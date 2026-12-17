-- Game formation recovery must not remove a fellow aircraft that is still flying.
local f=assert(io.open("rebuild/lua/enemy_flights.lua"));local src=f:read("*a");f:close()
enemyAir={flights={}}
coalition={side={RED=1}}
Fleet={aircraft={stationary=function(u)return not u.air end,onField=function()return true end}}
enemyAir.home=function()return {}end
local function unit(name,id)
    return {air=false,isExist=function()return true end,getLife=function()return 1 end,
        getName=function()return name end,getID=function()return id end,getTypeName=function()return "test" end,
        getCoalition=function()return 1 end,getPlayerName=function()end,getPoint=function()return {}end}
end
local u,v=unit("lead",1),unit("wing",2)
local a={id="1",unitId=1,model="test",airborne=true,stopped=1}
local b={id="2",unitId=2,model="test",airborne=true,stopped=1}
local form={members={lead=a,wing=b},remaining=0}
a.formation=form;b.formation=form
enemyAir.flights={["1"]=a,["2"]=b}
local destroyed=0
local g={getUnits=function()return {u,v}end,destroy=function()
    assert(a.retiring and b.retiring);destroyed=destroyed+1
end}
assert(load(assert(src:match("(function enemyAir.retireFormation.-)function enemyAir.retireGround"))))()
v.air=true;assert(not enemyAir.retireFormation(a,g,100));assert(destroyed==0)
v.air=false;form.remaining=1;assert(not enemyAir.retireFormation(a,g,100));assert(destroyed==0)
form.remaining=0;assert(enemyAir.retireFormation(a,g,100));assert(destroyed==1)
print("Formation recovery waits for both aircraft and registration")
