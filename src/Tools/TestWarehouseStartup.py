"""Offline exact distribution parity, bounded startup slices and native-restore delta."""
from pathlib import Path
import zipfile
from BuildStaticData import run_lua,cut
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
body='''
coalition={side={BLUE=2,RED=1,NEUTRAL=0}}
ZoneTypes={AIRBASE=1}; Config={warehouse_supply_distribution={tier_1=.15,tier_2=.25,tier_3=.30,tier_4=.30},red_stock_multiplier=1.7}
WarehouseManager={AircraftStockTypes={2},StockTypeContents={[3]={1,2,1}}}
function WarehouseManager:getStockScale() return 1.5 end
function WarehouseManager:generateStock(st,side)local t={};for i=1,229 do t['w'..i]=i%10+1 end;return t end
function WarehouseManager:generateAircraftStock(st,side)local t={};for i=1,85 do t['a'..i]=i%5+1 end;return t end
utils={tableContains=function(t,v)for _,x in pairs(t)do if x==v then return true end end return false end,coalitionToString=tostring}
MissionLogger={info=function()end};trigger={action={outTextForCoalition=function()end}}
local stocks,epoch,ops,airOps,batches,limit,marks,active={},0,0,0,0,math.huge,{},false
local function copy(t)local v={};for k,x in pairs(t)do v[k]=type(x)=='table' and copy(x) or x end;return v end
local function warehouse(base)
 local currentEpoch=epoch
 return {addItem=function(_,id,n)assert(epoch==currentEpoch,'stale warehouse');ops=ops+1;local t=stocks[base];t[id]=(t[id] or 0)+n end,
 getInventory=function()assert(epoch==currentEpoch);return copy(stocks[base]) end,
 setItem=function(_,id,n)assert(epoch==currentEpoch);ops=ops+1;for _,cat in pairs(stocks[base])do if type(cat)=='table' and cat[id]~=nil then cat[id]=n;return end end;stocks[base].weapon[id]=n end}
end
Airbase={getByName=function(name)if stocks[name] then return {getWarehouse=function()return warehouse(name) end} end end}
Anti={redBatch=function()batches=batches+1;return true end,redAircraft=function(side,w,id,n)airOps=airOps+1;n=math.min(n,limit);limit=limit-n;if n>0 then w:addItem(id,n)end end}
AS_TRACE={method=function(_,obj,method,...)return obj[method](obj,...)end,pcall=function(_,fn,...)return pcall(fn,...)end,mark=function(_,label,detail)marks[#marks+1]=label..' '..detail end}
'''
body+=cut(s,'    function WarehouseManager:clearWarehouse','    ---@param airbase_name string\n    ---@param side coalition.side\n    ---@param stock_types StockTypes[]')
body+=(root/'Tools'/'LegacySupplyDistribution.lua').read_text()+'\nlocal legacy=WarehouseManager.handleIncomingSupplies\n'
body+=cut(s,'    function WarehouseManager:handleIncomingSupplies','    ---@param airbase_coalition')
body+='''
local function equal(a,b)for k,v in pairs(a)do if type(v)=='table' then assert(type(b[k])=='table');equal(v,b[k])else assert(v==b[k],tostring(k)..' differs')end end;for k in pairs(b)do assert(a[k]~=nil)end end
local function reset(levels,budget)
 stocks={};zones={};epoch=0;ops=0;airOps=0;batches=0;limit=budget
 for i,l in ipairs(levels)do local name='base'..i;stocks[name]={};zones[#zones+1]={side=1,zone_type=1,airbase_name=name,level=l}end
 zones[#zones+1]={side=2,zone_type=1,airbase_name='blue',level=1};stocks.blue={}
end
local cases,maxSlice=0,0
for _,levels in ipairs({{1,2,3,4},{1,1,1,4},{2,2},{4},{}})do
 for _,budget in ipairs({math.huge,30,0})do
  reset(levels,budget);legacy(WarehouseManager,1,{3});local expected=copy(stocks);local oldops,oldair,oldbatches=ops,airOps,batches
  reset(levels,budget);WarehouseManager:handleIncomingSupplies(1,{3});equal(expected,stocks);assert(oldops==ops and oldair==airOps and oldbatches==batches)
  reset(levels,budget);local prior=0;local yields=0
  local co=coroutine.create(function()WarehouseManager:handleIncomingSupplies(1,{3},function(label)coroutine.yield(label)end)end)
  while coroutine.status(co)~='dead' do
   local ok,msg=coroutine.resume(co);assert(ok,msg)
   local n=ops-prior;assert(n<=64,'burst exceeded 64');maxSlice=math.max(maxSlice,n);prior=ops;epoch=epoch+1;yields=yields+1
  end
  equal(expected,stocks);assert(oldops==ops and oldair==airOps and oldbatches==batches);cases=cases+1
 end
end
reset({1},math.huge);WarehouseManager:handleIncomingSupplies(2,{3});assert(ops==0 and batches==0)
-- Native restore preserves matching entries, changes differences, leaves omitted fields and liquids untouched.
stocks.base1={weapon={a=4,b=5,c=0,d=7},aircraft={h=3},liquids={fuel=20}};ops=0
local w=warehouse('base1');local written,skipped=WarehouseManager:restoreNativeStock(w,{weapon={a=4,b=2,c=0,new=9},aircraft={h=3},liquids={fuel=0}})
assert(written==2 and skipped==3 and ops==2);assert(stocks.base1.weapon.b==2 and stocks.base1.weapon.new==9 and stocks.base1.weapon.d==7 and stocks.base1.liquids.fuel==20)
-- Unsupported inventory read falls back to writes rather than dropping stock.
local saved=w.getInventory;w.getInventory=function()error('unsupported')end;ops=0
written,skipped=WarehouseManager:restoreNativeStock(w,{weapon={a=4,b=2}});assert(written==2 and skipped==0 and ops==2);w.getInventory=saved
-- Clear known zero stock without writes; keep aircraft menu intact.
stocks.base1={weapon={a=5,b=0},aircraft={h=3},liquids={fuel=0}};ops=0
WarehouseManager:clearWarehouse('base1',true);assert(ops==1 and stocks.base1.weapon.a==0 and stocks.base1.aircraft.h==3)
local output='PASS: '..cases..' staged/unstaged distribution parity cases (all/missing tiers, unlimited/limited/empty budgets), max slice '..maxSlice..', fresh handles, native restore delta, failed inventory fallback, zero-write skip.'
if arg then io.write(output)end;return output
'''
print(run_lua(body))
