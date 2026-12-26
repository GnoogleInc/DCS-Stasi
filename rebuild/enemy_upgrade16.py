"""Paid replacement of lost game garrison slots; historical casualties stay lost."""
import territory06

SITES={str(s['id']):s for s in territory06.SITES}
COST=20000
INTERVAL=120
MAX_SLOTS=256


def baseline(key):
    return len(territory06.opening_roster(SITES[key]))


def validate(rows,seconds,losses=None):
    if not isinstance(rows,dict) or len(rows)>len(SITES):
        raise ValueError('Invalid Red replacement ledger')
    times=[]
    for key,row in rows.items():
        if key not in SITES or SITES[key]['owner']!='red' or not isinstance(row,dict) or set(row)!={'history','applied','status'}:
            raise ValueError('Invalid Red replacement site')
        history=row['history']
        if not isinstance(history,list) or not history or len(history)+baseline(key)>MAX_SLOTS:
            raise ValueError('Invalid Red replacement history')
        count=row['applied']
        if type(count) is not int or count not in (len(history),len(history)-1) or row['status']!=('applied' if count==len(history) else 'pending'):
            raise ValueError('Invalid Red replacement status')
        seen=set()
        for i,purchase in enumerate(history):
            if not isinstance(purchase,dict) or set(purchase)!={'at','source'}:
                raise ValueError('Invalid Red replacement purchase')
            at,source=purchase['at'],purchase['source']
            if type(at) is not int or not 1<=at<=seconds or type(source) is not int or not 1<=source<=baseline(key)+i or source in seen:
                raise ValueError('Invalid Red replacement purchase')
            if losses is not None and f'{key}:{source}' not in losses:
                raise ValueError('Replacement without confirmed casualty')
            times.append(at);seen.add(source)
    if any(b-a<INTERVAL for a,b in zip(sorted(times),sorted(times)[1:])):
        raise ValueError('Red replacement interval violated')
    if losses is not None:
        for token in losses:
            if token in territory06.GARRISON_SLOTS:
                continue
            key,slot=token.split(':')
            if int(slot)>baseline(key)+len(rows.get(key,{}).get('history',[])):
                raise ValueError('Unpaid garrison slot')
    return COST*len(times)


def procure(state,seconds,territory,losses,config,reserve_percent):
    rows=state.get('upgrades',{})
    validate(rows,seconds,losses)
    last=max((p['at'] for r in rows.values() for p in r['history']),default=0)
    floor=max(config.get('cash_reserve',0),config['starting_cash']*reserve_percent//100)
    if seconds<1 or (last and seconds-last<INTERVAL) or state['cash']-COST<floor:
        return state
    choices=[]
    for token in losses:
        key,index=token.split(':');index=int(index)
        if SITES[key]['owner']!='red' or territory[key]!='red':
            continue
        row=rows.get(key,{'history':[],'applied':0,'status':'applied'})
        if row['status']=='pending' or baseline(key)+len(row['history'])>=MAX_SLOTS or any(p['source']==index for p in row['history']):
            continue
        choices.append((len(row['history']),int(key),index,key,row))
    if not choices:
        return state
    plan=state.get('commander',{})
    def rank(option):
        previous,_,_,site,_=option
        bonus=3 if site==plan.get('site') else 1 if site==plan.get('prediction') else 0
        return (previous-bonus,option[:3])
    _,_,index,key,row=min(choices,key=rank)
    replacement=dict(row,history=row['history']+[dict(at=seconds,source=index)],status='pending')
    return dict(state,cash=state['cash']-COST,upgrades={**rows,key:replacement})


def wire(rows):
    return '|'.join(k+':'+str(r['applied'])+':'+','.join(str(p['source']) for p in r['history']) for k,r in sorted(rows.items())) or 'none'


def split(raw):
    if raw is None or raw.count('~')<3:
        return raw,None
    if raw.count('~')!=3:
        raise ValueError('Invalid defence replacement checkpoint')
    return tuple(raw.rsplit('~',1))


def confirm(rows,raw,seconds):
    result={k:v.copy() for k,v in rows.items()}
    if raw is not None and raw!='none':
        seen=set()
        for token in raw.split('|'):
            key,count=token.split(':')
            if key not in result or key in seen or not count.isdecimal():
                raise ValueError('Invalid defence replacement acknowledgement')
            row=result[key];count=int(count)
            if not row['applied']<=count<=len(row['history']):
                raise ValueError('Unpaid defence replacement acknowledgement')
            row['applied']=count
            row['status']='applied' if count==len(row['history']) else 'pending'
            seen.add(key)
    validate(result,seconds)
    return result


def summary(rows,territory):
    return [dict(site=k,name=SITES[k]['name'],at=r['history'][-1]['at'],cost=COST*len(r['history']),
                 status='Base captured' if territory[k]!='red' else f"{r['applied']} replacements installed" if r['status']=='applied' else 'Awaiting safe replacement / delivery')
            for k,r in sorted(rows.items(),key=lambda item:item[1]['history'][-1]['at'])]
