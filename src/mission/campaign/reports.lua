-- Site reports use campaign time. No attacker identity or position is retained.
do
local A=Anti
local red,blue=coalition.side.RED,coalition.side.BLUE
local index={}
local anchor
local function clock()
    return anchor and math.max(0,timer.getTime()-anchor) or 0
end
local function connected()
    return Config.tasking.enable and (stats.red_comms_antennas or 0)>=math.max(1,Config.tasking_requirements.comms_zones_required_for_cap or 1)
end
function A.startDefence()
    local d=A.state.defence or {elapsed=0,sites={},nextFlight=0}
    A.state.defence=d
    anchor=timer.getTime()-d.elapsed
    for _,z in ipairs(zones) do index[z.name]=z end
end
function A.reportHit(e)
    if not A.ready or MISSION_ENDED or not (e.id==world.event.S_EVENT_HIT or e.id==world.event.S_EVENT_KILL) then return end
    local u,t=e.initiator,e.target
    if not u or not t or not u.getCoalition or not t.getCoalition or not t.getCategory or not t.getPoint then return end
    if u:getCoalition()~=blue or t:getCoalition()~=red or not connected() then return end
    local cat=t:getCategory()
    if cat==Object.Category.UNIT then
        if not t.getDesc or t:getDesc().category~=Unit.Category.GROUND_UNIT then return end
    elseif cat~=Object.Category.STATIC then return end
    local point=t:getPoint()
    if not point then return end
    local z=utils.getZoneOfUnitFromPosition(point)
    if not z or z.side~=red or not A.knownZone(z) then return end
    local d=A.state.defence
    local now=clock()
    local r=d.sites[z.name] or {}
    d.sites[z.name]=r
    local repeatVisit=r.last and now-r.last<(A.config.red_memory_minutes or 120)*60
    r.last=now
    if r.due or now<(r.lock or 0) then return end
    r.lock=now+1200
    if math.random(100)>(repeatVisit and 80 or 60) then return end
    r.due=now+math.random(120,300)
    r.expires=r.due+300
    env.info('Antistasi defence report queued for '..z.name)
end
function A.defenceTick()
    if not A.ready or MISSION_ENDED then return end
    local d=A.state.defence
    local now=clock()
    d.elapsed=now
    local selected,when
    for name,r in pairs(d.sites) do
        local z=index[name]
        if not z or z.side~=red or now-r.last>=(A.config.red_memory_minutes or 120)*60 then
            d.sites[name]=nil
        elseif r.due then
            if now>=r.expires then r.due,r.expires=nil,nil
            elseif r.due<=now and (not when or r.due<when or (r.due==when and name<selected)) then selected,when=name,r.due end
        end
    end
    if not selected or now<d.nextFlight or not connected() then return end
    local z,r=index[selected],d.sites[selected]
    local count=0
    for _,job in pairs(EnrouteManager.enroutes) do
        if job.side==red and job.ai_task_type==AITaskTypes.CAP then
            count=count+1
            if job.to_zone and job.to_zone.name==selected then r.due,r.expires=nil,nil return end
            if job.siteDefence then return end
        end
    end
    if count>=(Config.tasking.max_cap_theatre or 3) then return end
    r.due=now+60
    if TaskManager:initiateAITask(AITaskTypes.CAP,red,true,z,nil,false,true) then
        r.due,r.expires=nil,nil
        d.nextFlight=now+480
        env.info('Antistasi defence patrol assigned to '..selected)
    end
end
end

