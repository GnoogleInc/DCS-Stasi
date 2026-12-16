-- Game milestones stay separate from sortie return and native combat outcomes.
enemyAir={flights={},states={},reconVisits={},reviewVisits={}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function warn(s)error(s)end
function log()end
started=0;campaignOffset=0
territoryCapture={byId={[1]={id=1,x=0,z=0,owner="red"}}}
coalition={side={RED=1,BLUE=2}}
enemyAir.counterFlightOutcome=function()end
local file=assert(io.open("rebuild/lua/enemy_flights.lua"));local code=file:read("*a");file:close()
assert(load(assert(code:match("(enemyAir.sortieResults={}.-)function enemyAir.snapshot"))))()
dofile("rebuild/lua/enemy_recon.lua")
enemyAir.reconObservedVisit={}
local p={x=0,z=0}
local u={getPoint=function()return p end,inAir=function()return true end}
local patrol={id="1",capSite=1,dutyTracked=true,dutyTarget={x=10000,z=0}}
enemyAir.observeDuty(patrol,u)
assert(not patrol.dutyVerified)
p={x=10000,z=0}
enemyAir.observeDuty(patrol,u)
assert(patrol.dutyVerified)
enemyAir.recordOutcome(patrol,nil);enemyAir.recordOutcome(patrol,nil)
assert(enemyAir.outcomeWire()=="1:cap:1:0:0:0:0:1:1")
local returning={id="2",qrf=1,dutyTracked=true,dutyTarget=p,returning=true}
enemyAir.observeDuty(returning,u);assert(not returning.dutyVerified)
enemyAir.recordOutcome(returning,nil)
assert(enemyAir.sortieResults["2:qrf"][6]==0 and enemyAir.sortieResults["2:qrf"][7]==1)
local recon={id="3",recon=true,reconSite=1,reconReview="game-review",dutyTracked=true,dutyTarget={x=30000,z=0}}
enemyAir.flights["3"]=recon;enemyAir.states["3"]="r"
enemyAir.unit=function()return u end
local detection=nil
Fleet={intel={detect=function()return detection end}}
p={x=30000,z=0}
enemyAir.reconScan(30);assert(not recon.dutyVerified) -- unavailable sensor
detection={};p={x=0,z=0}
enemyAir.reconScan(60);assert(not recon.dutyVerified) -- UI label, not review point
p={x=30000,z=0}
enemyAir.reconScan(90);assert(recon.dutyVerified and enemyAir.reviewVisits["game-review"]==90)
enemyAir.recordOutcome(recon,"l")
assert(enemyAir.sortieResults["3:recon"][2]==1 and enemyAir.sortieResults["3:recon"][6]==1)
assert(not recon.observedContact) -- empty valid scan is not a contact
enemyAir.recordOutcome({id="4",strikeSite=1},nil)
assert(enemyAir.sortieResults["4:strike"][7]==0)
-- Completed survey rotates routine game targets, after the ordinary cooldown.
enemyAir.flights={};enemyAir.pendingSpawn={};enemyAir.reconTargets={1,2}
territoryCapture.byId[2]={id=2,x=10000,z=0,owner="red"}
enemyAir.counterObjective=function()return nil,nil end
enemyAir.reconObservedVisit[1]=100;enemyAir.reconVisits[1]=100
dofile("rebuild/lua/enemy_objectives.lua")
local plan=enemyAir.reconObjectives(800)
assert(plan[1].site==2)
plan=enemyAir.reconObjectives(2000)
assert(plan[1].site==1)
print("Native game duty progress, unknown strike result and duplicate receipt checks passed")
