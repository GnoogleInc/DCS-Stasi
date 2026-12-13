-- Pure geometry and stand selection, adapted from legacy fleet.lua.
-- Native observations are supplied by an adapter; no DCS handles enter this module.
local Parking={}
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<1e9 end
local function point(p) return type(p)=="table" and finite(p.x) and finite(p.z) end
function Parking.separated(a,b)
    if not point(a) or not point(b) or not finite(a.rad) or not finite(b.rad) or a.rad<=0 or b.rad<=0 then return false end
    local dx,dz=a.x-b.x,a.z-b.z
    return dx*dx+dz*dz>=(a.rad+b.rad+4)^2
end
function Parking.fits(stand,mode)
    return stand.kind==104 or (mode=="plane" and stand.kind==72) or (mode=="helicopter" and stand.kind==40)
end
function Parking.choose(rows,blocks,mode,rad,clear)
    if not finite(rad) or rad<=0 then return nil end
    local choices={}
    for _,s in ipairs(rows) do
        if point(s) and finite(s.id) and s.free==true and Parking.fits(s,mode) then
            local p={x=s.x,z=s.z,rad=rad}
            local ok=true
            for _,b in ipairs(blocks) do if not Parking.separated(p,b) then ok=false;break end end
            if ok then choices[#choices+1]=s end
        end
    end
    table.sort(choices,function(a,b)return a.id<b.id end)
    for _,s in ipairs(choices) do
        if clear(s,rad)==true then return s end
    end
end
-- Delivery stands remain reserved even when currently empty.
function Parking.plan(rows,blocks,clear)
    local keep={}
    for _,b in ipairs(blocks) do keep[#keep+1]=b end
    local large=Parking.choose(rows,keep,"large",28,clear)
    if not large then return nil,"no large delivery stand" end
    keep[#keep+1]={x=large.x,z=large.z,rad=28}
    local small=Parking.choose(rows,keep,"plane",12,clear)
    if not small then return nil,"no second delivery stand" end
    keep[#keep+1]={x=small.x,z=small.z,rad=12}
    local display=Parking.choose(rows,keep,"plane",12,clear)
    if not display then return nil,"no independent display stand" end
    return {display=display,large=large,small=small}
end
