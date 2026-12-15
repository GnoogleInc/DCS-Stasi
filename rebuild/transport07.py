"""Conserved game-only supply transfers and field-funded FARP construction."""
import ground06

LIMIT=512
MAX_LOAD=2000
CAPACITY=2000
FIELD_COST=250
AMOUNTS=(25,50,100,200,250,500,1000,2000)
STATES=('loaded','delivered','lost','field','built','deployed')
CODES={'loaded':'l','delivered':'d','lost':'x','field':'f','built':'b','deployed':'u'}


def farps(ground):
    return {r['id']:r for r in ground if r['recipe'] in ('farp','farp_field')}


def validate(rows,ground):
    if not isinstance(rows,(list,tuple)) or len(rows)>LIMIT:
        raise ValueError('Invalid supply transport count')
    bases=farps(ground)
    deposited={}
    funded={}
    fields={}
    claimed=set()
    for i,r in enumerate(rows,1):
        if not isinstance(r,dict) or type(r.get('id')) is not int or r['id']!=i:
            raise ValueError('Invalid supply transport identity')
        state=r.get('state')
        if 'recipe' in r:
            recipe=r['recipe']
            if not isinstance(recipe,str) or recipe not in ground06.RULES['transport']['unit_cargo'] or set(r)!={'id','amount','state','destination','recipe'}:
                raise ValueError('Invalid unit cargo recipe')
            package=ground06.PACKAGES[ground06.BUILD[recipe]]
            cost=sum(ground06.RECIPES[k]['points'] for k in package)
            if type(r['amount']) is not int or r['amount']!=cost or type(r['destination']) is not int or state not in ('loaded','lost','deployed'):
                raise ValueError('Invalid unit cargo receipt')
            d=r['destination']
            if state=='deployed':
                ids=range(d,d+len(package))
                if d<1 or d+len(package)-1>len(ground) or any(j in claimed for j in ids) or any(ground[j-1]['recipe']!=k or ground[j-1]['site']!=ground06.HQ for j,k in zip(ids,package)):
                    raise ValueError('Invalid or duplicate deployed cargo reference')
                claimed.update(ids)
            elif d!=0:
                raise ValueError('Undelivered unit cargo has destination')
            continue
        if state=='deployed' or state not in STATES or set(r)!=( {'id','amount','state','destination','x','z'} if state in ('field','built') else {'id','amount','state','destination'}):
            raise ValueError('Invalid supply transport fields')
        if type(r['amount']) is not int or r['amount'] not in AMOUNTS or type(r['destination']) is not int:
            raise ValueError('Invalid supply cargo')
        d=r['destination']
        if state in ('field','built'):
            if any(type(r[k]) is not int or abs(r[k])>1000000 for k in ('x','z')):
                raise ValueError('Invalid field cargo position')
        if state=='field':
            if d!=0: raise ValueError('Field cargo has destination')
            pos=(r['x'],r['z'])
            fields[pos]=fields.get(pos,0)+r['amount']
            if fields[pos]>CAPACITY+FIELD_COST: raise ValueError('Field storage exceeded')
        elif state in ('delivered','built'):
            if d not in bases:
                raise ValueError('Unknown FARP receipt')
            if state=='built':
                b=bases[d]
                if b['recipe']!='farp_field' or (r['x']-b['x'])**2+(r['z']-b['z'])**2>150**2:
                    raise ValueError('Invalid field construction receipt')
                funded[d]=funded.get(d,0)+r['amount']
            deposited[d]=deposited.get(d,0)+r['amount']
        elif d!=0:
            raise ValueError('Undelivered cargo has destination')
    for i,b in bases.items():
        cost=FIELD_COST if b['recipe']=='farp_field' else 0
        remaining=deposited.get(i,0)-cost-ground06.local_spent(ground,i)
        if funded.get(i,0)<cost or not 0<=remaining<=CAPACITY:
            raise ValueError('FARP funding or capacity mismatch')
    return [dict(r) for r in rows]


def advance(previous,rows,ground,previous_ground_count=0):
    rows=validate(rows,ground)
    if len(rows)<len(previous):
        raise ValueError('Transport history disappeared')
    for a,b in zip(previous,rows):
        if a['id']!=b['id'] or a['amount']!=b['amount'] or a.get('recipe')!=b.get('recipe'):
            raise ValueError('Supply transport identity changed')
        if a['state']=='loaded':
            if b['state'] not in (('loaded','lost','deployed') if 'recipe' in a else ('loaded','delivered','lost','field','built')):
                raise ValueError('Invalid cargo transition')
        elif a['state']=='field':
            if b['state'] not in ('field','built') or any(a[k]!=b[k] for k in ('x','z')):
                raise ValueError('Field receipt changed')
        elif a!=b:
            raise ValueError('Final supply transport changed')
    for i,b in enumerate(rows):
        if b['state']=='deployed' and (i>=len(previous) or previous[i]['state']!='deployed') and b['destination']<=previous_ground_count:
            raise ValueError('Unit cargo must create a new ground package')
    return rows


def debit(rows):
    return sum(r['amount'] for r in rows if r['state']!='deployed')


def stock(rows,ground):
    result={i:(-FIELD_COST if r['recipe']=='farp_field' else 0)-ground06.local_spent(ground,i) for i,r in farps(ground).items() if r['alive']}
    for r in rows:
        if r['state'] in ('delivered','built') and r['destination'] in result:
            result[r['destination']]+=r['amount']
    return result


def field_stock(rows):
    result={}
    for r in rows:
        if r['state']=='field':
            pos=(r['x'],r['z'])
            result[pos]=result.get(pos,0)+r['amount']
    return [dict(x=x,z=z,stock=n) for (x,z),n in sorted(result.items())]


def wire(rows):
    return '|'.join(f"{r['id']}:{r['amount']}:{CODES[r['state']]}:{r['destination']}"+
                    (':'+r['recipe'] if 'recipe' in r else f":{r['x']}:{r['z']}" if r['state'] in ('field','built') else '') for r in rows) or 'none'


def parse(raw,ground):
    if raw=='none':
        return validate([],ground)
    if len(raw)>24000 or raw.count('|')>=LIMIT:
        raise ValueError('Invalid transport wire length')
    codes={v:k for k,v in CODES.items()}
    rows=[]
    for item in raw.split('|'):
        i,n,state,d,*pos=item.split(':')
        if len(pos)==1 and state in ('l','x','u'):
            rows.append(dict(id=int(i),amount=int(n),state=codes[state],destination=int(d),recipe=pos[0]))
            continue
        if state not in codes or len(pos)!=(2 if state in ('f','b') else 0):
            raise ValueError('Unknown transport state')
        r=dict(id=int(i),amount=int(n),state=codes[state],destination=int(d))
        if pos: r.update(x=int(pos[0]),z=int(pos[1]))
        rows.append(r)
    rows=validate(rows,ground)
    if wire(rows)!=raw:
        raise ValueError('Noncanonical transport snapshot')
    return rows
