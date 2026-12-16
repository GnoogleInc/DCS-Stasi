"""Shared ground, terrain and territory native primitives."""
import hashlib
from pathlib import Path
SOURCE=Path(__file__).resolve().parent/'lua'/'ground_manager.lua'

def fingerprint():
    return hashlib.sha256(SOURCE.read_bytes()+SOURCE.with_name('intelligence_manager.lua').read_bytes()+Path(__file__).read_bytes()).hexdigest()

def optimize_poll(raw):
    observe=b'function garrison.observe(r,now)\n    local g=Group.getByName(r.name)'
    settled=b'    if now-r.started<10 then return nil end\n'
    for before,after in ((observe,b'function garrison.observe(r,now)\n    if r.phase~="retiring" and now-r.started<10 then return nil end\n    local g=Group.getByName(r.name)'),(settled,b'')):
        if raw.count(before)!=1:
            raise ValueError('Ground poll optimisation anchor changed: '+str(before[:90]))
        raw=raw.replace(before,after)
    return raw


def patch_runtime(raw):
    raw=optimize_poll(raw)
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
    # Publish a current capture snapshot for Commander. The old independent
    # blocker messages survived after troops left or the site was captured.
    replace(b'    if not next(players) then territoryCapture.hold={};territoryCapture.reported={};return false end',
            b'    if not next(players) then\n'
            b'        territoryCapture.hold={}\n'
            b'        if territoryCapture.lastReport~="0 0 0" then\n'
            b'            territoryCapture.lastReport="0 0 0";log("capture status "..debugSession.." 0 0 0")\n'
            b'        end\n'
            b'        return false\n'
            b'    end')
    block(b'    -- Report the sites Blue ground troops are standing in',b'    if mutate and chosen then return territoryCapture.claim(chosen) end',b'''    local armed,ready,oldest=0,0,0
    local blockers,signature={},{}
    for _,s in ipairs(territoryMap.sites) do
        local why=territoryCapture.reason(s,blue,red)
        if why then
            local inside=false
            for _,p in ipairs(blue) do if garrison.inside(s,p) then inside=true;break end end
            if inside then
                if why=="eligible" then
                    ready=ready+1
                    local h=territoryCapture.hold[s.id]
                    if h then oldest=math.max(oldest,math.floor(now-h.since)) end
                else
                    armed=armed+1
                    if #blockers<6 then
                        blockers[#blockers+1]=s.id.." "..why
                        signature[#signature+1]=s.id..":"..why
                    end
                end
            end
        end
    end
    local summary=armed.." "..ready.." "..oldest
    local key=#signature>0 and summary.." "..table.concat(signature,"|") or summary
    if key~=territoryCapture.lastReport or now>=(territoryCapture.nextStatus or 0) then
        territoryCapture.lastReport=key;territoryCapture.nextStatus=now+15
        log("capture status "..debugSession.." "..summary)
        for _,entry in ipairs(blockers) do log("capture blocked "..debugSession.." "..entry) end
    end
''')
    # Player construction and movement orders must not wait behind
    # cosmetic scenery or a continuous stream of distant AI launches.
    ground_poll=b'        if ground.poll(b,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'
    replace(ground_poll+b'\n',b'')
    replace(b'        -- Observe defenders even when native mutations are deferred.',
            ground_poll+b'\n        -- Observe defenders even when native mutations are deferred.')
    # Friendly ground units can reach sites far away from their pilots.
    # Keep their defenders active while those pilots are connected.
    replace(b'function garrison.poll(players,now,mutate)',
            b'function garrison.poll(players,now,mutate,blueGround)')
    replace(b'        local range=r.site.kind=="sam" and 45000 or 30000',
            b'        for _,p in ipairs(blueGround or {}) do d=math.min(d,distance(p,r.site)) end\n'
            b'        local range=r.site.kind=="sam" and 45000 or 30000')
    replace(b'            if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil) then busy=true end',
            b'            local blueGround={}\n'
            b'            if next(players) then\n'
            b'                local ok,points=pcall(territoryCapture.ground,BLUE)\n'
            b'                if ok then blueGround=points end\n'
            b'            end\n'
            b'            if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil,blueGround) then busy=true end')
    replace(b'        if enemyAir.startupPublished then ground.publishMap(now) end',
            b'        if enemyAir.startupPublished then ground.publishMap(now);Fleet.intel.pollBlue(now,debugSession,campaignOffset+math.floor(now-started)) end')
    if b'pcall(coalition.addGroup,' in raw:
        raise ValueError('Direct native group creation bypasses manager')
    return raw
