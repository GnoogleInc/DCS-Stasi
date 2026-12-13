-- Capacity-aware selection from legacy fleet.lua layout/park.
local Parking={}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p)return type(p)=="table" and finite(p.x) and finite(p.z) end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
function Parking.separated(a,b)
    return point(a) and point(b) and finite(a.rad) and finite(b.rad) and a.rad>0 and b.rad>0
        and distance(a,b)>=(a.rad+b.rad+4)^2
end
function Parking.fits(s,mode)
    return s.kind==104 or (mode=="plane" and s.kind==72) or (mode=="helicopter" and s.kind==40)
end
function Parking.choose(rows,blocks,mode,rad,clear,excluded)
    local candidates={}
    if not finite(rad) or rad<=0 then return nil end
    for _,s in ipairs(rows) do
        if point(s) and finite(s.id) and s.free and Parking.fits(s,mode) and not (excluded and excluded[s.id]) then
            local p={x=s.x,z=s.z,rad=rad}
            local ok=true
            for _,b in ipairs(blocks) do if not Parking.separated(p,b) then ok=false;break end end
            if ok then
                local cost=0
                for _,other in ipairs(rows) do
                    if other.id~=s.id and point(other) and other.free and distance(s,other)<(rad+14.6)^2 then
                        local usable=true
                        for _,b in ipairs(blocks) do
                            if not Parking.separated({x=other.x,z=other.z,rad=10.6},b) then usable=false;break end
                        end
                        if usable then cost=cost+1 end
                    end
                end
                candidates[#candidates+1]={s=s,cost=cost}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.cost~=b.cost then return a.cost<b.cost end
        -- Prefer dedicated terminals over the scarce universal stands.
        if a.s.kind~=b.s.kind then return a.s.kind<b.s.kind end
        return a.s.id<b.s.id
    end)
    for _,c in ipairs(candidates) do if clear(c.s,rad)==true then return c.s end end
end
function Parking.reserve(rows,blocks,clear)
    local keep={}
    for _,b in ipairs(blocks) do keep[#keep+1]=b end
    local function take(mode,rad)
        local s=Parking.choose(rows,keep,mode,rad,clear)
        if s then keep[#keep+1]={x=s.x,z=s.z,rad=rad} end
        return s
    end
    local large=take("large",28)
    local plane
    if not large or #rows>=6 then plane=take("plane",12) end
    return keep,{large=large,plane=plane}
end
