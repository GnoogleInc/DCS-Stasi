"""Exercise actual warehouse startup polling with a native API fixture."""
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
source=(ROOT/'rebuild/lua/warehouse_catalog.lua').read_bytes()
a=source.index(b'function depot.sync(b,now,force)')
b=source.index(b'function depot.deliver(',a)
fixture=b'''
local depot,mode,reads,writes,lookups,warnings,logs
local debugSession="fixture"
local function warn(s) warnings[#warnings+1]=s end
local function log(s) logs[#logs+1]=s end
local warehouse={}
local base={getWarehouse=function()
    lookups=lookups+1
    if mode=="throw" then error("not registered") end
    if mode~="absent" then return warehouse end
end}
local function reset(m)
    mode=m;reads=0;writes=0;lookups=0;warnings={};logs={}
    depot={desired={4},last=-100,ready=false,blocked=false}
    depot.initSupport=function() depot.support={true};depot.mask="1" end
    depot.read=function() reads=reads+1;return {writes==0 and 0 or 4} end
    depot.prepareWarehouse=function() end
    depot.restoreCounts=function()
        writes=writes+1
        if mode=="write_error" then error("readback failed") end
    end
    depot.service=function() end
    depot.serviceAll=function() end
    depot.auditStep=function() end
    depot.syncSecondary=function() end
end
reset("absent")
'''
# reset replaces the table, so keep the actual method across fixtures.
checks=b'''
local sync=depot.sync
local function setup(m) reset(m);depot.sync=sync end
local n=0
local function check(ok) n=n+1;assert(ok,"check "..n) end
for _,m in ipairs({"absent","throw"}) do
    setup(m);depot.sync(base,0,false)
    check(not depot.blocked and not depot.ready and writes==0 and reads==0)
    check(lookups==1 and #warnings==1 and #logs==0)
    depot.sync(base,2,false);check(lookups==1)
    mode="ready";depot.sync(base,10,false)
    check(depot.ready and not depot.blocked and writes==1 and depot.stock[1]==4)
    check(lookups==2 and #logs==1)
    depot.sync(base,20,false);check(writes==1 and depot.ready)
    mode="absent";depot.sync(base,30,false);check(depot.blocked)
end
setup("write_error");depot.sync(base,0,false)
check(depot.blocked and not depot.ready and writes==1)
mode="ready";depot.sync(base,20,false);check(writes==1 and lookups==1)
print(n.." warehouse startup assertions passed")
'''
with tempfile.TemporaryDirectory() as d:
    path=Path(d)/'startup.lua'
    path.write_bytes(fixture+source[a:b]+checks)
    subprocess.run([sys.argv[1],str(path)],check=True,timeout=30)
