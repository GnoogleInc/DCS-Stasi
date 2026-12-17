-- Offline game-world fixture. No DCS native availability is asserted.
garrison={sites={}}
Unit={Category={GROUND_UNIT=2},getDescByName=function(k)
    if k=="BTR-82A" or k=="BMP-1" or k=="Infantry AK ver2" or k=="Infantry AK ver3" or k=="Ural-4320T" then return nil end
    return {category=2}
end}
local function site(id,kind) return {id=id,kind=kind,x=0,z=0,radius=1000,vertices={},owner="red"} end
function finite(n) return type(n)=="number" and n==n end
function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function clear(p,rad) return true end
land={getHeight=function()return 0 end,getSurfaceType=function()return 1 end}
Fleet={placement={fields=function()return {} end}}
function garrison.inside(s,p) return distance(s,p)<(s.radius-25)^2 end
function garrison.clearField()return true end
dofile("rebuild/lua/site_scenery.lua")
local template={"BTR-80","BTR-80","BMP-2","Infantry AK","Ural-375","Strela-10M3","ZSU-23-4 Shilka"}
local roster,layout,styles={},{},{}
for id=100,160 do
    local s=site(id,"outpost")
    local units=garrison.siteRoster(s,template)
    assert(#units==#template and units[6]==template[6] and units[7]==template[7])
    assert(table.concat(units)==table.concat(garrison.siteRoster(s,template)))
    roster[table.concat(units,"|")]=true
    local profile=garrison.sceneProfile(s)
    local sig={}
    for _,p in ipairs(profile) do sig[#sig+1]=table.concat(p,":") end
    layout[table.concat(sig,"|")]=true
    styles[garrison.siteRoll(id,81,3)]=true
    assert(profile[1][7]==1 and profile[2][7]==1)
    assert(profile[#profile][7]==2)
end
local function size(t)local n=0;for _ in pairs(t) do n=n+1 end;return n end
assert(size(roster)>=3 and size(layout)>=10 and size(styles)==3)
for _,kind in ipairs({"outpost","oil","factory","sam","airbase"}) do
    local s=site(120,kind)
    garrison.scenery.records={}
    local r={site=s,units={}}
    garrison.sites[s.id]=r
    local plan=garrison.scenePlan(s,0)
    assert(plan and plan.baseCount>=2)
    assert(garrison.sceneTier(s)==1);r.sceneLevel=2;assert(garrison.sceneTier(s)==2)
    local placed={}
    for i=1,24 do
        local p=garrison.scenePosition(r,i,template[(i-1)%#template+1],placed,{},{},0)
        assert(p and garrison.inside(s,p),kind.." "..i)
        for _,q in ipairs(plan.props) do assert(distance(p,q)>=(p.sceneRad+q.rad+12)^2) end
        for _,q in ipairs(placed) do assert(distance(p,q)>=(p.sceneRad+q.sceneRad+12)^2) end
        placed[#placed+1]=p
    end
end
-- Expanded game garrisons: run the same native geometry checks on the
-- larger opening group, including the compact map-zone case.
for _,kind in ipairs({"airbase","sam"}) do
    local s=site(400,kind);s.radius=kind=="airbase" and 3000 or 1000
    local r={site=s,units={}}
    local count=kind=="airbase" and 37 or 29
    for i=1,count do r.units[i]=template[(i-1)%#template+1] end
    garrison.scenery.records={}
    local placed={}
    for i,model in ipairs(r.units) do
        local p=garrison.scenePosition(r,i,model,placed,{},{},0)
        assert(p and garrison.inside(s,p),kind.." expanded slot "..i)
        for _,q in ipairs(placed) do assert(distance(p,q)>=(p.sceneRad+q.sceneRad+12)^2) end
        placed[#placed+1]=p
    end
end
land.getSurfaceType=function()return 2 end
assert(not garrison.scenePosition({site=site(500,"outpost")},1,"BTR-80",{},{},{},0))
print("Distinct deterministic rosters, scenery, level gating and 120 safe mock placements passed")
