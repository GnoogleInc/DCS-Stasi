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
    local rs,ps=Fleet.placement.field(b)
    if rs then return rs,ps end
    -- Some native airfields have runways but no parking records.
    local ok,runways,parking=pcall(function() return b:getRunways(),b:getParking(false) end)
    if not ok or type(runways)~="table" or not next(runways) or type(parking)~="table" then return nil end
    for _,r in pairs(runways) do
        if not point(r.position) or not finite(r.course) or not finite(r.length) or not finite(r.width) or r.length<=0 or r.width<=0 then return nil end
    end
    return runways,parking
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
    # Opening neutral sites have no defenders until a paid Red team takes
    # ownership. Reserve four stable slots, separate from active garrisons.
    replace(b"""for _,s in ipairs(territoryMap.sites) do
    if s.owner=="red" then garrison.sites[s.id]={site=s,phase="dormant",units=garrison.profiles[s.kind]} end
end""",b"""garrison.neutral={}
for _,s in ipairs(territoryMap.sites) do
    if s.owner=="red" then garrison.sites[s.id]={site=s,phase="dormant",units=garrison.profiles[s.kind]}
    elseif s.owner=="neutral" and s.kind~="airbase" then
        garrison.neutral[s.id]={site=s,phase="dormant",units={"Infantry AK","Infantry AK","Infantry AK","Infantry AK"}}
    end
end""")
    replace(b'        local r=garrison.sites[tonumber(id)]',b'        local r=garrison.sites[tonumber(id)] or garrison.neutral[tonumber(id)]')
    block(b'function territoryCapture.parse(raw,lost)',b'function territoryCapture.resolveAirbase(s)',b"""function territoryCapture.parse(raw,lost)
    local out={}
    if raw=="none" then return out end
    local parts={}
    for token in raw:gmatch("[^|]+") do
        local prefix,rawId=token:match("^([rnd]):(%d+)$")
        if not prefix then rawId=token;prefix="b" end
        local id=tonumber(rawId)
        local s=id and territoryCapture.byId[id]
        if not s or s.openingOwner=="blue" or tostring(id)~=rawId or out[id] or
            ((prefix=="r" or prefix=="d") and s.openingOwner~="neutral") or
            (prefix=="n" and s.openingOwner~="red") then return nil end
        out[id]=prefix=="n" and "neutral" or prefix=="b" and "blue" or prefix=="r" and "paid" or "red"
        parts[#parts+1]=token
    end
    table.sort(parts)
    if table.concat(parts,"|")~=raw then return nil end
    return out
end
function territoryCapture.wire()
    local parts={}
    for _,s in ipairs(territoryMap.sites) do
        if s.owner~=s.openingOwner then
            if s.owner=="blue" then parts[#parts+1]=tostring(s.id)
            elseif s.owner=="neutral" then parts[#parts+1]="n:"..s.id
            elseif s.owner=="red" then
                parts[#parts+1]=(garrison.sites[s.id] and "r:" or "d:")..s.id
            end
        end
    end
    table.sort(parts)
    return #parts>0 and table.concat(parts,"|") or "none"
end
function territoryCapture.restore(ids)
    territoryCapture.captured={};territoryCapture.expanded={}
    for id,owner in pairs(ids) do
        local paid=owner=="paid"
        if paid then owner="red" end
        territoryCapture.byId[id].owner=owner
        if owner=="blue" then territoryCapture.captured[id]=true end
        if paid then territoryCapture.expanded[id]=true end
        local r=garrison.neutral[id]
        if r then
            local used=paid
            for i in ipairs(r.units) do if garrison.lost[id..":"..i] then used=true end end
            if used then garrison.sites[id]=r end
        end
    end
end
""")
    block(b'function territoryCapture.claim(s)',b'function territoryCapture.poll(players,now,mutate)',b'''function territoryCapture.transfer(s,owner,paid)
    if s.owner==owner or s.openingOwner=="blue" then return false end
    if owner~="blue" and owner~="red" and owner~="neutral" then return false end
    if s.kind=="airbase" then
        local side=owner=="blue" and BLUE or owner=="red" and coalition.side.RED or coalition.side.NEUTRAL
        local ok,verified=pcall(territoryCapture.native,s,side)
        if not ok or not verified then
            territoryCapture.nativeReady[s.id]=nil;warn("capture native transfer uncertain "..s.name);return false
        end
        territoryCapture.nativeReady[s.id]=true
        if territoryCapture.onTransfer then territoryCapture.onTransfer(s.id,owner) end
    end
    s.owner=owner;territoryCapture.captured[s.id]=owner=="blue" and true or nil
    territoryCapture.expanded=territoryCapture.expanded or {}
    territoryCapture.expanded[s.id]=paid and owner=="red" and s.openingOwner=="neutral" and true or nil
    if paid and owner=="red" and garrison.neutral[s.id] and not garrison.sites[s.id] then garrison.sites[s.id]=garrison.neutral[s.id] end
    territoryCapture.hold[s.id]=nil;checkpointRequested=true
    if s.marked then pcall(territoryMap.mark,s) end
    local action=owner=="neutral" and "vacated" or owner=="blue" and "captured" or "recaptured"
    log("territory "..action.." "..debugSession.." "..s.id.." "..s.name)
    if trigger and trigger.action and trigger.action.outTextForCoalition then
        pcall(trigger.action.outTextForCoalition,BLUE,s.name..": "..(owner=="neutral" and "neutral (unclaimed)" or owner.." control"),15)
    end
    return true
end
function territoryCapture.claim(s) return territoryCapture.transfer(s,"blue") end
''')
    block(b'function territoryCapture.eligible(s,blue,red)',b'-- Anchor for ground_manager.py:',b'''function territoryCapture.presence(s,blue,red)
    local b,r=false,false
    for _,p in ipairs(blue) do if garrison.inside(s,p) then b=true;break end end
    for _,p in ipairs(red) do if garrison.inside(s,p) then r=true;break end end
    local guard=garrison.sites[s.id]
    -- Streamed (not destroyed) defenders still physically occupy a site
    -- in the campaign. A live group is judged by its actual unit positions.
    if s.owner=="red" and guard and guard.phase~="active" and guard.phase~="cleared" and garrison.remaining(guard)>0 then r=true end
    return b,r
end
function territoryCapture.reason(s,blue,red)
    if s.owner=="blue" then return nil end
    local b,r=territoryCapture.presence(s,blue,red)
    if not b then return "blue_ground=0" end
    if r then return "red_ground=1" end
    if s.kind=="airbase" and not territoryCapture.nativeReady[s.id] then return "native=0" end
    return "eligible"
end
function territoryCapture.eligible(s,blue,red)
    return territoryCapture.reason(s,blue,red)=="eligible"
end
''')
    block(b'    local chosen\n    for _,s in ipairs(territoryMap.sites) do',b'    -- Report the sites Blue ground troops are standing in',b'''    local chosen,desired,vacant
    for _,s in ipairs(territoryMap.sites) do
        if s.openingOwner~="blue" then
            local b,r=territoryCapture.presence(s,blue,red)
            local target
            local abandoned=(s.owner=="blue" and not b) or (s.owner=="red" and not r)
            if abandoned and not vacant then vacant=s end
            if (abandoned or s.owner=="neutral") and b~=r then
                target=b and "blue" or "red"
                if target=="red" and territoryCapture.counterPending and territoryCapture.counterPending(s.id) then target=nil end
                if s.kind=="airbase" and not territoryCapture.nativeReady[s.id] then target=nil end
            end
            local h=territoryCapture.hold[s.id]
            if h and h.owner~=target then territoryCapture.hold[s.id]=nil end
            local ready=Fleet.territory.hold(territoryCapture.hold,s.id,target~=nil,now,territoryCapture.holdSeconds)
            if territoryCapture.hold[s.id] then territoryCapture.hold[s.id].owner=target end
            if ready and s.owner=="neutral" and not chosen then chosen=s;desired=target end
        end
    end
    if mutate and vacant then
        -- The uninterrupted capture clock can start on the first observation
        -- of friendly-only presence, even when relinquishing the old owner.
        local h=territoryCapture.hold[vacant.id]
        local changed=territoryCapture.transfer(vacant,"neutral")
        if changed then territoryCapture.hold[vacant.id]=h end
        return changed
    end
''')
    replace(b'    if mutate and chosen then return territoryCapture.claim(chosen) end',b'    if mutate and chosen then return territoryCapture.transfer(chosen,desired) end')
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
    block(b'    -- Report the sites Blue ground troops are standing in',b'    if mutate and chosen then return territoryCapture.transfer(chosen,desired) end',b'''    local armed,ready,oldest=0,0,0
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
    # Game site streaming: distant dedicated sensors, then defence tiers,
    # then local ground units. Preserve site/slot identity across transitions.
    replace(b'function garrison.poll(players,now,mutate)',
            b'function garrison.poll(players,now,mutate,blueGround)')
    replace(b'        local range=r.site.kind=="sam" and 45000 or 30000',
            b'        for _,p in ipairs(blueGround or {}) do d=math.min(d,distance(p,r.site)) end\n'
            b'        local mode=garrison.streamMode(r,d)')
    replace(b'        if not garrison.lost[token] then\n            local desc=Unit.getDescByName(kind)',
            b'        if garrison.streamSlot(r,i,r.streamMode or 4) then\n            local desc=Unit.getDescByName(kind)')
    replace(b'    if #units==0 then r.phase="cleared";return false end',
            b'    if #units==0 then r.phase=garrison.remaining(r)==0 and "cleared" or "dormant";return false end')
    replace(b'        if garrison.remaining(r)==0 then r.phase="cleared";return nil end\n        r.phase="active"',
            b'        if garrison.remaining(r)==0 then r.phase="cleared";return nil end\n'
            b'        if garrison.streamCount(r,r.streamMode or 4)==0 then r.phase="dormant";r.name=nil;r.expected=nil;r.groupId=nil;return nil end\n'
            b'        r.phase="active"')
    # Replace the original proximity/retirement selection logic.
    block(b'            if ok and g and r.phase=="active" then',b'        if r.phase=="cleared" then cleared=cleared+1',b"""            if ok and g and r.phase=="active" then
                local changed=garrison.streamChanged(r,mode)
                local promote=changed and mode>(r.streamMode or 4)
                local modern=d>50000^2 and garrison.rosterDue(r,campaignOffset+math.floor(now-started))
                if changed or modern or r.site.owner~="red" then
                    r.farSince=r.farSince or now
                    if not retire and (promote or now-r.farSince>=30) then retire=r;retireGroup=g end
                else r.farSince=nil;r.streamMode=mode end
            end
        end
        if r.phase=="dormant" then
            if garrison.remaining(r)==0 then r.phase="cleared"
            else
                local seconds=campaignOffset+math.floor(now-started)
                if r.rosterPercent==nil or garrison.rosterDue(r,seconds) then garrison.refreshRoster(r,seconds) end
                if r.site.owner=="red" and garrison.streamCount(r,mode)>0 and
                    (not nearest or d<nearestD or d==nearestD and r.site.id<nearest.site.id) and now>=(r.retry or 0) then
                    nearest=r;nearestD=d;nearestMode=mode
                end
            end
        end
""")
    replace(b'local active,nearest,nearestD,retire,retireGroup=0,nil,math.huge,nil,nil',
            b'local active,nearest,nearestD,retire,retireGroup,nearestMode=0,nil,math.huge,nil,nil,nil')
    replace(b'    log("garrison spawn "..r.site.id.." "..name)',
            b'    log("garrison spawn "..r.site.id.." "..name.." stream="..(r.streamMode or 4).." units="..#units)')
    replace(b'    if nearest and active<garrison.limit then\n        local ok,changed=pcall(garrison.spawn,nearest,now)',
            b'    if nearest then\n        nearest.streamMode=nearestMode\n        local ok,changed=pcall(garrison.spawn,nearest,now)')
    # Streamed slots still prevent capture, even if a sensor-only group is active.
    replace(b'guard.phase~="active" and guard.phase~="cleared" and garrison.remaining(guard)>0',
            b'guard.phase~="cleared" and (guard.phase~="active" or (guard.streamMode or 4)<4) and garrison.remaining(guard)>0')
    replace(b'            if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil) then busy=true end',
            b'            local blueGround={}\n'
            b'            if next(players) then\n'
            b'                local ok,points=pcall(territoryCapture.ground,BLUE)\n'
            b'                if ok then blueGround=points end\n'
            b'            end\n'
            b'            if garrison.poll(players,now,safe and not busy and now>=pauseSyncUntil and next(players)~=nil,blueGround) then busy=true end')
    replace(b'        if enemyAir.startupPublished then ground.publishMap(now) end',
            b'        if enemyAir.startupPublished then ground.publishMap(now);Fleet.intel.pollBlue(now,debugSession,campaignOffset+math.floor(now-started));Fleet.intel.pollRed(now,debugSession,campaignOffset+math.floor(now-started),enemyAir.reconGround) end')
    # A site with one unavailable slot must not remain entirely empty.
    replace(b'    if not rs then r.retry=now+60;return false end',
            b'    r.desiredCount=garrison.streamCount(r,r.streamMode or 4);r.loadedCount=0;r.retryReason=nil\n'
            b'    if not rs then r.retry=now+15;r.retryReason="airfield_geometry";return false end')
    block(b'        if garrison.streamSlot(r,i,r.streamMode or 4) then\n            local desc=Unit.getDescByName(kind)\n',b'    local p=placed[1]\n    r.name=name;r.expected=expected;',b'''        if garrison.streamSlot(r,i,r.streamMode or 4) then\n            local found,desc=pcall(Unit.getDescByName,kind)
            local p
            if found and desc and desc.category==Unit.Category.GROUND_UNIT then
                local ok,result=pcall(garrison.defenderPosition,r,i,kind,placed,rs,ps,now)
                if ok then p=result end
                if not p then r.retryReason="placement_unavailable" end
            else
                r.retryReason="model_unavailable";warn("garrison model unavailable "..kind)
            end
            if p then
                placed[#placed+1]=p
                local unit=name.." "..i
                units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=p.heading or 0,skill="Excellent",playerCanDrive=false}
                expected[unit]={token=token,kind=kind}
            end
        end
    end
    r.partial=#units<r.desiredCount
    if not r.partial then r.retryReason=nil end
    if #units==0 then
        r.phase=garrison.remaining(r)==0 and "cleared" or "dormant"
        r.retry=now+15
        return false
    end
''')
    replace(b'    if not ok or not g then r.phase="review";warn("uncertain garrison spawn "..name) end',
            b'''    if not ok or not g then
        -- A failed call can still have created native objects. Only retry
        -- when neither the group nor any of its named members exists.
        local checked,absent=pcall(function()
            local group=Group.getByName(name)
            if group and group:isExist() then return false end
            for unit in pairs(expected) do local u=Unit.getByName(unit);if u and u:isExist() then return false end end
            return true
        end)
        if checked and absent then
            r.phase="dormant";r.name=nil;r.expected=nil;r.retry=now+15;r.retryReason="native_spawn_failed"
        else r.phase="review";r.retryReason="native_spawn_review" end
        warn("uncertain garrison spawn "..name)
    end''')
    replace(b'    local allKnown=true\n    for _,row in pairs(r.expected) do',
            b'    r.loadedCount=0;for _ in pairs(present) do r.loadedCount=r.loadedCount+1 end\n'
            b'    local allKnown=true\n    for _,row in pairs(r.expected) do')
    replace(b'        if garrison.streamCount(r,r.streamMode or 4)==0 then',
            b'        if not next(present) or garrison.streamCount(r,r.streamMode or 4)==0 then')
    replace(b'guard.phase~="active" or (guard.streamMode or 4)<4',
            b'guard.phase~="active" or guard.partial or (guard.streamMode or 4)<4')
    replace(b'    local cleared,review=0,0\n    for _,r in pairs(garrison.sites) do',
            b'    local cleared,review=0,0\n    local retireD,retirePromote=math.huge,false\n    for _,r in pairs(garrison.sites) do')
    replace(b'                    if not retire and (promote or now-r.farSince>=30) then retire=r;retireGroup=g end',
            b'''                    if (promote or now-r.farSince>=30) and
                        (not retire or (promote and not retirePromote) or (promote==retirePromote and d<retireD)) then
                        retire=r;retireGroup=g;retireD=d;retirePromote=promote
                    end''')
    replace(b'    if retire then\n        -- All live members were verified',
            b'    if retire and (not nearest or (retirePromote and retireD<=nearestD)) then\n        -- All live members were verified')
    # Report actual native observations, not just the saved target inventory.
    replace(b'        if r.phase=="cleared" then cleared=cleared+1',
            b'''        if r.phase=="dormant" or r.phase=="cleared" then r.loadedCount=0 end
        local desired=garrison.streamCount(r,mode)
        local summary=r.phase.." "..(r.loadedCount or 0).." "..desired.." "..(r.retryReason or "none")
        if (desired>0 or r.streamReport) and (summary~=r.streamReport or now>=(r.streamReportAt or 0)) then
            r.streamReport=summary;r.streamReportAt=now+60
            log("garrison detail "..debugSession.." "..r.site.id.." "..summary)
        end
        if desired==0 and r.phase=="dormant" then r.streamReport=nil end
        if r.phase=="cleared" then cleared=cleared+1''')
    # Ground streaming does not depend on an aircraft being owned by the
    # fleet ledger, or on aircraft parking/reconciliation being idle.
    block(b'        -- Observe defenders even when native mutations are deferred.',
          b'        if territoryCapture.poll(players,now,', b'        if enemyAir.synced then enemyAir.upgradePoll(players) end\n')
    replace(b'        local players=roster(b)\n        playerEconomy.poll(now)',
            b'''        local streamPlayers={}
        local sampled,nativePlayers=pcall(coalition.getPlayers,BLUE)
        if sampled and type(nativePlayers)=="table" then
            for _,u in pairs(nativePlayers) do
                local ok,p=pcall(function() return u:getPoint() end)
                if ok and point(p) then streamPlayers[u]={point=p} end
            end
        end
        local blueGround={}
        local sampledGround,points=pcall(territoryCapture.ground,BLUE)
        if sampledGround and points then blueGround=points end
        local dispatchTurn=enemyAir.dispatchTurn(now) or supplierOptions.handoffWaiting(now)
        local streamed=garrison.poll(streamPlayers,now,not dispatchTurn and sampled and type(nativePlayers)=="table",blueGround)
        local players=roster(b)
        playerEconomy.poll(now)''')
    replace(b'        local busy=updateDisplays(now,players)',
            b'        local busy=updateDisplays(now,players) or streamed')
    if b'pcall(coalition.addGroup,' in raw:
        raise ValueError('Direct native group creation bypasses manager')
    return raw

