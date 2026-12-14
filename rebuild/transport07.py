"""Conserved game-only supply transfers; immutable serials, no double delivery."""
LIMIT=512
MAX_LOAD=100
CAPACITY=2000
AMOUNTS=(25,50,100)
STATES=('loaded','delivered','lost')


def farps(ground):
    return {r['id']:r for r in ground if r['recipe']=='farp'}


def validate(rows,ground):
    if not isinstance(rows,(list,tuple)) or len(rows)>LIMIT:
        raise ValueError('Invalid supply transport count')
    bases=farps(ground)
    deposited={}
    for i,r in enumerate(rows,1):
        if not isinstance(r,dict) or set(r)!={'id','amount','state','destination'} or type(r['id']) is not int or r['id']!=i:
            raise ValueError('Invalid supply transport identity')
        if type(r['amount']) is not int or r['amount'] not in AMOUNTS or r['state'] not in STATES or type(r['destination']) is not int:
            raise ValueError('Invalid supply cargo')
        d=r['destination']
        if r['state']=='delivered':
            if d not in bases:
                raise ValueError('Unknown FARP receipt')
            deposited[d]=deposited.get(d,0)+r['amount']
            if deposited[d]>CAPACITY:
                raise ValueError('FARP capacity exceeded')
        elif d!=0:
            raise ValueError('Undelivered cargo has destination')
    return [dict(r) for r in rows]


def advance(previous,rows,ground):
    rows=validate(rows,ground)
    if len(rows)<len(previous):
        raise ValueError('Transport history disappeared')
    for a,b in zip(previous,rows):
        if a['id']!=b['id'] or a['amount']!=b['amount'] or (a['state']!='loaded' and a!=b):
            raise ValueError('Final supply transport changed')
    return rows


def debit(rows):
    return sum(r['amount'] for r in rows)


def stock(rows,ground):
    result={i:0 for i,r in farps(ground).items() if r['alive']}
    for r in rows:
        if r['state']=='delivered' and r['destination'] in result:
            result[r['destination']]+=r['amount']
    return result


def wire(rows):
    codes={'loaded':'l','delivered':'d','lost':'x'}
    return '|'.join(f"{r['id']}:{r['amount']}:{codes[r['state']]}:{r['destination']}" for r in rows) or 'none'


def parse(raw,ground):
    if raw=='none':
        return []
    if len(raw)>20000 or raw.count('|')>=LIMIT:
        raise ValueError('Invalid transport wire length')
    codes={'l':'loaded','d':'delivered','x':'lost'}
    rows=[]
    for item in raw.split('|'):
        i,n,state,d=item.split(':')
        if state not in codes:
            raise ValueError('Unknown transport state')
        rows.append(dict(id=int(i),amount=int(n),state=codes[state],destination=int(d)))
    rows=validate(rows,ground)
    if wire(rows)!=raw:
        raise ValueError('Noncanonical transport snapshot')
    return rows
