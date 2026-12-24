"""Replay six campaign hours through the actual checkpoint manager with and without rehosts."""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import campaign04, debug_bridge, inventory05, enemy06, operations

def replay(rehost):
    with TemporaryDirectory() as folder:
        bridge=debug_bridge.DebugBridge(SimpleNamespace(path=Path(folder)/'Logs'/'dcs.log'),[])
        host=bridge.campaign=campaign04.Campaign(bridge)
        host.begin('abc')
        sites=sorted(enemy06.AIRBASES,key=int)
        stock=inventory05.counts(inventory05.stock_for(dict(orders=[])))
        state=[]
        for minute in range(1,361):
            t=minute*60
            report='none'
            if minute%60 in (20,30,40,50,0):
                site=sites[(minute//10)%2]
                report=f'{site}:000000000000:{t}:2:0:0'
            receipts=[]
            for key,row in host.enemy.get('counterattacks',{}).items():
                if row['status']=='pending':
                    if t-int(key)>=420:
                        receipts.append(key+':u')
                    elif t-int(key)>=60:
                        receipts.append(key+':a:1:'+str(int(key)+60)+':1')
            flight='~'.join(('none','none',report,'none','|'.join(receipts) or 'none','none','none'))
            record='none~none~none~none~'+operations.EMPTY
            raw=';'.join(['a:A-10A','','','','','none','none',stock,record,flight])
            host.commit(t,raw)
            if rehost and minute%17==0:
                host.begin('def')
            enemy=host.enemy
            state.append(campaign04.encode([enemy['commander'],enemy['cash'],enemy.get('counterattacks'),enemy['airframes']]))
            assert len(host.enemy_manifest.read_bytes())<131072
            assert len(enemy['commander']['history'])<=12
        assert len(host.enemy['counterattacks'])>1 and len(host.enemy['commander']['history'])==12
        return state
if __name__=='__main__':
    assert replay(False)==replay(True)
    print('Six hours, 360 checkpoints, identical Red plans, orders, aircraft and cash across 21 restarts')
