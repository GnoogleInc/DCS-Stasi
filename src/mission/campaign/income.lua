-- Settle in mission time, carrying fractional dollars and partial periods across saves.
do
local A=Anti
local last
local function count()
    local n=0
    for _,z in ipairs(zones) do if z.side==coalition.side.BLUE then n=n+1 end end
    return n
end
function A.initIncome()
    local s=A.state
    s.income=s.income or {elapsed=0,credit=0}
    local p=s.income
    p.rate=A.config.territory_rate or 5000
    p.period=300
    p.sites=count()
    last=timer.getTime()
end
function A.incomeTick(now)
    local p=A.state.income
    if not p or not last or now<last then return end
    local dt=now-last
    last=now
    while dt>0 do
        local step=math.min(dt,p.period-p.elapsed)
        p.credit=p.credit+step*p.rate*p.sites
        p.elapsed=p.elapsed+step
        dt=dt-step
        if p.elapsed>=p.period then
            local cash=math.floor((p.credit+0.000001)/p.period)
            p.credit=math.max(0,p.credit-cash*p.period)
            p.elapsed=0
            if cash>0 then A.post(cash,'Territory','Five minutes held') end
        end
    end
    p.sites=count()
end
function A.incomeText()
    local p=A.state.income
    return string.format('%d owned sites | $%d / 5 min | payout in %ds',p.sites,p.sites*p.rate,math.ceil(p.period-p.elapsed))
end
end


