-- Candidate read-only adapter; not installed into the released mission.
-- DCS reports nominal free stands, not guaranteed spawn clearance.
local M={}
local LIMIT=512
local function integer(v,lo,hi)
    return type(v)=="number" and v==v and v>=lo and v<=hi and v==math.floor(v)
end
local function coord(v)
    if type(v)~="number" or v~=v or math.abs(v)>1000000 then error("invalid parking coordinate") end
    return math.floor(v+0.5)
end
local function rows(raw)
    if type(raw)~="table" then error("parking unavailable") end
    local result,n,scanned={},0,0
    for _,s in pairs(raw) do
        scanned=scanned+1
        if scanned>4096 or type(s)~="table" then error("invalid parking list") end
        if s.Term_Type==40 or s.Term_Type==72 or s.Term_Type==104 then
            if s.TO_AC~=nil and s.TO_AC~=true and s.TO_AC~=false and s.TO_AC~=0 and s.TO_AC~=1 then error("unknown TO_AC flag") end
            if s.TO_AC~=true and s.TO_AC~=1 then
                local id,p=s.Term_Index,s.vTerminalPos
                if not integer(id,0,1000000) or result[id] or type(p)~="table" then error("invalid parking identity") end
                n=n+1;if n>LIMIT then error("parking limit") end
                result[id]={id,s.Term_Type,coord(p.x),coord(p.y),coord(p.z)}
            end
        end
    end
    return result
end
local function collect(base)
    local all=rows(base:getParking(false))
    local free=rows(base:getParking(true))
    for id,s in pairs(free) do
        local a=all[id]
        if not a then error("free stand missing from catalogue") end
        for i=2,5 do if a[i]~=s[i] then error("stand geometry changed") end end
    end
    local ids={};for id in pairs(all) do ids[#ids+1]=id end;table.sort(ids)
    local out={}
    for _,id in ipairs(ids) do
        local s=all[id];s[6]=free[id] and 1 or 0
        out[#out+1]=table.concat(s,":")
    end
    return table.concat(out,"|")
end
local function adler(s)
    local a,b=1,0
    for i=1,#s do a=(a+s:byte(i))%65521;b=(b+a)%65521 end
    return string.format("%08x",b*65536+a)
end
function M.capture(base,session,sequence,site,seconds)
    if type(session)~="string" or #session~=32 or not session:match("^[a-f0-9]+$") or
        not integer(sequence,1,1000000000) or not integer(site,1,1000000) or not integer(seconds,0,999999999) then
        return nil,"invalid observation identity"
    end
    local ok,raw=pcall(collect,base)
    if not ok then return nil,tostring(raw) end
    local prefix=string.format("parking1 %s %d %d %d ",session,sequence,site,seconds)
    local lines={}
    for i=1,#raw,600 do lines[#lines+1]=prefix..(#lines+1).." "..raw:sub(i,i+599).."!" end
    lines[#lines+1]=prefix.."end "..#lines.." "..adler(raw)
    return lines
end
return M
