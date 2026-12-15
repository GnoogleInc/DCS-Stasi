local M=dofile('native/parking_schedule.lua')
local S=string.rep('a',32)
local T=string.rep('b',32)
local calls,lines,checks=0,{},0
local fail=false
local producer={capture=function(base,session,seq,site,seconds)
    calls=calls+1
    assert(site==131)
    if fail then error('fixture') end
    return {session..':'..seq..':'..seconds}
end}
local function check(x) checks=checks+1;assert(x,'check '..checks) end
local poll=M.new(producer,function(line) lines[#lines+1]=line end)
check(poll({},S,0,0,false)=='skipped' and calls==0)
check(poll({},S,1,1,true)=='reported' and calls==1 and lines[1]==S..':1:1')
check(poll({},S,15,15,true)=='skipped' and calls==1)
check(poll({},S,16,16,true)=='reported' and lines[2]==S..':2:16')
check(poll({},S,100,100,true)=='reported' and calls==3)
check(poll({},S,100,100,true)=='skipped' and calls==3)
fail=true
check(poll({},S,115,115,true)=='unavailable' and lines[4]:match(' 4 131 115 invalid$'))
check(poll({},S,116,116,true)=='skipped' and calls==4)
fail=false
check(poll({},T,0,0,true)=='reported' and lines[5]==T..':1:0')
check(poll({},T,1,1,false)=='skipped')
check(poll({},T,0,0,true)=='clock')
check(poll({},S,2,2,true)=='stopped')
local bad=M.new(producer,function() error('fixture') end)
check(bad({},S,0,0,true)=='emit_failed')
check(bad({},S,15,15,true)=='stopped')
local invalid=M.new(producer,function() end)
check(invalid({},'bad',0,0,true)=='invalid')
check(invalid({},S,15,15,true)=='stopped')
local reservations=M.reservations(function(line) lines[#lines+1]=line end)
check(reservations(S,0,0,{1,2,3},{large={id=1},plane={id=2}}))
check(lines[#lines]:match(' 1 131 0 3 1 2$'))
check(not reservations(S,1,1,{},{}))
check(not reservations(S,15,15,{1},{large={id=1},plane={id=1}}))
check(lines[#lines]:match(' 2 131 15 invalid$'))
check(reservations(S,30,30,{},{}))
check(lines[#lines]:match(' 3 131 30 0 %- %-$'))
print(checks..' parking sampler checks passed')
