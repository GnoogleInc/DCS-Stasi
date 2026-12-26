"""Exercise the campaign save thread without running external binaries."""
import json
from pathlib import Path
import sys
from unittest.mock import patch

root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'rebuild'))
import campaign04,economy05

assert not (root/'rebuild/native/StasiWorker.exe').exists()
assert set(json.loads((root/'rebuild/native/campaign.json').read_text()))=={'StasiCampaign.dll'}
for name in ('rebuild/launch03.py','rebuild/campaign04.py','rebuild/desktop.py','rebuild/native_bundle.py','tools/package_campaign.py'):
    source=(root/name).read_text().lower()
    assert all(s not in source for s in ('stasiworker','worker.cpp','economy_worker','prepare_worker')),name

class Finished(Exception):
    pass

class Host:
    def poll(self):
        policy=economy05.site_policy(['oil','factory','outpost'],100)
        assert policy==dict(rate=400,factory_discount=10)
        assert economy05.income(dict(earned=90,carry=10),0,economy05.PERIOD*2,policy['rate'])==(890,10)
        raise Finished

with patch('subprocess.Popen',side_effect=AssertionError('unexpected external process')):
    try:
        campaign04.Campaign.watch(Host(),None)
    except Finished:
        pass
    else:
        raise AssertionError('save thread did not reach poll')
print('In-process economy, income, discounts and release packaging passed')
