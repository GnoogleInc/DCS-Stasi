"""Shared ground, terrain and territory native primitives."""
import hashlib
from pathlib import Path
SOURCE=Path(__file__).resolve().parent/'lua'/'ground_manager.lua'

def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+SOURCE.with_name('intelligence_manager.lua').read_bytes()+Path(__file__).read_bytes()).hexdigest()

def patch_runtime(raw):
    def replace(old,new):
        nonlocal raw
        if raw.count(old)!=1:
            raise ValueError('Ground manager anchor changed: '+str(old[:100]))
        raw=raw.replace(old,new)
    def block(start,end,new):
        nonlocal raw
        if raw.count(start)!=1 or raw.count(end)!=1:
            raise ValueError('Ground manager block changed: '+str(start))
        a=raw.index(start);b=raw.index(end,a)
        raw=raw[:a]+new+raw[b:]
    marker=b'local function create(b,r,now,list,keep,reserved)'
    replace(marker,SOURCE.read_bytes()+b'\n'+SOURCE.with_name('intelligence_manager.lua').read_bytes()+b'\n'+marker)
    block(b'function garrison.airfield(s)',b'function garrison.position(r,index,placed,rs,ps)',b'''function garrison.airfield(s)
    if s.kind~="airbase" then return {},{} end
    local b=Airbase.getByName(garrison.airbases[s.id])
    if not b then return nil end
    return Fleet.placement.field(b)
end
function garrison.clearField(p,rs,ps)
    return Fleet.placement.clearField(p,rs,ps)
end
''')
    replace(b'''        local surface=land.getSurfaceType({x=p.x,y=p.z})
        if surface==1 and garrison.inside(s,p) and garrison.clearField(p,rs,ps) then
            p.y=land.getHeight({x=p.x,y=p.z})
            local good=finite(p.y)
            for _,o in ipairs({{12,0},{-12,0},{0,12},{0,-12}}) do
                if math.abs(land.getHeight({x=p.x+o[1],y=p.z+o[2]})-p.y)>3 then good=false;break end
            end''',b'''        if garrison.inside(s,p) and Fleet.placement.terrain(p,3,false,{{rs=rs,ps=ps}}) then
            local good=true''')
    block(b'    local ok,g=pcall(coalition.addGroup,country.id.CJTF_RED,Group.Category.GROUND,{',b'    if not ok or not g then r.phase="review";warn("uncertain garrison spawn "',b'    local ok,g=Fleet.ground.spawn(country.id.CJTF_RED,name,units,p)\n')
    replace(b'''    local friendly=false
    for _,p in ipairs(blue) do if garrison.inside(s,p) then friendly=true;break end end
    if not friendly then return false end
    for _,p in ipairs(red) do if garrison.inside(s,p) then return false end end
    return true''',b'    return Fleet.territory.uncontested(s,blue,red,garrison.inside)')
    block(b'function territoryCapture.claim(s)',b'function territoryCapture.poll(players,now,mutate)',b'''function territoryCapture.transfer(s,owner)
    if s.owner==owner then return false end
    if owner~="blue" and (owner~="red" or s.openingOwner~="red" or s.owner~="blue" or s.kind=="airbase") then return false end
    if s.kind=="airbase" then
        local ok,verified=pcall(territoryCapture.native,s,BLUE)
        if not ok or not verified then
            territoryCapture.nativeReady[s.id]=nil;warn("capture native transfer uncertain "..s.name);return false
        end
    end
    s.owner=owner;territoryCapture.captured[s.id]=owner=="blue" and true or nil
    territoryCapture.hold[s.id]=nil;checkpointRequested=true
    if s.marked then pcall(territoryMap.mark,s) end
    local action=owner=="blue" and "captured" or "recaptured"
    log("territory "..action.." "..debugSession.." "..s.id.." "..s.name)
    if trigger and trigger.action and trigger.action.outTextForCoalition then
        pcall(trigger.action.outTextForCoalition,BLUE,(owner=="blue" and "Site captured: " or "Site recaptured by Red: ")..s.name,15)
    end
    return true
end
function territoryCapture.claim(s) return territoryCapture.transfer(s,"blue") end
''')
    replace(b'''        if territoryCapture.eligible(s,blue,red) then
            local h=territoryCapture.hold[s.id]
            if not h or now-h.last>7 then h={since=now};territoryCapture.hold[s.id]=h end
            h.last=now
            if now-h.since>=territoryCapture.holdSeconds and not chosen then chosen=s end
        else territoryCapture.hold[s.id]=nil end''',b'''        if Fleet.territory.hold(territoryCapture.hold,s.id,territoryCapture.eligible(s,blue,red),now,territoryCapture.holdSeconds) and not chosen then chosen=s end''')
    replace(b'        if enemyAir.startupPublished then ground.publishMap(now) end',
            b'        if enemyAir.startupPublished then ground.publishMap(now);Fleet.intel.pollBlue(now,debugSession,campaignOffset+math.floor(now-started)) end')
    if b'pcall(coalition.addGroup,' in raw:
        raise ValueError('Direct native group creation bypasses manager')
    return raw
