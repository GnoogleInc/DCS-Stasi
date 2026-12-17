-- Mocked simulator contact memory + priority dispatcher, no DCS calls.
enemyAir={flights={},pendingSpawn={},reconVisits={},reconTargets={1,2}}
territoryCapture={byId={[1]={id=1,x=0,z=0,owner='red'},[2]={id=2,x=80000,z=0,owner='blue'}}}
started=0;campaignOffset=0;timer={getTime=function()return 100 end}
Unit={Category={AIRPLANE=0,HELICOPTER=1,GROUND_UNIT=2}}
function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function log()end
dofile('rebuild/lua/enemy_recon.lua')
dofile('rebuild/lua/enemy_objectives.lua')
local obj={getID=function()return 9 end,getDesc=function()return {category=2}end,getGroup=function()return nil end}
local entry={object=obj,type=true,visible=true,position={x=30000,z=15000},lastTime=100}
local aggregate={}
enemyAir.aggregateRecon(aggregate,{entry},'42',100)
enemyAir.commitRecon(aggregate,100)
assert(not next(enemyAir.intel) and enemyAir.tracks[9].site==0)
assert(enemyAir.trackWire()=='9:42:100:g:1:0:30000:15000')
-- The review uses the observed position, not an invented location at site 1.
enemyAir.counterObjective=function()return nil,nil end
local launched
enemyAir.pickAircraft=function(role)return {id=42,base=1}end
enemyAir.launch=function(r,now,grant,target)launched=target;return true end
assert(enemyAir.chooseReconObjective(110) and launched.x==30000 and launched.z==15000 and launched.review)
assert(enemyAir.objectiveNotes.recon[1].status=='selected')
enemyAir.flights[42]={reconSite=1,reconReview=launched.review}
local rows=enemyAir.reconObjectives(111)
assert(rows[1].status=='assigned')
-- Baseline CAP beats all other requests; coordinated support beats a routine sortie.
local caps=0
enemyAir.coverage=function()return caps,0,{}end
enemyAir.pickQrf=function()return {site=1}end
enemyAir.strikeTarget=function()return {site=territoryCapture.byId[2],operationId='7'}end
local r,job=enemyAir.chooseCombatObjective(120,false);assert(job.kind=='cap')
caps=1;r,job=enemyAir.chooseCombatObjective(120,false);assert(job.kind=='strike' and job.operationId=='7')
enemyAir.pickAircraft=function()return nil end
assert(not enemyAir.chooseCombatObjective(120,false) and enemyAir.objectiveNotes.combat[1].status=='no-ready-aircraft')
enemyAir.trackRows(1900);assert(not next(enemyAir.tracks))
enemyAir.flights={};enemyAir.hostReviews={{x=30000,z=15000,at=1800,kind='g',site=0}}
rows=enemyAir.reconObjectives(1900);assert(rows[1].reason=='offsite-contact-review' and rows[1].target.x==30000)
print('Off-site contact memory, actual review coordinate, bounded expiry and objective priority passed')

-- A site may be in both the routine list and the operation review list.
enemyAir.counterObjective=function()return "7",{site=2} end
enemyAir.counterStage=function()return "awaiting-recon" end
enemyAir.reconTargets={1,2,2}
enemyAir.flights={["8"]={reconSite=2,returning=true}}
rows=enemyAir.reconObjectives(2000)
local count=0
for _,row in ipairs(rows) do
    if row.site==2 and not row.target.review then
        count=count+1
        assert(row.reason=="operation-review" and row.status~="assigned")
    end
end
assert(count==1)
print("Unique recon objective and returned patrol release passed")
