from pathlib import Path
import sys
root=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(root/'tools'),str(root/'src/Tools')]
from BuildStaticData import run_lua
import foundation
print(run_lua("""
local callback,menu,last
local messages=0
timer={getTime=function()return 0 end,scheduleFunction=function(fn,_,t)
    assert(not callback and t==15);callback=fn end}
missionCommands={addCommand=function(_,_,fn)menu=fn end}
trigger={action={outText=function(t)last=t end}}
env={info=function(t)assert(t:find('STASI%-01a'));messages=messages+1 end}
"""+foundation.runtime()+"""
assert(last:find('11/11') and campaign.cash==250000)
local now=15
for i=1,240 do now=callback(nil,now) end
assert(messages==240 and now==3615)
local function apply(id,kind,pilot,frame,rev)
    return Campaign.apply(campaign,{id=id,kind=kind,pilot=pilot,airframe=frame,expected=rev})
end
local f='AS-001'
assert(apply('1','checkout','A',f,0)==1)
assert(apply('1','checkout','A',f,0)==1)
assert(not apply('1','return','A',f,0))
assert(not apply('2','checkout','B',f,1))
assert(not apply('3','checkout','A','AS-002',1))
assert(not apply('4','return','B',f,1))
assert(not apply('5','return','A',f,0))
assert(not apply('6','checkout','B','bad',1))
assert(not Campaign.apply(campaign,{}))
menu();assert(last:find('10/11') and campaign.revision==1)
assert(apply('7','return','A',f,1)==2)
assert(apply('1','checkout','A',f,0)==1)
menu();assert(last:find('11/11') and campaign.revision==2 and campaign.cash==250000)
local out='PASS: 240 simulated callbacks, status, exclusive checkout, replay, conflicts and return'
if arg then io.write(out) end;return out
"""))

# Exercise the packaged startup path, including resource lookup and trigger code.
from zipfile import ZipFile
with ZipFile(root/'dist'/foundation.TARGET) as z:
    assert len(z.namelist())==7 and z.testzip() is None
    code='\n'.join(z.read(k).decode() for k in ('mission','warehouses','l10n/DEFAULT/mapResource','l10n/DEFAULT/dictionary'))
    script=z.read('l10n/DEFAULT/foundation.lua').decode()
    assert script==foundation.runtime()
print(run_lua(code+'\nlocal script=[==['+script+']==]\n'+"""
assert(mission.theatre=='Syria' and next(mission.triggers.zones)==nil)
for _,side in pairs(mission.coalition) do
    for _,country in pairs(side.country) do
        for _,v in pairs(country) do assert(type(v)~='table' or not v.group) end
    end
end
assert(next(warehouses.warehouses)==nil)
local count=0
for _,a in pairs(warehouses.airports) do
    count=count+1
    assert(not a.dynamicSpawn and not a.dynamicCargo)
end
assert(count==224 and dictionary[mission.sortie]:find('01a'))
local t=mission.trig
assert(#mission.trigrules==1 and #t.actions==1 and not next(t.func))
local calls=0
function getValueResourceByKey(k) return mapResource[k] end
function a_do_script_file(name)
    assert(name=='foundation.lua')
    calls=calls+1
    assert(load(script))()
end
missionCommands={addCommand=function() end}
timer={getTime=function()return 0 end,scheduleFunction=function()end}
trigger={action={outText=function(msg)assert(msg:find('Foundation 01a')) end}}
t.conditions[1]=assert(load(t.conditions[1]))
t.actions[1]=assert(load(t.actions[1]))
assert(load(t.funcStartup[1]))()
assert(calls==1)
local out='PASS: empty Syria mission, 224 airports, packaged startup invoked once'
if arg then io.write(out) end return out
"""))
