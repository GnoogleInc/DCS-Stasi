"""Read-only discovery of civilian-themed DCS skins; never execute description.lua."""
import json
import logging
import re
from pathlib import Path

# Intentionally conservative. Ordinary military, aerobatic team and test
# liveries are not automatically considered civilian.
SAFE = re.compile(r"[A-Za-z0-9 _.,()&+'-]{1,120}\Z")
CIVIL = re.compile(
    r"\b(?:civilian|civil|commercial|airlines?|air[\s_-]*cargo|air[\s_-]*freight|"
    r"freighter|safair|lynden|aeroflot|volga[\s_-]*dnepr|silk[\s_-]*way|"
    r"maximus[\s_-]*air|heavy[\s_-]*lift|heavylift|transafrik|"
    r"airplane[\s_-]*simulation[\s_-]*company|draken|atac|top[\s_-]*aces)\b",
    re.I)
MILITARY = re.compile(r"\b(?:air[\s_-]*force|usaf|usn|usmc|military|army|navy|national[\s_-]*guard)\b",re.I)
DISPLAY = re.compile(r'''(?m)^\s*name\s*=\s*(?:"([^"\r\n]*)"|'([^'\r\n]*)')''')

def dirs(path):
    try:
        return sorted((p for p in path.iterdir() if p.is_dir()),key=lambda p:p.name.casefold())
    except OSError:
        return []

def scan(roots):
    found={}
    for root in roots:
        for aircraft in dirs(root):
            model=aircraft.name.lower()
            if not SAFE.fullmatch(model):
                continue
            for folder in dirs(aircraft):
                ident=folder.name
                if not SAFE.fullmatch(ident):
                    continue
                description=folder/'description.lua'
                try:
                    with description.open('rb') as fp:
                        text=fp.read(65536).decode('utf-8-sig',errors='replace')
                except OSError:
                    continue
                match=DISPLAY.search(text)
                label=ident+' '+((match.group(1) or match.group(2) or '') if match else '')
                if not CIVIL.search(label) or MILITARY.search(label):
                    continue
                found.setdefault(model,{})[ident.casefold()]=ident
    return {k:sorted(v.values(),key=str.casefold) for k,v in sorted(found.items())}

def discover(install,profile):
    install,profile=Path(install),Path(profile)
    roots=[install/'Bazar'/'Liveries']
    for module_root in ('CoreMods/aircraft','CoreMods/WWII Units','Mods/aircraft'):
        roots.extend(p/'Liveries' for p in dirs(install/module_root))
    built_in=scan(roots)
    custom=scan([profile/'Liveries'])
    # Prefer stock skins for multiplayer. Use local custom skins only if
    # there is no stock civilian candidate for that aircraft.
    for model,skins in custom.items():
        if model not in built_in:
            built_in[model]=skins
            logging.info('Arrival livery for %s is local custom content; other clients may need it.',model)
    return dict(sorted(built_in.items()))

def lua_table(mapping):
    # Only simple ASCII identifiers from actual directories are serialised.
    # No scripts, arbitrary code or texture content cross into the mission.
    parts=[]
    for model,skins in sorted(mapping.items()):
        if not isinstance(model,str) or not SAFE.fullmatch(model) or not isinstance(skins,list):
            raise ValueError('Invalid arrival livery mapping')
        if any(not isinstance(s,str) or not SAFE.fullmatch(s) for s in skins):
            raise ValueError('Invalid arrival livery ID')
        if skins:
            parts.append('['+json.dumps(model)+']={'+','.join(json.dumps(s) for s in skins)+'}')
    return '{'+','.join(parts)+'}'
