"""Offline mock tests of the actual embedded identity and placement paths."""
from pathlib import Path
import zipfile
from BuildStaticData import cut,run_lua
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
helper=cut(s,'-- AS_NATIVE_IDENTITY_BEGIN\n','-- AS_NATIVE_IDENTITY_END\n')+'-- AS_NATIVE_IDENTITY_END\n'
assert helper==(root/'Tools/NativeIdentity.lua').read_text()
body='''UnitHandler={};Config={unit_spawn_inner_radius=20};local now=0
local objects,groups={},{};local destroyed=0
local function object(id)
 return {id=id,alive=true,isExist=function(self)return self.alive end,getID=function(self)return self.id end,getLife=function(self)return self.alive and 100 or 0 end,getPlayerName=function(self)return self.player end,destroy=function(self)assert(self.alive);self.alive=false;destroyed=destroyed+1 end}
end
Unit={getByName=function(n)return objects[n]end};Group={getByName=function(n)return groups[n]end}
AS_TRACE={method=function(_,o,k,...)return o[k](o,...)end,call=function(_,f,...)return f(...)end}
local lostCount=0;local models,retiring={},{};local function lost(r,why)lostCount=lostCount+1 end
'''+helper+cut(s,'local function proxyName(r)','-- Display the shared fleet')+cut(s,'local function cleanDisplay(name,m)','local function removeDisplay(m)')+'''
local r={id='AS-001'};local name=proxyName(r);local m={r=r,unitId=11,groupId=21};local u=object(11);local g=object(21)
objects[name]=u;groups[name..'-GROUP']=g;models[name]=m
assert(AS_NATIVE_IDENTITY.resolve(Unit,name,11)==u);checkModel(r);assert(lostCount==0)
-- Same name, different generation: do not destroy or claim a replacement.
objects[name]=object(12);retiring[name]=m;cleanDisplay(name,m);assert(destroyed==0 and not retiring[name]);checkModel(r);assert(lostCount==1 and not models[name])
-- Do not destroy player-occupied aircraft.
objects[name]=u;u.player='pilot';retiring[name]=m;cleanDisplay(name,m);assert(destroyed==0 and retiring[name]);u.player=nil
-- Group cleanup, then later removal of the unit by the engine.
cleanDisplay(name,m);assert(destroyed==1 and retiring[name]);objects[name]=nil;cleanDisplay(name,m);assert(not retiring[name])
-- Reused group name with wrong ID: only the matching unit can be destroyed.
objects[name]=object(11);groups[name..'-GROUP']=object(22);retiring[name]=m;cleanDisplay(name,m);assert(destroyed==2 and groups[name..'-GROUP'].alive and not retiring[name])
-- Placement tests exercise actual embedded function. Simulate surface, height, occupancy.
local candidate={x=100,y=200};local mode='clear';local searches=0;local heights=0
mist={getRandomPointInZone=function()return candidate end,utils={makeVec2=function(p)return {x=p.x,y=p.z or p.y}end}}
land={SurfaceType={LAND=1,RUNWAY=2,WATER=3},getSurfaceType=function(p)
 if mode=='water' then return 3 end
 if mode=='runway' and p.x==60 and p.y==240 then return 2 end
 return 1 end,getHeight=function(p)assert(p.x==100 and p.y==200);heights=heights+1;return 42 end}
world={VolumeType={SPHERE=1},searchObjects=function(cats,vol,cb)
 searches=searches+1;local p=vol.params.point;assert(p.x==100 and p.y==42 and p.z==200);assert(vol.params.radius==200 or vol.params.radius==50)
 if mode=='blocked' then assert(cb({})==false)end end}
Object={Category={UNIT=1,STATIC=3}}
'''+cut(s,'    function UnitHandler.findClearPoint(','    ---@param group_name string')+'''
local z={name='zone',zone={point={x=7,y=9,z=8}}}
local p=UnitHandler.findClearPoint(z,30,200,40,true);assert(p.x==100 and p.y==200 and searches==1 and heights==1)
mode='runway';assert(UnitHandler.findClearPoint(z,3,200,40,true)==nil and searches==1)
mode='water';assert(UnitHandler.findClearPoint(z,3,200,40,true)==nil and searches==1)
mode='blocked';assert(UnitHandler.findClearPoint(z,3,200,40,true)==nil and searches==4)
local fallback=UnitHandler.findClearPoint(z,2,50);assert(fallback.x==100 and fallback.y==200)
mode='water';fallback=UnitHandler.findClearPoint(z,2,50);assert(fallback.x==7 and fallback.y==8)
mode='clear';candidate={x=100,y=17,z=200};p=UnitHandler.findClearPoint(z,1,200,40,true);assert(p.y==200 and candidate.y==17)
local output='PASS: generation-aware native lookup, replacement/occupied aircraft cleanup, missing/dead handle handling, vec3 sphere center, runway/water/occupied rejection, strict vs legacy fallback and input immutability.'
if arg then io.write(output)end;return output
'''
assert 'm.obj' not in s and 'm.group,' not in s
assert 'AS_NATIVE_IDENTITY.resolve(Group,heli_gr_name,group_id)' in s
assert 'AS_NATIVE_IDENTITY.resolve(Group,convoy_gr_name,convoy_id)' in s
assert 'AS_NATIVE_IDENTITY.resolve(Group,group_name,group_id)' in s
print(run_lua(body))
