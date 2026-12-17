-- Game-only mock: coherent cohort changes, preserved slot identity, no live mutation.
garrison={sites={},profiles={airbase={"OLD-A","OLD-B","FIXED"}}}
Unit={Category={GROUND_UNIT=2},getDescByName=function()return {category=2} end}
dofile("rebuild/lua/site_scenery.lua")
garrison.modernizationSeconds=360
garrison.modernization={[1]={{"NEW-A",10},{"NEW-B",10},{"FIXED",0}}}
local r={site={id=1,kind="airbase"},phase="dormant",units={"OLD-A","OLD-B","FIXED"}}
assert(garrison.refreshRoster(r,0) and r.units[1]=="OLD-A")
assert(not garrison.rosterDue(r,3500) and garrison.rosterDue(r,3600))
r.phase="active"
assert(not garrison.refreshRoster(r,3600) and r.units[1]=="OLD-A")
r.phase="dormant"
r.units[4]="OLD-A";r.rosterSources={1}
assert(garrison.refreshRoster(r,3600))
assert(r.units[1]=="NEW-A" and r.units[2]=="NEW-B" and r.units[3]=="FIXED" and r.units[4]=="NEW-A")
assert(not garrison.rosterDue(r,3600))
assert(#r.units==4)
print("Timed DCS roster progression and paid source inheritance passed")

-- A surviving sensor keeps its DCS group persistent; historical losses do not.
garrison.lost={}
garrison.radarModels={["NEW-A"]=true}
assert(garrison.hasLiveRadar(r))
garrison.lost["1:1"]=true;garrison.lost["1:4"]=true
assert(not garrison.hasLiveRadar(r))
