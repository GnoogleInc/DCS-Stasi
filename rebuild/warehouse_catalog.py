"""Versioned native warehouse wire, generated runtime and read-only candidate audit."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = json.loads((ROOT / 'src/Commander/CampaignDefaults.json').read_text(encoding='utf8'))
STAGED = json.loads((ROOT / 'src/Commander/WeaponPricesNext.json').read_text(encoding='utf8'))['items']
CORE_KEYS = ('aim120', 'aim9x', 'gbu12', 'mk82')
KEYS = CORE_KEYS + tuple(sorted(sku for sku, entry in CONFIG['catalog'].items()
                              if entry['kind'] == 'weapon' and sku not in CORE_KEYS))


def validate_catalog(config):
    active = {sku for sku, entry in config['catalog'].items() if entry['kind'] == 'weapon'}
    if active != set(KEYS):
        raise ValueError('Native warehouse protocol and weapon catalogue differ')
    items = [config['catalog'][sku] for sku in KEYS]
    if len({entry['item'] for entry in items}) != len(items) or any(
            type(entry['mass']) is not int or entry['mass'] <= 0 for entry in items):
        raise ValueError('Invalid native warehouse catalogue')
    if not set(CORE_KEYS) <= set(config['starting_weapons']) <= active:
        raise ValueError('Invalid starting warehouse stock')


def require_ready(stock, unavailable=(), basket=None):
    if not isinstance(stock, dict) or set(stock) != set(KEYS) or any(
            type(n) is not int or not 0 <= n <= 1000000 for n in stock.values()):
        raise RuntimeError('Waiting for verified native warehouse stock; freight dispatch paused.')
    if set(basket or {}) & set(unavailable):
        raise RuntimeError('Selected ammunition is not supported by the current native warehouse.')


TEMPLATE_BLOCK = "-- Four configured DCS warehouse entries. Keep the wire order stable.\nlocal depot={items={\"weapons.missiles.AIM_120C\",\"weapons.missiles.AIM_9X\",\"weapons.bombs.GBU_12\",\"weapons.bombs.Mk_82\"},mass={160,90,280,250},ready=false,blocked=false,last=-100}\nfunction depot.parse(raw,carrier)\n    local a,b,c,d=raw:match(\"^(%d+):(%d+):(%d+):(%d+)$\")\n    if not a then return nil end\n    local result={tonumber(a),tonumber(b),tonumber(c),tonumber(d)}\n    local weight=0\n    for i,n in ipairs(result) do\n        if n>1000000 then return nil end\n        weight=weight+depot.mass[i]*n\n    end\n    if carrier and weight>(carrier==\"C-130\" and 18000 or carrier==\"IL-76MD\" and 40000 or 0) then return nil end\n    return result\nend\n"
NATIVE_BLOCK = "function depot.read(w)\n    local stock={}\n    for i,item in ipairs(depot.items) do\n        local n=w:getItemCount(item)\n        assert(type(n)==\"number\" and n>=0 and n<=1000000 and n==math.floor(n),\"invalid warehouse count\")\n        stock[i]=n\n    end\n    return stock\nend\nfunction depot.sync(b,now,force)\n    if not depot.desired or depot.blocked or (not force and now-depot.last<10) then return end\n    depot.last=now\n    local ok,err=pcall(function()\n        local w=assert(b:getWarehouse())\n        local current=depot.read(w)\n        if not depot.ready then\n            for i,n in ipairs(depot.desired) do\n                if current[i]~=n then\n                    w:setItem(depot.items[i],n)\n                    assert(w:getItemCount(depot.items[i])==n,\"restore read-back mismatch\")\n                end\n            end\n            current=depot.read(w)\n            depot.ready=true\n        end\n        depot.stock=current\n        log(\"depot \"..debugSession..\" \"..table.concat(current,\":\"))\n    end)\n    if not ok then\n        depot.blocked=true\n        log(\"depot \"..debugSession..\" blocked\")\n        warn(\"warehouse paused: \"..tostring(err))\n    end\nend\nfunction depot.deliver(b,f,now)\n    if not f.cargo then return true end\n    if f.checked then return false end\n    f.checked=true\n    if not depot.ready or depot.blocked then return false end\n    local ok,err=pcall(function()\n        local w=assert(b:getWarehouse())\n        local before=depot.read(w)\n        for i,n in ipairs(f.cargo) do\n            if n>0 then\n                w:addItem(depot.items[i],n)\n                assert(w:getItemCount(depot.items[i])==before[i]+n,\"delivery read-back mismatch\")\n            end\n        end\n    end)\n    depot.sync(b,now,true)\n    if not ok then warn(\"warehouse receipt under review \"..f.id..\" \"..tostring(err)) end\n    return ok and not depot.blocked\nend\n\n"


def lua_array(values):
    return '{' + ','.join(json.dumps(value, ensure_ascii=True) for value in values) + '}'


def runtime_block():
    items = [CONFIG['catalog'][sku] for sku in KEYS]
    source = (ROOT / 'rebuild/lua/warehouse_catalog.lua').read_text(encoding='ascii')
    return (source.replace('__ITEMS__', lua_array([entry['item'] for entry in items]))
            .replace('__MASS__', lua_array([entry['mass'] for entry in items]))
            .replace('__CANDIDATES__', lua_array(sorted(STAGED))))


def fingerprint():
    return hashlib.sha256((runtime_block()+'|secondary-3-unlimited-flags').encode('ascii')).hexdigest()


def patch_runtime(raw):
    text = raw.decode('utf8')
    old=TEMPLATE_BLOCK+NATIVE_BLOCK
    if text.count(old) != 1:
        raise ValueError('Warehouse template changed; refusing an ambiguous patch')
    text=text.replace(old, runtime_block()+'\n')
    patches=(
        ('local supplies=depot.parse(inventory)','local supplies,secondary=depot.parseSnapshot(inventory,restoredCaptures)'),
        ('    depot.desired=supplies','    depot.desired=supplies\n    depot.secondary=secondary'),
        ('..table.concat(depot.stock or depot.desired,":")','..depot.snapshot()'),
        ('if not depot.ready or depot.blocked then debugAck(id,"rejected","warehouse unavailable");return "limit" end',
         'if not depot.ready or depot.blocked then debugAck(id,"rejected","warehouse unavailable");return "limit" end\n        for i,n in ipairs(cargo) do if n>0 and not depot.support[i] then debugAck(id,"rejected","native item unavailable");return "limit" end end'),
    )
    for before,after in patches:
        if text.count(before)!=1:
            raise ValueError('Warehouse checkpoint anchor changed')
        text=text.replace(before,after)
    return text.encode('utf8')


def parse_audit(raw):
    if raw == 'unavailable':
        return {'status': 'unavailable', 'items': []}
    values = raw.split(':')
    if len(values) != len(STAGED) or any(
            value not in ('readable', 'missing', 'unreadable') for value in values):
        raise ValueError('Invalid warehouse candidate audit')
    return {'status': 'reported', 'items': [
        dict(id=key, **STAGED[key], state=value)
        for key,value in zip(sorted(STAGED),values)]}

