"""Game policy checks: observed regional pressure and exceptional reserve."""
import sys
from pathlib import Path
from copy import deepcopy
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy06
import enemy_ammo08
import enemy_intel13
import territory06
from campaign04 import CONFIG

territory=territory06.opening()
site=next(k for k in enemy06.AIRBASES if territory[k]=='red')
cfg=deepcopy(CONFIG)
settings=enemy06.default_settings()
settings['reservePercent']=100
price=cfg['aircraft_prices']['MiG-21Bis']
quiet=dict(cash=price,airframes=[],observations={})
assert enemy06.procure(quiet,120,territory,cfg,settings)==quiet
under=dict(quiet,intel={site:dict(airframe=enemy_intel13.SURFACE_SOURCE,seconds=110,air=1,ground=0,airDefence=0)})
bought=enemy06.procure(under,120,territory,cfg,settings)
assert bought['airframes'][0]['role']=='fighter' and bought['cash']>=0
armed=enemy_ammo08.procure(dict(bought,cash=50000),121,territory,cfg,100)
assert armed['cash']<50000 and armed['ammo']['bases']
# No emergency spend with stale intelligence.
assert enemy06.procure(under,1200,territory,cfg,settings)==under
print('Emergency reserve and limited fighter ammunition checks passed')
