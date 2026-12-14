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


def require_ready(stock):
    if not isinstance(stock, dict) or set(stock) != set(KEYS) or any(
            type(n) is not int or not 0 <= n <= 1000000 for n in stock.values()):
        raise RuntimeError('Waiting for verified native warehouse stock; freight dispatch paused.')


TEMPLATE_BLOCK = "-- Four configured DCS warehouse entries. Keep the wire order stable.\nlocal depot={items={\"weapons.missiles.AIM_120C\",\"weapons.missiles.AIM_9X\",\"weapons.bombs.GBU_12\",\"weapons.bombs.Mk_82\"},mass={160,90,280,250},ready=false,blocked=false,last=-100}\nfunction depot.parse(raw,carrier)\n    local a,b,c,d=raw:match(\"^(%d+):(%d+):(%d+):(%d+)$\")\n    if not a then return nil end\n    local result={tonumber(a),tonumber(b),tonumber(c),tonumber(d)}\n    local weight=0\n    for i,n in ipairs(result) do\n        if n>1000000 then return nil end\n        weight=weight+depot.mass[i]*n\n    end\n    if carrier and weight>(carrier==\"C-130\" and 18000 or carrier==\"IL-76MD\" and 40000 or 0) then return nil end\n    return result\nend\n"
AUDIT_ANCHOR = '        local w=assert(b:getWarehouse())\n        local current=depot.read(w)'
AUDIT_PATCH = '        local w=assert(b:getWarehouse())\n        depot.audit(w)\n        local current=depot.read(w)'


def lua_array(values):
    return '{' + ','.join(json.dumps(value, ensure_ascii=True) for value in values) + '}'


def runtime_block():
    items = [CONFIG['catalog'][sku] for sku in KEYS]
    source = (ROOT / 'rebuild/lua/warehouse_catalog.lua').read_text(encoding='ascii')
    return (source.replace('__ITEMS__', lua_array([entry['item'] for entry in items]))
            .replace('__MASS__', lua_array([entry['mass'] for entry in items]))
            .replace('__CANDIDATES__', lua_array(sorted(STAGED))))


def fingerprint():
    return hashlib.sha256((runtime_block() + AUDIT_PATCH).encode('ascii')).hexdigest()


def patch_runtime(raw):
    text = raw.decode('utf8')
    if text.count(TEMPLATE_BLOCK) != 1 or text.count(AUDIT_ANCHOR) != 1:
        raise ValueError('Warehouse template changed; refusing an ambiguous patch')
    return text.replace(TEMPLATE_BLOCK, runtime_block()).replace(
        AUDIT_ANCHOR, AUDIT_PATCH).encode('utf8')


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
