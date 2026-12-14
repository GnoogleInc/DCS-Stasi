"""Expanded native warehouse mock and host wire regression. No DCS needed."""
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1] / 'rebuild'))
import warehouse_catalog as w
import inventory05 as inv
import territory06
import freight_prices
import release
from world04 import finite_munition_warehouses


MOCK = r'''
local missing=depot.items[1]
local shell="weapons.shells.mock"
local tank="weapons.droptanks.mock"
local unpriced="weapons.missiles.mock"
local pod="weapons.containers.Damocles"
local rocket="weapons.containers.LAU-68_rocket"
local map={[shell]={},[tank]={},[unpriced]={},[pod]={},[rocket]={}}
for i,item in ipairs(depot.items) do if i~=1 then map[item]={} end end
Warehouse={getResourceMap=function()return map end}
local function warehouse(values)
    local w={values=values,writes=0,adds=0}
    function w:getInventory() return {weapon=self.values} end
    function w:getItemCount(item) return self.values[item] or 0 end
    function w:setItem(item,n) self.values[item]=n;self.writes=self.writes+1 end
    function w:addItem(item,n) self.values[item]=(self.values[item] or 0)+n;self.adds=self.adds+1 end
    return w
end
local main=warehouse({[unpriced]=9})
local other=warehouse({[depot.items[4]]=17})
local b={getWarehouse=function()return main end}
local secondary={getWarehouse=function()return other end,getCoalition=function()return 2 end}
Airbase={getByName=function(name)assert(name=="Test Field");return secondary end}
world={getAirbases=function()return {b,secondary} end}
local initial={}
for i=1,#depot.items do initial[i]=i==4 and 160 or i==1 and 5 or 0 end
depot.desired=initial
depot.sync(b,1,true)
assert(depot.ready and not depot.blocked and depot.mask:sub(1,1)=="0")
assert(main.values[missing]==nil and depot.stock[1]==5)
assert(main.values[unpriced]==0 and main.values[shell]==100000 and main.values[tank]==1000)
assert(main.values[pod]==1000 and main.values[rocket]==nil)
assert(depot.stock[4]==160 and depot.secondary[2].stock[4]==17)
main.values[depot.items[4]]=150
other.values[depot.items[4]]=10
main.values[shell]=2
depot.sync(b,62,true)
assert(depot.stock[4]==150 and depot.secondary[2].stock[4]==10 and main.values[shell]==100000)
local cargo={}
for i=1,#depot.items do cargo[i]=i==4 and 2 or 0 end
local flight={id="paid",cargo=cargo}
assert(depot.deliver(b,flight,63) and depot.stock[4]==152 and main.adds==1)
assert(not depot.deliver(b,flight,64) and main.adds==1)
local bad={}
for i=1,#depot.items do bad[i]=i==1 and 1 or i==4 and 1 or 0 end
assert(not depot.deliver(b,{id="bad",cargo=bad},65) and main.adds==1)
local wire=depot.snapshot()
local stock,sites=depot.parseSnapshot(wire,territoryCapture.captured)
assert(stock[4]==152 and sites[2].stock[4]==10)
assert(not depot.parseSnapshot(wire.."|2:"..table.concat(stock,":"),territoryCapture.captured))
assert(not depot.parseSnapshot(wire,{}))
depot.desired=stock;depot.secondary=sites;depot.stock=nil;depot.ready=false
main.values[depot.items[4]]=1000
other.values[depot.items[4]]=1000
depot.sync(b,66,true)
assert(main.values[depot.items[4]]==152 and other.values[depot.items[4]]==10 and main.adds==1)
assert(not depot.parse("1:2:3") and not depot.parse("1::2:3"))
print("Expanded native mock passed")
'''


class GeneratedWarehouse(unittest.TestCase):
    def test_generated_module(self):
        with zipfile.ZipFile(release.MISSION) as z:
            raw=z.read(release.SCRIPT)
        source=w.patch_runtime(raw).decode('utf8')
        self.assertIn('depot.parseSnapshot(inventory,restoredCaptures)',source)
        self.assertIn('..depot.snapshot()',source)
        self.assertIn('native item unavailable',source)
        self.assertNotIn('__ITEMS__',source)
        self.assertRaises(ValueError,w.patch_runtime,b'not a mission')

    def test_stock_and_wire(self):
        w.validate_catalog(w.CONFIG)
        freight_prices.check_catalog(w.CONFIG)
        opening=inv.stock_for(dict(fleet='new',orders=[]))
        self.assertEqual(sum(opening.values()),5496)
        self.assertEqual(len(opening),52)
        previous={k:v for k,v in opening.items() if k not in ('w_aim_9j','w_mk_82snakeye')}
        self.assertEqual(inv.validate_stock(previous),opening)
        legacy=inv.stock_for(dict(inventory={'aim120':3,'aim9x':4,'gbu12':5,'mk82':6},orders=[]))
        self.assertEqual(sum(legacy.values()),18)
        self.assertEqual(legacy['vikhr'],0)
        self.assertEqual(inv.parse(inv.counts(opening)),opening)
        report,missing=inv.parse_report(inv.counts(opening)+'|'+'0'+'1'*(len(w.KEYS)-1))
        self.assertEqual(report,opening)
        self.assertEqual(missing,{w.KEYS[0]})
        self.assertRaises(RuntimeError,w.require_ready,report,missing,{w.KEYS[0]:1})
        site=next(s for s in territory06.SITES if s['kind']=='airbase' and s['owner']=='red')
        ident=str(site['id'])
        territory=territory06.opening()
        self.assertRaises(ValueError,inv.validate_sites,{ident:legacy},territory)
        territory[ident]='blue'
        sites=inv.validate_sites({ident:legacy},territory)
        self.assertEqual(inv.parse_snapshot(inv.snapshot_wire(opening,sites)),(opening,sites))
        self.assertRaises(ValueError,inv.parse_snapshot,inv.snapshot_wire(opening,sites)+'|'+ident+':'+inv.counts(legacy))

    def test_native_flags(self):
        raw=b'["unlimitedMunitions"] = true, ["unlimitedFuel"] = false,'
        expected=b'["unlimitedMunitions"] = false, ["unlimitedFuel"] = true,'
        self.assertEqual(finite_munition_warehouses(raw),expected)
        self.assertRaises(ValueError,finite_munition_warehouses,b'no flags')

    @unittest.skipUnless(shutil.which('texlua'),'texlua required')
    def test_native_mock(self):
        prefix='local debugSession="test"\nlocal function log(s) end\nlocal function warn(s) end\nlocal BLUE=2\nlocal territoryCapture={captured={[2]=true},byId={[2]={kind="airbase"}}}\nlocal garrison={airbases={[2]="Test Field"}}\n'
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)/'depot.lua'
            path.write_text(prefix+w.runtime_block()+MOCK,encoding='utf8')
            run=subprocess.run(['texlua',str(path)],capture_output=True)
            self.assertEqual(run.returncode,0,run.stdout+run.stderr)


if __name__ == '__main__':
    unittest.main()
