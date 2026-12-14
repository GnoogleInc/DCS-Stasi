-- Exercise the exact hook against a fake Saved Games filesystem and mission.
local clock=0
local calls=0
local session=string.rep('a',32)
local contents={['StasiDebug/defeat.txt']=session..'|600'}
local callback
package.loaded.lfs={writedir=function()return ''end}
DCS={isServer=function()return true end,getRealTime=function()return clock end,setUserCallbacks=function(cb)callback=cb end}
StasiDebug={defeat=function(s,t)assert(s==session and t==600);calls=calls+1;return 'defeated'end}
net={dostring_in=function(where,code)assert(where=='mission');return assert((loadstring or load)(code))()end}
local oldOpen=io.open
io.open=function(path,mode)
    if mode=='rb' and contents[path] then return {read=function()return contents[path]end,close=function()end} end
    if mode=='wb' then return {write=function()end,close=function()end} end
end
dofile('rebuild/StasiDebugHook.lua')
callback.onSimulationFrame();assert(calls==1)
clock=2;callback.onSimulationFrame();assert(calls==1)
contents['StasiDebug/defeat.txt']='invalid';clock=4;callback.onSimulationFrame();assert(calls==1)
io.open=oldOpen
print('PASS: typed defeat forwarding, retry suppression, malformed signal rejection')
