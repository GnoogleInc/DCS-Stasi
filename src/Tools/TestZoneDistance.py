from pathlib import Path
import zipfile
from BuildStaticData import cut,run_lua
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
new=cut(s,'    function ZoneHandler:getClosestZone','    ---@param point vec3|vec2')
old=new.replace('if allow_discovered and (side == current_zone.side or side == -1) then','if allow_discovered then').replace('if distance < closestDistance then','if distance < closestDistance and (side == current_zone.side or side == -1) then')
assert old!=new
body='''ZoneHandler={};coalition={side={RED=1,BLUE=2}};utils={tableContains=function(t,v)for _,x in pairs(t)do if x==v then return true end end return false end};local calls=0;mist={utils={get2DDist=function(a,b)calls=calls+1;return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)end}}
'''+old+'\nlocal legacy=ZoneHandler.getClosestZone\n'+new+'''
local cases,saved=0,0
zones={};stats={blue_discovered_zones={},red_discovered_zones={}}
for i=1,201 do local n='zone'..i;zones[i]={name=n,side=i%3,zone_type=i%4,zone={point={x=i%10,z=i%20}}};if i%2==0 then table.insert(stats.blue_discovered_zones,n)end;if i%3==0 then table.insert(stats.red_discovered_zones,n)end end
for _,self in ipairs(zones)do for _,side in ipairs({-1,0,1,2})do for _,disc in ipairs({false,true})do for _,types in ipairs({false,{1,2},{}})do
 calls=0;local a,b=legacy(self,side,{'zone1','zone7'},types or nil,disc);local before=calls;calls=0;local c,d=ZoneHandler.getClosestZone(self,side,{'zone1','zone7'},types or nil,disc);assert(a==c and b==d);assert(calls<=before);saved=saved+before-calls;cases=cases+1
end end end end
local output='PASS: '..cases..' nearest-zone parity cases, including ties/discovery/type/side filters; '..saved..' unnecessary distance calculations avoided in fixture.';if arg then io.write(output)end;return output
'''
print(run_lua(body))
