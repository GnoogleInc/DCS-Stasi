-- Antistasi crash isolation: flushed breadcrumbs, not a debug hook.
-- Trace only meaningful callbacks and selected API boundaries, not every VM instruction.
if not AS_TRACE then
    AS_TRACE = {}
    local T=AS_TRACE
    local unpackValues=unpack or table.unpack
    local function pack(...) return {n=select('#',...),...} end
    local seq,depth=0,0
    local path,failed,started=nil,false,false
    local function safeText(v)
        if type(v)=='string' then return v:gsub('[\r\n\t]',' '):sub(1,400) end
        if type(v)=='number' or type(v)=='boolean' or v==nil then return tostring(v) end
        return '<'..type(v)..'>'
    end
    local function openPath()
        if not io or not lfs then return nil end
        local root=lfs.writedir():gsub('[\\/]+$','')..'/AntistasiCommander031i'
        if lfs.attributes(root,'mode')~='directory' then lfs.mkdir(root) end
        return root..'/CrashTrace.log'
    end
    local function emit(kind,label,detail)
        if failed then return end
        local ok,err=pcall(function()
            path=path or openPath()
            if not path then return end
            local now=timer.getTime()
            seq=seq+1
            local line=string.format('%09d | %10.3f | %03d | %s | %s | %s\n',seq,now,depth,kind,safeText(label),safeText(detail))
            local f,e=io.open(path,started and 'ab' or 'wb');assert(f,e)
            local wrote,r,why=pcall(f.write,f,line)
            -- DCS wrappers may return no values; always close even on write errors.
            local closed,c,ce=pcall(f.close,f)
            assert(wrote and closed and not (not r and why) and not (not c and ce),'trace write/close failed')
            started=true
        end)
        if not ok then failed=true;pcall(env.warning,'[AS31K] Crash trace disabled: '..safeText(err)) end
    end
    T.mark=emit
    function T.pcall(label,fn,...)
        emit('BEGIN',label);depth=depth+1
        local r=pack(pcall(fn,...))
        depth=depth-1
        if r[1] then emit('END',label) else emit('ERROR',label,r[2]) end
        return unpackValues(r,1,r.n)
    end
    function T.call(label,fn,...)
        local r=pack(T.pcall(label,fn,...))
        if not r[1] then error(r[2],0) end
        return unpackValues(r,2,r.n)
    end
    function T.method(label,obj,name,...)
        return T.call(label,obj[name],obj,...)
    end
    function T.schedule(label,fn,arg,at)
        return timer.scheduleFunction(function(a,now)
            return T.call('timer '..label,fn,a,now)
        end,arg,at)
    end
    local handlers=setmetatable({},{__mode='k'})
    function T.event(label,h)
        if type(h)=='table' and type(h.onEvent)=='function' and not handlers[h] then
            local fn=h.onEvent
            h.onEvent=function(self,e)
                return T.call('event '..label..' id='..safeText(e and e.id),fn,self,e)
            end
            handlers[h]=true
        end
        return world.addEventHandler(h)
    end
    emit('MARK','trace installed','031k')
end
