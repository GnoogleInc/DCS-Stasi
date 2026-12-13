"""Build a separate observer-only Syria mission without running either legacy script."""
from build import ROOT, KEY, NAME, write
from io import BytesIO
from zipfile import ZipFile
import json,hashlib

def runtime():
    cfg=json.loads((ROOT/'src/Commander/CampaignDefaults.json').read_text())
    fleet=','.join('[%s]=%d'%(json.dumps(k),v) for k,v in sorted(cfg['starting_aircraft'].items()))
    return ('local config={hq="Rayak",cash=%d,fleet={%s}}\n'%(cfg['starting_cash'],fleet)
        +(ROOT/'rebuild/campaign.lua').read_text()+'\n'+(ROOT/'rebuild/dcs.lua').read_text())

def main():
    dist=ROOT/'dist';dist.mkdir(exist_ok=True)
    target=dist/'DCS_Stasi_Foundation_01.miz'
    with ZipFile(ROOT/'archive/DCS_Antistasi_Syria_031x_Shared_Runtime.zip') as pkg:
        template=pkg.read('Antistasi_031x/'+NAME)
    mist='l10n/DEFAULT/mist_4_5_126_modified.lua'
    replaced={mist:b'-- Foundation 01 deliberately omits MIST.\n',KEY:runtime().encode()}
    with ZipFile(BytesIO(template)) as src,ZipFile(target,'w') as z:
        for k in src.namelist():write(z,k,replaced.get(k,src.read(k)))
    with ZipFile(target) as z,ZipFile(BytesIO(template)) as src:
        assert z.testzip() is None and z.namelist()==src.namelist()
        assert {k for k in src.namelist() if src.read(k)!=z.read(k)}==set(replaced)
        mapping=z.read('l10n/DEFAULT/mapResource')
        assert b'["ResKey_Action_24"] = "crossfire_script.lua"' in mapping
        assert b'ResKey_Action_24' in z.read('mission')
    print(target.name,hashlib.sha256(target.read_bytes()).hexdigest())
if __name__=='__main__':main()
