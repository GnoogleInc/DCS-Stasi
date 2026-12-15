-- Candidate Rayak-only sampler; no allocation or mutation.
local M={}
function M.new(producer,emit)
    local session,last,nextAt,sequence=nil,nil,0,0
    local stopped=false
    return function(base,identity,now,seconds,allowed)
        if stopped then return "stopped" end
        if type(identity)~="string" or #identity~=32 or not identity:match("^[a-f0-9]+$") or
            type(now)~="number" or now~=now or now<0 or now>=1e9 or
            type(seconds)~="number" or seconds~=math.floor(seconds) or seconds<0 or seconds>=1e9 then
            stopped=true;return "invalid"
        end
        if session~=identity then session=identity;last=nil;nextAt=now;sequence=0 end
        if last and now<last then stopped=true;return "clock" end
        last=now
        if allowed~=true or now<nextAt then return "skipped" end
        -- At most one attempt per 15 model seconds, including failed attempts.
        nextAt=now+15
        if sequence>=1000000000 then stopped=true;return "exhausted" end
        sequence=sequence+1
        local ok,lines=pcall(producer.capture,base,session,sequence,131,seconds)
        if not ok or type(lines)~="table" or #lines<1 or #lines>49 then
            pcall(emit,string.format("parking1 %s %d 131 %d invalid",session,sequence,seconds))
            return "unavailable"
        end
        for _,line in ipairs(lines) do
            local sent=pcall(emit,line)
            if not sent then stopped=true;return "emit_failed" end
        end
        return "reported"
    end
end
-- Report the existing ramp allocator's results, without invoking it again.
function M.reservations(emit)
    local session,last,nextAt,sequence=nil,nil,0,0
    return function(identity,now,seconds,list,reserved)
        if type(identity)~="string" or #identity~=32 or not identity:match("^[a-f0-9]+$") or
            type(now)~="number" or now~=now or now<0 or now>=1e9 or
            type(seconds)~="number" or seconds~=math.floor(seconds) or seconds<0 or seconds>=1e9 then return false end
        if session~=identity then session=identity;last=nil;nextAt=now;sequence=0 end
        if last and now<last then return false end
        last=now
        if now<nextAt or sequence>=1000000000 then return false end
        nextAt=now+15;sequence=sequence+1
        local prefix=string.format("parkingreserve1 %s %d 131 %d ",session,sequence,seconds)
        local function stand(s)
            if s==nil then return "-" end
            if type(s)~="table" or type(s.id)~="number" or s.id<0 or s.id>1000000 or s.id~=math.floor(s.id) then return nil end
            return tostring(s.id)
        end
        local count=type(list)=="table" and #list or -1
        local large=type(reserved)=="table" and stand(reserved.large)
        local plane=type(reserved)=="table" and stand(reserved.plane)
        if count<0 or count>512 or not large or not plane or (large~="-" and large==plane) or
            (large~="-" and 1 or 0)+(plane~="-" and 1 or 0)>count then
            pcall(emit,prefix.."invalid");return false
        end
        return pcall(emit,prefix..count.." "..large.." "..plane)
    end
end
return M
