"""Checkpoint codec for field services. All clocks are campaign seconds."""
import re
from ctypes import c_int64
import native_campaign as native
import territory06

BASES={str(s['id']) for s in territory06.SITES if s['kind']=='airbase'}
EMPTY='v:0:0:0:0:0:0:0:0'


def parse(wire,seconds,ground,transfers):
    if not isinstance(wire,str) or len(wire)>32000:
        raise ValueError('Invalid field service snapshot')
    head,*rows=wire.split('|')
    def values(row):
        if not re.fullmatch(r'[a-z](?::-?[0-9]{1,10})+',row):
            raise ValueError('Malformed field service record')
        return list(map(int,row.split(':')[1:]))
    blue,red,saved,expired,serial,next_run,last,hold=values(head)
    if (not head.startswith('v:') or min(blue,red,saved,expired,serial,next_run,last,hold)<0
        or saved+expired>serial or next_run>seconds+600 or hold>seconds+900 or last>2400):
        raise ValueError('Invalid field service totals')
    result=dict(blue=blue,red=red,saved=saved,expired=expired,serial=serial,
                nextRun=next_run,last=last,regroup=hold,repairs={},pilots={},auto=[],flight=None,losses=[],sead={})
    def farp(i):
        return 1<=i<=len(ground) and ground[i-1]['recipe'] in ('farp','farp_field')
    for row in rows:
        nums=values(row)
        tag=row[0]
        if tag in ('r','w'):
            site,end=nums
            key=tag+str(site)
            if str(site) not in BASES or key in result['repairs'] or not 0<=end<=seconds+1800:
                raise ValueError('Invalid base repair')
            result['repairs'][key]=end
        elif tag=='s':
            site,end=nums
            if site in result['sead'] or not any(s['id']==site for s in territory06.SITES) or not 0<=end<=seconds+600:
                raise ValueError('Invalid Red mission cooldown')
            result['sead'][site]=end
        elif tag=='p':
            ident,x,z,end,onboard=nums
            if (ident in result['pilots'] or not 1<=ident<=serial or max(abs(x),abs(z))>1000000
                    or not 0<=end<=seconds+3600 or onboard not in (0,1)):
                raise ValueError('Invalid survivor')
            result['pilots'][ident]=dict(x=x,z=z,end=end,onboard=bool(onboard))
        elif tag=='a':
            i,=nums
            if not farp(i) or i in result['auto']:
                raise ValueError('Invalid automatic resupply site')
            result['auto'].append(i)
        elif tag=='f':
            cargo,i,x,z,departed=nums
            if (result['flight'] or not farp(i) or not 1<=cargo<=len(transfers)
                    or transfers[cargo-1]['state']!='loaded' or transfers[cargo-1]['amount']!=250
                    or 'recipe' in transfers[cargo-1] or max(abs(x),abs(z))>1000000 or not 0<=departed<=seconds):
                raise ValueError('Invalid supply flight')
            result['flight']=dict(cargo=cargo,site=i,x=x,z=z,departed=departed)
        elif tag=='l':
            at,=nums
            if not 0<=at<=seconds or len(result['losses'])>=2:
                raise ValueError('Invalid loss window')
            result['losses'].append(at)
        else:
            raise ValueError('Unknown field service')
    if saved+expired+len(result['pilots'])!=serial or len(result['pilots'])>12:
        raise ValueError('Survivor totals disagree')
    return result


def settle(old,new,account,side,due,reserved=0):
    """Charge only new damage. Outstanding bills wait behind committed orders."""
    fields=('blue','red','saved','serial','expired')
    if native.lib and side in ('blue','red'):
        before=tuple(old[k] for k in fields)
        after=tuple(new[k] for k in fields)
        args=(account['cash'],reserved,due)
        if all(type(n) is int and 0<=n<10**12 for n in args+before+after):
            ledger=c_int64*len(fields)
            output=(c_int64*2)()
            status=native.lib.service_account(*args,side=='blue',ledger(*before),ledger(*after),output)
            if status<0:
                raise ValueError('Field ledger regressed')
            if status:
                delta,remaining=output
                return dict(account,cash=account['cash']+delta,adjustment=account.get('adjustment',0)+delta),remaining
    if any(new[k]<old[k] for k in fields):
        raise ValueError('Field ledger regressed')
    bonus=(new['saved']-old['saved'])*5000 if side=='blue' else 0
    debt=due+new[side]-old[side]
    paid=min(debt,max(0,account['cash']+bonus-reserved))
    delta=bonus-paid
    return dict(account,cash=account['cash']+delta,adjustment=account.get('adjustment',0)+delta),debt-paid


def validate(data):
    ops=data.get('services',{})
    if not isinstance(ops,dict) or set(ops)-{'wire','blueDue','redDue'}:
        raise ValueError('Invalid service ledger')
    report=parse(ops.get('wire',EMPTY),data['seconds'],data.get('ground',[]),
                 data.get('supply_ledger',{}).get('transfers',[]))
    for side in ('blue','red'):
        due=ops.get(side+'Due',0)
        if type(due) is not int or not 0<=due<=report[side]:
            raise ValueError('Invalid unpaid repair amount')
        report[side+'Due']=due
    return report
