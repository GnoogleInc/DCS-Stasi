"""Configured fresh-campaign aircraft preset; never amend an existing fleet."""
import json
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
CONFIG=json.loads((ROOT/'src/Commander/CampaignDefaults.json').read_text(encoding='utf8'))
TEMPLATE=b'local opening={["A-10A"]=4,["AH-64D_BLK_II"]=2,["C-130J-30"]=1,["MiG-21Bis"]=4,["Su-25T"]=4}'


def fleet(config=CONFIG):
    stock=config['opening_fleet']
    if not isinstance(stock,dict) or not stock or any(
            model not in config['aircraft_prices'] or
            config['aircraft_parking'].get(model) not in ('plane','large','helicopter') or
            type(count) is not int or count<1 or count>250
            for model,count in stock.items()) or sum(stock.values())>250:
        raise ValueError('Invalid opening fleet')
    return stock.copy()


def lua_opening():
    return ('local opening={'+','.join('['+json.dumps(model,ensure_ascii=True)+']='+str(count)
              for model,count in sorted(fleet().items()))+'}').encode('ascii')


def patch_runtime(raw):
    if raw.count(TEMPLATE)!=1:
        raise ValueError('Opening fleet template changed; refusing ambiguous patch')
    return raw.replace(TEMPLATE,lua_opening())
