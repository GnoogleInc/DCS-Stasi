"""Build a separate observer-only Syria mission without running either legacy script."""
from build import ROOT, NAME, write
from io import BytesIO
from zipfile import ZipFile
import json,hashlib,re

def runtime(adapter='dcs.lua'):
    cfg=json.loads((ROOT/'src/Commander/CampaignDefaults.json').read_text())
    fleet=','.join('[%s]=%d'%(json.dumps(k),v) for k,v in sorted(cfg['starting_aircraft'].items()))
    return ('local config={hq="Rayak",cash=%d,fleet={%s}}\n'%(cfg['starting_cash'],fleet)
        +(ROOT/'rebuild/campaign.lua').read_text()+'\n'+(ROOT/'rebuild'/adapter).read_text())

TARGET='DCS_Stasi_Foundation_01a.miz'
LOC='l10n/DEFAULT/'

def clean_map(text):
    # Only transform the pinned editor export. Fail on unexpected structure.
    def section(names, depth, expected, replacement):
        nonlocal text
        indent='\t'*depth
        pattern=rf'^{indent}\["({names})"\] = \n{indent}\{{.*?^{indent}\}}, -- end of \["\1"\]'
        text,n=re.subn(pattern,lambda m:indent+'["'+m[1]+'"] = '+replacement+',',text,flags=re.M|re.S)
        if n!=expected:
            raise ValueError(f'Unexpected {names} count {n}')
    section('plane|helicopter|vehicle|ship|static',5,8,'{}')
    # Remove empty category keys as well, so no category lacks its group array.
    text=re.sub(r'^\t{5}\["(?:plane|helicopter|vehicle|ship|static)"\] = \{\},\n','',text,flags=re.M)
    section('pictureFileName[NRB]|pictureFileNameServer',1,4,'{}')
    section('triggers',1,1,'{zones={}}')
    section('trig',1,1,"""{
        actions={'a_do_script_file(getValueResourceByKey("ResKey_Action_24"));'},
        conditions={'return(true)'},flag={true},events={},custom={},func={},customStartup={},
        funcStartup={'if mission.trig.conditions[1]() then mission.trig.actions[1]() end'}
    }""")
    section('trigrules',1,1,"""{
        {rules={},comment="Foundation",eventlist="",predicate="triggerStart",
         actions={{predicate="a_do_script_file",file="ResKey_Action_24"}}}
    }""")
    return text.encode()

def main():
    target=ROOT/'dist'/TARGET
    target.parent.mkdir(exist_ok=True)
    with ZipFile(ROOT/'archive/DCS_Antistasi_Syria_031x_Shared_Runtime.zip') as pkg:
        template=pkg.read('Antistasi_031x/'+NAME)
    with ZipFile(BytesIO(template)) as src,ZipFile(target,'w') as z:
        write(z,'theatre',src.read('theatre'))
        write(z,'options',src.read('options'))
        write(z,'mission',clean_map(src.read('mission').decode().replace('\r\n','\n')))
        # Retain native airport settings but remove stock tied to deleted objects.
        airports,objects=src.read('warehouses').split(b'["warehouses"]=')
        if not objects.startswith(b'{[944]=') or not objects.endswith(b'}}'):
            raise ValueError('Unrecognised warehouse layout')
        for key in (b'dynamicSpawn',b'dynamicCargo'):
            airports=airports.replace(key+b'"]=true',key+b'"]=false')
        write(z,'warehouses',airports+b'["warehouses"]={}}')
        write(z,LOC+'dictionary',b'''dictionary={
            DictKey_sortie_5="DCS-Stasi Foundation 01a",
            DictKey_descriptionText_1="Syria observer test. Stay in spectators and unpause. No player aircraft or Commander required.",
            DictKey_descriptionRedTask_2="",DictKey_descriptionBlueTask_3="",DictKey_descriptionNeutralsTask_4=""
        }''')
        write(z,LOC+'mapResource',b'mapResource={ResKey_Action_24="foundation.lua"}')
        write(z,LOC+'foundation.lua',runtime().encode())
    with ZipFile(target) as z:
        assert z.testzip() is None
    print(target.name,hashlib.sha256(target.read_bytes()).hexdigest())
if __name__=='__main__':main()
