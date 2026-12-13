-- The campaign balance stays in state.cash. This rolling history is for display.
do
local A=Anti
local function amount(x,default)
    if type(x)=='number' and x>=0 and x<1000000000 and x==math.floor(x) then return x end
    return default
end
function A.initTreasury()
    local s=A.state
    s.treasury=s.treasury or {opening=s.cash,seq=0,totals={},entries={}}
    s.treasury.reserve=amount(A.config.cash_reserve,0)

end
function A.availableCash()
    return math.max(0,A.state.cash-amount(A.config.cash_reserve,0))
end
function A.post(value,category,reference)
    local s=A.state
    if not s.treasury then A.initTreasury() end
    local t=s.treasury
    s.cash=s.cash+value
    if value>0 and category~='Refund' then s.earned=(s.earned or 0)+value end
    t.seq=t.seq+1
    t.totals[category]=(t.totals[category] or 0)+value
    t.entries[#t.entries+1]={seq=t.seq,kind=category,ref=reference,value=value,balance=s.cash}
    if #t.entries>100 then table.remove(t.entries,1) end
    A.cargoChanged=true
end


end

