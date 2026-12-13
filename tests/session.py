from pathlib import Path
from zipfile import ZipFile
import sys
root=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(root/'tools'),str(root/'src/Tools')]
from BuildStaticData import run_lua
import session,foundation
from foundation import LOC

with ZipFile(root/'dist'/session.TARGET) as z, ZipFile(root/'dist'/foundation.TARGET) as base:
    assert z.namelist()==base.namelist()
    assert {k for k in z.namelist() if z.read(k)!=base.read(k)}=={'mission',LOC+'dictionary',LOC+'foundation.lua'}
    code='\n'.join(z.read(k).decode() for k in ('mission','warehouses',LOC+'dictionary',LOC+'mapResource'))
    script=z.read(LOC+'foundation.lua').decode()
    assert script==foundation.runtime('session.lua')
print(run_lua(code+"""
local g=mission.coalition.blue.country[1].plane.group[1]
local u=g.units[1]
assert(#g.units==1 and u.skill=='Client' and u.parking==13)
local base=warehouses.airports[g.route.points[1].airdromeId]
assert(base.coalition=='BLUE' and base.aircrafts.planes[u.type].initialAmount>0)
assert(dictionary[mission.sortie]:find('02') and mapResource.ResKey_Action_24=='foundation.lua')
local now,callback,due,menu,msg=0
local beats=0
local rosterList={}
coalition={side={BLUE=2},getPlayers=function(side)assert(side==2);return rosterList end}
missionCommands={addCommand=function(_,_,fn)menu=fn end}
timer={getTime=function()return now end,scheduleFunction=function(fn,_,t)callback=fn;due=t end}
trigger={action={outText=function(t) msg=t end}}
env={info=function(s)
    assert(not s:find('failed') and not s:find('private'))
    if s:find('heartbeat') then beats=beats+1 end
end}
local function client(n,id)
    return {getName=function()return u.name end,getTypeName=function()return u.type end,
        getPlayerName=function()return n end,getID=function()return id end}
end
local function step(list)
    rosterList=list
    assert(due>now and due<=now+2)
    now=due
    due=callback(nil,now)
end
"""+script+"""
assert(msg:find('11/11'))
local a,b=client('privateA',100),client('privateB',101)
step({a});assert(msg:find('10/11') and campaign.revision==1)
for i=1,100 do step({a}) end
step({});step({a});step({a,b});step({});step(nil);step({});step({a})
assert(campaign.revision==1 and aircraft.pilot=='privateA')
step({});step({});assert(msg:find('11/11') and campaign.revision==2)
step({a});assert(campaign.revision==3)
step({b});step({b});menu()
assert(aircraft.pilot=='privateB' and msg:find('10/11') and campaign.revision==5)
step({});step({});assert(not aircraft.pilot and campaign.revision==6)
while now<3600 do step({}) end
assert(beats==240 and campaign.cash==250000)
local s='PASS: packaged slot, checkout, transient loss, ambiguity, return, rejoin, handover, 240 heartbeats'
if arg then io.write(s) end return s
"""))
