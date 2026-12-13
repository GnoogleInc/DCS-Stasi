-- BEGIN AS31L FLEET AVAILABILITY
-- Called after the fleet tick has reconciled availability. Read-only: never
-- change warehouse counts, checkout permissions, player slots or saved data.
local function makeFleetAvailability(recordsProvider)
    local seen,nextPoll={},0
    local function messages()
        local byBase={}
        for _,r in pairs(recordsProvider() or {}) do
            if r.status=='parked' and r.available==true and type(r.base)=='string' and type(r.type)=='string' then
                local b=byBase[r.base] or {};byBase[r.base]=b
                b[r.type]=(b[r.type] or 0)+1
            end
        end
        local bases,lines={},{}
        for b in pairs(byBase) do bases[#bases+1]=b end
        table.sort(bases)
        for _,b in ipairs(bases) do
            local types={}
            for t in pairs(byBase[b]) do types[#types+1]=t end
            table.sort(types)
            local line='Fleet | '..b..': '
            for _,t in ipairs(types) do
                local entry=t..' x'..byBase[b][t]
                if #line+#entry+2>180 then
                    lines[#lines+1]=line
                    line='Fleet | '..b..': '
                end
                if line:sub(-2)~=': ' then line=line..', ' end
                line=line..entry
            end
            lines[#lines+1]=line
        end
        if #lines==0 then lines[1]='Fleet | No aircraft currently available. Wait for a return or delivery.' end
        table.insert(lines,1,'Fleet | Available BLUE aircraft (shared stock):')
        lines[#lines+1]='Fleet | Choose BLUE, matching airfield and aircraft, cold start. Updates stop once you select a slot.'
        return lines,table.concat(lines,'\n')
    end
    local function waiting(p)
        if type(p)~='table' then return false end
        if p.side==0 then return true end
        if p.side~=2 then return false end
        local slot=p.slot
        if slot==nil or slot=='' or slot==0 or slot=='0' then return true end
        return type(slot)=='string' and slot:lower():match('^observer')~=nil
    end
    return function(now)
        if now<nextPoll then return end
        nextPoll=now+4
        if not net or not net.get_player_list or not net.get_player_info or not net.send_chat_to then return end
        local ok,ids=AS_TRACE.pcall('fleet availability player list',net.get_player_list)
        if not ok or type(ids)~='table' then nextPoll=now+30 return end
        local present,lines,signature={}
        for _,pid in pairs(ids) do
            if type(pid)=='number' then
                present[pid]=true
                local got,p=AS_TRACE.pcall('fleet availability player info id='..pid,net.get_player_info,pid)
                if got and type(p)=='table' then
                    if waiting(p) then
                        local last=seen[pid]
                        if not last or last.name~=p.name then last={name=p.name};seen[pid]=last end
                        if not lines then lines,signature=messages() end
                        local due=not last.at or now-last.at>=45 or (last.signature~=signature and now-last.at>=8)
                        if due and now>=(last.retry or 0) then
                            local sent=true
                            for _,line in ipairs(lines) do
                                local good,result=AS_TRACE.pcall('fleet availability chat id='..pid,net.send_chat_to,line,pid)
                                if not good or result==false then sent=false break end
                            end
                            if sent then last.at,last.signature,last.retry=now,signature,nil
                            else last.retry=now+30 end
                        end
                    else seen[pid]=nil end
                end
            end
        end
        for pid in pairs(seen) do if not present[pid] then seen[pid]=nil end end
    end
end
-- END AS31L FLEET AVAILABILITY
