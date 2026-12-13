"""Generate the offline Commander defaults from the packaged mission, without starting DCS."""
import argparse, json, zipfile
from pathlib import Path
from BuildStaticData import run_lua, cut

def generate(mission):
    with zipfile.ZipFile(mission) as z:
        s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
    config=cut(s,'Anti.sessionConfig=','\nlocal function finish(ok,reason)')
    encoder=cut(s,'local function quote(s)','local function compact(inv)')
    return json.loads(run_lua('Anti={}\n'+config+'\n'+encoder+'\nlocal output=encode(Anti.sessionConfig);if arg then io.write(output) end;return output\n'))

if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]
    p=argparse.ArgumentParser();p.add_argument('--mission',type=Path,default=root/'Antistasi_Syria_031x.miz');p.add_argument('--output',type=Path,default=root/'Commander/CampaignDefaults.json');p.add_argument('--check',action='store_true');a=p.parse_args()
    data=json.dumps(generate(a.mission),indent=2,sort_keys=True)+'\n'
    if a.check:
        assert a.output.read_text(encoding='utf-8')==data,'Generated defaults are stale'
        print('PASS: canonical defaults match packaged mission')
    else:a.output.write_text(data,encoding='utf-8')
