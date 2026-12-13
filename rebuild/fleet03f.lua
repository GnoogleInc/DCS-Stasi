-- Pure session fleet. Adapted from legacy fleet.lua's serial records.
local Fleet={}
local opening={["A-10A"]=4,["AH-64D_BLK_II"]=2,["C-130J-30"]=1,["MiG-21Bis"]=4,["Su-25T"]=4}
local function add(s,kind)
    s.next=s.next+1
    local r={id=string.format("AS-%03d",s.next),kind=kind,state="available"}
    s.records[#s.records+1]=r;s.types[kind]=true
    return r
end
function Fleet.new()
    local s={records={},types={},receipts={},next=0}
    local kinds={}
    for k in pairs(opening) do kinds[#kinds+1]=k end
    table.sort(kinds)
    for _,k in ipairs(kinds) do for i=1,opening[k] do add(s,k) end end
    return s
end
function Fleet.credit(s,receipt,kind)
    if type(receipt)~="string" or #receipt==0 or #receipt>128 or type(kind)~="string" or
        #kind==0 or #kind>80 or not kind:match("^[%w _/%-%.]+$") then return nil,"invalid" end
    local prior=s.receipts[receipt]
    if prior then
        if prior.kind~=kind then return nil,"conflict" end
        return prior,"replay"
    end
    local r=add(s,kind);s.receipts[receipt]=r
    return r,"accepted"
end
function Fleet.claim(s,kind,key)
    for _,r in ipairs(s.records) do
        if r.key==key and r.state=="occupied" then
            if r.kind~=kind then return nil,"identity conflict" end
            return r,"existing"
        end
    end
    for _,r in ipairs(s.records) do
        if r.kind==kind and r.state=="available" then
            r.state="occupied";r.key=key;r.missing=0;return r,"claimed"
        end
    end
    return nil,"no stock"
end
function Fleet.release(r,key)
    if r.state~="occupied" or r.key~=key then return false end
    r.state="available";r.key=nil;r.missing=nil
    return true
end
function Fleet.loss(r)
    if r.state=="lost" then return false end
    r.state="lost";r.key=nil;r.missing=nil
    return true
end
function Fleet.counts(s)
    local stock={};for k in pairs(s.types) do stock[k]=0 end
    local summary={available=0,occupied=0,held=0,lost=0,parked=0,removed=0}
    for _,r in ipairs(s.records) do
        summary[r.state]=summary[r.state]+1
        if r.state=="available" then
            stock[r.kind]=stock[r.kind]+1
            if r.display and r.display.phase=="visible" then summary.parked=summary.parked+1 end
        end
    end
    return stock,summary
end
