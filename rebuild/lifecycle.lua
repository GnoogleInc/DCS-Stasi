-- Pure one-airframe lifecycle for the Foundation 02c diagnostic.
-- No DCS calls, spawning or implicit repair of confirmed losses.
local Life = {}
function Life.new(hq)
    return {hq=hq,base=hq,state="available",generation=0,missing=0}
end
function Life.observe(s,valid,obs)
    if not valid then s.missing=0;return "invalid" end
    if obs then
        s.missing=0
        if s.state=="lost" then return "blocked_lost" end
        if s.state=="available" then
            s.generation=s.generation+1;s.id=obs.id;s.pilot=obs.pilot
            s.state="occupied";s.last=obs;return "checkout"
        end
        if obs.id~=s.id or obs.pilot~=s.pilot then
            return "conflict"
        end
        s.last=obs
        if s.state=="pending" then s.state="occupied";return "reconnected" end
        return "observed"
    end
    if s.state~="occupied" and s.state~="pending" then return "idle" end
    s.missing=s.missing+1
    if s.missing<2 then return "grace" end
    if s.last and s.last.parked then
        s.state="available";s.base=s.hq;s.id=nil;s.pilot=nil;s.last=nil
        return "parked_return"
    end
    -- Absence from the roster is not proof that the native entity is gone.
    s.state="pending";return "pending"
end
function Life.loss(s,id)
    if (s.state=="occupied" or s.state=="pending") and s.id==id then
        s.state="lost";s.last=nil;s.pilot=nil;return true
    end
    return false
end
function Life.recover(s,id,confirmed_absent)
    if s.state~="pending" or s.id~=id or confirmed_absent~=true then return false end
    s.state="available";s.base=s.hq;s.id=nil;s.pilot=nil;s.last=nil;s.missing=0
    return true
end
