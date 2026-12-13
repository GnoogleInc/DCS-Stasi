"""Verify receipt ambiguity, restart recovery, and no unsafe automatic credit/refund."""
from pathlib import Path
from BuildStaticData import cut,run_lua
import zipfile
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
print(run_lua('''local A={state={parts={}},config={catalog={weapon={kind='weapon',item='w',price=100,label='W'}}}}
local n,refund,mode,reads,writes=0,0,'partial',0,0
local w={getItemCount=function()reads=reads+1;if mode=='uncertain' and reads>1 then error('native read unavailable') end;if mode=='before' then error('pre-read unavailable') end;return n end,
 addItem=function(_,item,qty)writes=writes+1;n=n+2;error('native write failed after partial mutation')end}
local function warehouse()return w end
function A.post(n)refund=refund+n end
AS_TRACE={method=function(_,o,k,...)return o[k](o,...)end}
'''+cut(s,'function A.unload(o,w)','local function persist()')+'''
local function order()return {id='x',sku='weapon',quantity=5,cost=500}end
local o=order();assert(A.applyDelivery(o));assert(n==2 and refund==300 and writes==1 and o.lines[1].received==2)
assert(A.applyDelivery(o) and writes==1 and refund==300)
mode='uncertain';reads=0;n=0;refund=0;writes=0;o=order();local ok,why=A.applyDelivery(o)
assert(not ok and why=='review' and o.deliveryReview and o.lines[1].phase=='review' and refund==0 and writes==1)
mode='partial';assert(not A.applyDelivery(o));assert(writes==1 and refund==0)
o=order();o.lines={{item='w',kind='weapon',quantity=5,cost=500,phase='writing'}};assert(not A.applyDelivery(o));assert(writes==1 and refund==0)
mode='before';o=order();assert(A.applyDelivery(o) and refund==500 and writes==1)
local out='PASS: partial native write followed by error reconciled by count; unreadable receipt held without refund/retry; interrupted write held; pre-read failure safely refunded.'
if arg then io.write(out)end;return out
'''))
assert 'active[id]={r=r,unitName=u:getName(),unitId=id}' in s
assert 'local function activeUnit(f) return AS_NATIVE_IDENTITY.resolve(Unit,f.unitName,f.unitId) end' in s
assert 'exists(f.u)' not in s
assert 'moabTrackWeapon(event.weapon' not in s
for label in ('17505','17515','17545','17562','22510','22524','12741'):
 i=s.index('AS_TRACE.schedule("crossfire:'+label+'"');assert 'AS_NATIVE_IDENTITY.resolve' in s[i:i+400],label
print('PASS: seven delayed cleanup callbacks resolve name and ID; active fleet handle removed; legacy MOAB hook disconnected.')
