import re, zipfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
with zipfile.ZipFile(root/'Antistasi_Syria_031x.miz') as z:
    assert z.testzip() is None
    s=z.read('l10n/DEFAULT/crossfire_script.lua').decode()
s='\n'.join(x for x in s.splitlines() if '031n lean runtime' not in x)
for p in [r'\bEWRS\b',r'\bEWRS_coalition\b',r'\bJupiter\s*[:.=]',r'Config\.jupiter_',r'Config\.motd',r'initMOTD']:
    assert not re.search(p,s),p
for required in ['TheatreCommander:tick()', 'AICommander.init()', 'Anti.init(anti_restored', 'CFMissiles.init(', 'ctld.initF10RadioMenu(group)', 'ExperienceManager.EventHandler)', 'ExperienceManager:restoreUserData(experience_data)', 'A.commanderLive', 'A.commanderOrder', 'fleetAvailability', 'start+240)', 'pending.next=now+300', '300 simulation seconds without supplier flights']:
    assert required in s,required
print('PASS: removed subsystems have no remaining references; core entry points and delayed recurring journal remain.')
