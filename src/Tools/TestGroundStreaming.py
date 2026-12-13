"""Exercise embedded ground streaming under a deterministic mocked DCS engine."""
from pathlib import Path
import zipfile
from BuildStaticData import run_lua,cut
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
h=cut(s,'-- AS_GROUND_STREAM_BEGIN\n','-- AS_GROUND_STREAM_END\n')+'-- AS_GROUND_STREAM_END\n'
assert h==(root/'Tools/GroundStreaming.lua').read_text()
body='''Config={};ZoneTypes={SAMSITE='SAMSITE',EWSITE='EWSITE',AIRBASE='AIRBASE'}
Stocks={GroundUnits={tank={type='Tank',role='TANK'},shorad={type='Short',role='SAM_IR'},long={type='Long',role='SAM_LR',sam_parts={launcher='Long',search_radar='Radar'}},ewr={type='EWR',role='EWR'},arty={type='Arty',role='ARTILLERY'},truck={type='Truck',role='SUPPLY_TRUCK'}}}
local now=0;local id=100;local groups={};local players={};local bgroup={};local created,destroyed=0,0;local blocked=false;local failAnchors=false
local function cp(t) if type(t)~='table' then return t end local n={} for k,v in pairs(t) do n[k]=cp(v)end return n end
local function newid() id=id+1;return id end
mist={utils={deepCopy=cp},getNextGroupId=newid,getNextUnitId=newid}
country={id={CJTF_RED=81,CJTF_BLUE=80}}
timer={getTime=function()return now end};env={info=function()end};Anti={ready=true,state={hq='HQ'}};ZoneHandler={getFromName=function() return {zone={point={x=0,z=0}}}end}
Group={Category={GROUND=2,AIRPLANE=0,HELICOPTER=1,SHIP=3},getByName=function(n)return groups[n] end}
local extraUnits={}
Unit={getByName=function(n) if extraUnits[n] then return extraUnits[n] end;for _,g in pairs(groups)do for _,u in ipairs(g.units)do if u.n==n then return u end end end end}
local function unit(n,t,x,y)
 local u={n=n,t=t,x=x,y=y,id=newid(),hp=100,alive=true}
 function u:isExist()return self.alive end;function u:isActive()return true end;function u:getID()return self.id end
 function u:getName()return self.n end;function u:getPoint()return {x=self.x,y=0,z=self.y}end;function u:getVelocity()return {x=self.moving or 0,y=0,z=0}end
 function u:getTypeName()return self.t end;function u:getLife()return self.hp end;function u:getLife0()return 100 end;function u:getPlayerName()return self.pilot end
 return u
end
coalition={side={RED=1,BLUE=2,NEUTRAL=0},getPlayers=function(side) if failAnchors then error('failed scan')end return side==2 and players or {} end,getGroups=function(side,cat) if side==2 and cat==2 then return bgroup end return {} end}
function coalition.addGroup(c,cat,gt)
 assert(c==81 and cat==2,'stream spawned wrong side or category')
 assert(not groups[gt.name],'replaced live group');created=created+1
 local g={id=gt.groupId,alive=true,units={},side=1,cat=cat}
 for _,v in ipairs(gt.units)do g.units[#g.units+1]=unit(v.name,v.type,v.x,v.y)end
 function g:getID()return self.id end;function g:isExist()return self.alive end;function g:getUnits()return self.units end;function g:getCoalition()return self.side end;function g:getCategory()return self.cat end;function g:getSize()return #self.units end
 function g:destroy()assert(self.side==1 and self.cat==2);destroyed=destroyed+1;self.alive=false;groups[gt.name]=nil end
 groups[gt.name]=g;return g
end
land={SurfaceType={WATER=2,SHALLOW_WATER=3},getSurfaceType=function()return 1 end,getHeight=function()return 42 end}
Object={Category={UNIT=1,STATIC=3}}
world={VolumeType={SPHERE=1},event={S_EVENT_SHOT=1,S_EVENT_HIT=2,S_EVENT_DEAD=3,S_EVENT_KILL=4,S_EVENT_SHOOTING_START=5,S_EVENT_PLAYER_ENTER_UNIT=6},searchObjects=function(c,v,cb) assert(v.params.point.y==42);if blocked then cb({})end end}
AS_TRACE={call=function(_,f,...)return f(...)end,method=function(_,o,k,...)return o[k](o,...)end}
'''+(root/'Tools/SharedRuntime.lua').read_text()+h+'''
local S=AS_GROUND_STREAM
assert(S.config.allowSleep==false)
S.config.allowSleep=true -- exercise legacy retirement path only in this offline test
local z={side=1,zone_type='STRONGPOINT',linked_groups={},_redRegular={}}
local function gt(n,t,x)return {name=n,groupId=newid(),units={{name=n..'_u',type=t,x=x,y=0,unitId=newid()}}}end
local function add(z,n,t,x)local g=gt(n,t,x);assert(S.register(z,g,81,'primary'));z.linked_groups[#z.linked_groups+1]=n;z._redRegular[n]=true;return g end
local tank=add(z,'tank','Tank',100000);local short=add(z,'short','Short',100000)
assert(S.radius(tank,z)==33000 and S.radius(short,z)==45000)
local sam={side=1,zone_type='SAMSITE',sam_classification='LONGRANGE',linked_groups={},_redRegular={}}
local battery=gt('battery','Long',300000);battery.units[2]={name='radar',type='Radar',x=300010,y=0}
assert(S.register(sam,battery,81,'primary') and S.radius(battery,sam)==205000)
assert(not S.register({side=2},gt('blue','Tank',0),80,'primary'))
assert(not S.register(z,gt('blue-country','Tank',0),80,'primary'))
assert(not S.register(z,gt('unknown','Unknown',0),81,'primary'))
assert(not S.register(z,gt('ewr','EWR',0),81,'primary'))
assert(not S.register(z,gt('arty','Arty',0),81,'primary'))
local function tick(t)now=t;S.tick(t)end
tick(1);assert(created==0 and S.summary().dormant==4)
players={unit('pilot','Airplane',60000,0)};tick(3);assert(groups.short and not groups.tank and not groups.battery)
players[1].x=80000;tick(5);assert(groups.tank and not groups.battery)
-- Moving out of range doesn't instantly remove groups; combat pins a group.
S.event({id=world.event.S_EVENT_SHOT,initiator=groups.short.units[1]});players={};tick(10);tick(190);assert(not groups.tank and groups.short and destroyed==1 and S.dormantCount(z,'tank')==1)
-- Blocked placement defers without dropping a virtual defender.
players={unit('pilot','Airplane',100000,0)};blocked=true;tick(210);assert(not groups.tank and S.hasDormant(z));blocked=false;tick(232);assert(groups.tank and groups.battery and #groups.battery.units==2)
-- Native damage prevents unloading even if no event was delivered.
groups.tank.units[1].hp=90;players={};tick(240);tick(430);assert(groups.tank and groups.short and not groups.battery)
-- Dead active group must not come back.
groups.tank:destroy();tick(432);players={unit('pilot','Airplane',100000,0)};tick(434);assert(not groups.tank and S.dormantCount(z,'tank')==nil)
-- Friendly AI, even with no players, activates targets. A zone pin prevents unload.
players={};bgroup={{isExist=function()return true end,getUnits=function()return {unit('blueai','Tank',150000,0)}end}}
tick(436);assert(groups.battery);S.pinZone(sam);bgroup={};tick(650);assert(groups.battery)
-- Native restore only resurrects virtual definitions, and duplicate names never replace a live group.
local saved={};S.snapshot(sam,saved);assert(#saved.streamGround==0)
local other={side=1,zone_type='STRONGPOINT',linked_groups={},_redRegular={}};add(other,'other','Tank',900000);local row={};S.snapshot(other,row);assert(#row.streamGround==1 and row.regularNames[1]=='other');S.forgetZone(other);assert(not S.hasDormant(other));S.restore(other,row);assert(S.hasDormant(other) and other.linked_groups[1]=='other')
-- Failed scan loads conservatively and never unloads. Side flip forgets the virtual record.
failAnchors=true;tick(652);assert(groups.other);other.side=2;tick(654);assert(groups.other and not S.hasDormant(other))
-- A different native group occupying the logical name must never be adopted or destroyed.
failAnchors=false;players={unit('pilot','Airplane',500000,0)}
local collisionZone={side=1,zone_type='STRONGPOINT',linked_groups={},_redRegular={}}
local template=add(collisionZone,'collision','Tank',500000)
local unrelated=coalition.addGroup(81,2,gt('collision','Truck',510000))
tick(700);assert(groups.collision==unrelated and S.dormantCount(collisionZone,'collision')==1)
unrelated:destroy();extraUnits.collision_u=unit('collision_u','Friendly',510000,0);tick(722)
assert(not groups.collision and S.dormantCount(collisionZone,'collision')==1 and extraUnits.collision_u.alive)
extraUnits.collision_u=nil;tick(744);assert(groups.collision and groups.collision~=unrelated and S.dormantCount(collisionZone,'collision')==nil)
-- A failed destruction must not restore an uncertain group, even if the engine removed it.
local g=groups.collision;local nativeDestroy=g.destroy
g.destroy=function(self) nativeDestroy(self);error('uncertain native destruction') end
players={};tick(750);tick(940);assert(not groups.collision);tick(942)
players={unit('pilot','Airplane',500000,0)};tick(944);assert(not groups.collision and S.dormantCount(collisionZone,'collision')==nil)
-- An invalid event initiator must not suppress pinning of a valid target.
add(collisionZone,'hitTarget','Tank',500000);tick(946);assert(groups.hitTarget)
S.event({id=world.event.S_EVENT_HIT,initiator={isExist=function()error('invalid event object')end},target=groups.hitTarget.units[1]})
players={};tick(950);tick(1140);assert(groups.hitTarget,'target not pinned')
-- Production: one-way activation preserves native ammo and state after leaving range.
S.config.allowSleep=false;players={unit('pilot','Airplane',500000,0)};add(collisionZone,'oneWay','Tank',500000);tick(1142);assert(groups.oneWay)
players={};tick(1144);tick(1400);assert(groups.oneWay)
add(collisionZone,'farAway','Tank',950000);tick(1402);assert(not groups.farAway);S.pinAll();tick(1404);assert(groups.farAway)
AS_ISOLATE_NO_STREAM=true;assert(not S.register(z,gt('noStream','Tank',900000),81,'primary'))
local out='PASS: RED-ground-only registration, range classes, intact battery, BLUE AI proximity, no-player HQ, hysteresis, shot/damage protection, blocked retry, dead-group removal, attack pin, save/restore, fail-open, ownership guard, name collision, uncertain destruction and invalid event participant.'
if arg then io.write(out)end;return out
'''
assert 'if deferred or (grp and grp:getUnit(1)) then' in s
assert 'if dormant then units_count=units_count+dormant' in s
assert 'if dormant then n=n+dormant' in s
assert 'AS_GROUND_STREAM.restore(zone,saved_zone)' in s
assert 'z.streamGround,z.regularNames=nil,nil' in s
print(run_lua(body))
