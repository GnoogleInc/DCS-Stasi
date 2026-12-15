"""Offline generated scene integration and mocked dynamic lifecycle."""
import sys
import unittest
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'rebuild'))
import release
import world04
import site_scenery

MOCK=r'''
local garrison={}
local territoryMap={sites={{id=1,kind="outpost",owner="red",x=0,z=0,radius=600}}}
local function finite(n)return type(n)=="number" and n==n end
local function distance(a,b)return (a.x-b.x)^2+(a.z-b.z)^2 end
local function clear()return true end
local function log()end
local function warn()end
function garrison.inside(s,p)return distance(s,p)<(s.radius-25)^2 end
function garrison.clearField()return true end
world={getAirbases=function()return {}end}
land={getHeight=function()return 0 end,getSurfaceType=function()return 1 end}
local objects={}
StaticObject={getByName=function(n)return objects[n]end}
coalition={side={NEUTRAL=0},getCountries=function()return {82}end}
country={id={CJTF_RED=1,CJTF_BLUE=2}}
function coalition.addStaticObject(id,data)
    assert(id==82 and data.category=="Fortifications")
    assert(not objects[data.name])
    local o={life=100}
    function o:isExist()return true end
    function o:getLife()return self.life end
    function o:destroy()objects[data.name]=nil end
    objects[data.name]=o
    return o
end
'''
CHECK=r'''
local site=territoryMap.sites[1]
local p=garrison.scenePlan(site,0)
assert(p and #p.props>=4)
local seen={}
for _,slot in ipairs(p.props) do
    assert(not seen[slot.name]);seen[slot.name]=true
    assert(garrison.inside(site,slot))
end
local placed={}
for i=1,14 do
    local q=garrison.scenePosition({site=site},i,i%2==0 and "Infantry AK" or "BTR-80",placed,{}, {},0)
    assert(q);placed[#placed+1]=q
    for _,slot in ipairs(p.props) do assert(distance(q,slot)>slot.rad^2) end
end
local players={{point={x=0,z=0}}}
for t=0,30,2 do garrison.sceneTick(players,t,true) end
for _,slot in ipairs(p.props) do assert(objects[slot.name]) end
local first=p.props[1]
objects[first.name].life=0
garrison.sceneTick(players,35,true)
assert(first.dead)
for t=40,170,2 do garrison.sceneTick({},t,true) end
assert(not next(objects) and not p.active)
for t=180,210,2 do garrison.sceneTick(players,t,true) end
assert(not objects[first.name])
for i=2,#p.props do assert(objects[p.props[i].name]) end
land.getSurfaceType=function()return 2 end
assert(not garrison.scenePlan({id=2,kind="oil",owner="red",x=0,z=0,radius=600},220))
'''

class Scene(unittest.TestCase):
    def test_generated(self):
        with zipfile.ZipFile(release.MISSION) as z:
            raw=world04.patch_runtime(z.read(release.SCRIPT))
        self.assertEqual(raw.count(b'function garrison.scenePoll('),1)
        self.assertIn(b'pcall(garrison.scenePosition,r,i,kind,placed,rs,ps,now)',raw)
        self.assertIn(b'if not sceneOK or not p then p=garrison.position',raw)
        self.assertIn(b'garrison.sceneTick(players,now,safe and not busy',raw)
        self.assertRaises(ValueError,site_scenery.patch_runtime,b'not a mission')

    def test_heading_is_scoped_to_garrison(self):
        # The enemy counterattack runtime also uses the same heading/skill
        # suffix. Do not rewrite its unit heading or refer to a missing p.
        counter=(ROOT/'rebuild/lua/enemy_counter.lua').read_bytes()
        foundation=release.RUNTIME.read_bytes()
        hook=b'        if enemyAir.deliveryPoll(players,now,safe and not busy and now>=pauseSyncUntil) then busy=true end'
        raw=foundation+b'\n'+counter+b'\n'+hook
        patched=site_scenery.patch_runtime(raw)
        self.assertIn(counter,patched)
        self.assertEqual(patched.count(b'units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=p.heading or 0,skill="Average",playerCanDrive=false}'),1)
        self.assertNotIn(b'units[#units+1]={name=unit,type=kind,x=p.x,y=p.z,heading=0,skill="Average",playerCanDrive=false}',patched)

    @unittest.skipUnless(shutil.which('texlua'),'texlua required')
    def test_native_mock(self):
        with tempfile.TemporaryDirectory() as tmp:
            file=Path(tmp)/'scene.lua'
            manager=(ROOT/'rebuild/lua/ground_manager.lua').read_text()
            file.write_text(MOCK+'\nlocal Fleet={}\n'+manager+'\n'+site_scenery.SOURCE.read_text()+CHECK)
            run=subprocess.run(['texlua',str(file)],capture_output=True)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr)

if __name__=='__main__':
    unittest.main()
