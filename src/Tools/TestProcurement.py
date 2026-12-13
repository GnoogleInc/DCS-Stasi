"""Reference join and optional headless Chromium test of the actual Market UI."""
import json, re, shutil, subprocess, sys, tempfile
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'Commander'))
import CommanderServer as C

def weapon(item,label=None):
    return {'kind':'weapon','item':item,'label':label or item,'price':1000,'mass':200}
catalog={'b':weapon('weapons.missiles.AIM_120'), 'c':weapon('weapons.missiles.AIM_120C'),
         'd':weapon('weapons.missiles.AIM_120D'), 'r':weapon('weapons.missiles.P_73'),
         'part':{'kind':'part','item':'test-crate','label':'Test crate','price':100,'mass':100}}
compat=C.compatible_weapons(catalog)
assert compat['items']['b']=={'label':'AIM-120B','family':'AIM-120'}
assert compat['items']['c']=={'label':'AIM-120C','family':'AIM-120'}
assert 'd' not in compat['items']
assert {'b','c'}<=set(compat['aircraft']['F-16C_50'])
assert not {'b','c'}&set(compat['aircraft']['Su-25T'])
assert 'r' in compat['aircraft']['Su-25T']
assert 'b' not in C.compatible_weapons(dict(catalog,duplicate=catalog['b']))['items']
assert 'b' not in C.compatible_weapons({k:v for k,v in catalog.items() if k!='b'})['items']
assert C.compatible_weapons({'new_sku':catalog['b']})['aircraft']['F-16C_50']==['new_sku']
print('PASS: exact live warehouse join, separate variants, no invented variant, missing/duplicate exclusion, stable ID despite SKU changes')
browser=shutil.which('chromium') or shutil.which('chromium-browser') or shutil.which('google-chrome')
if not browser:
    print('SKIP: optional headless Chromium test (browser not installed)');sys.exit(0)
html=(root/'Commander'/'Commander.html').read_text(encoding='utf-8')
script=html.split('<script>',1)[1].split("let aircraftQuery=",1)[0]
state={'campaign':'test','catalog':catalog,'weaponCompatibility':compat,'prices':{'F-16C_50':1,'Su-25T':1,'C-130J-30':1},'fleet':[{'type':'F-16C_50','status':'parked'}],'availableCash':100000,'moving':False,'connected':True,'hq':'test'}
tests='''
const check=(b,m)=>{if(!b)throw Error(m)};
const pick=(id,v)=>{$(id).value=v;$(id).dispatchEvent(new Event('change'))};
try {
 freight();check($('procureAir').value==='F-16C_50','owned first');pick('procureFamily','AIM-120');
 check([...$('procureVariant').options].map(o=>o.text).join(',')==='AIM-120B,AIM-120C','variant labels');
 pick('procureVariant','b');$('numb').value='2';document.querySelector('[data-add="b"]').click();check(cart.b===2,'add B');
 pick('procureVariant','c');document.querySelector('[data-add="c"]').click();check(cart.c===1&&cart.b===2,'mixed manifest');
 pick('procureAir','Su-25T');check(!$('procureFamily').innerText.includes('AIM-120'),'aircraft filter');
 pick('procureAir','C-130J-30');check($('matches').textContent.includes('No mapped weapon'),'empty state');
 pick('procureMode','part');check(!!$('numpart')&&!$('numb'),'CTLD filter');
 pick('procureMode','all');check(!!$('numd'),'unfiltered fallback');
 check(cart.b===2&&cart.c===1,'manifest retained');
 state.campaign='changed';freight();check(Object.keys(cart).length===0,'session reset');
 $('result').textContent='PASS_BROWSER';
} catch(e){$('result').textContent='FAIL_BROWSER '+e.message;}
'''
with tempfile.TemporaryDirectory() as d:
    fixture=Path(d)/'fixture.html';fixture.write_text('<!doctype html><meta charset="utf-8"><div id="notice"></div><div id="freight"></div><div id="result"></div><script>'+script+'\nstate='+json.dumps(state)+';\n'+tests+'</script>',encoding='utf-8')
    r=subprocess.run([browser,'--headless','--no-sandbox','--disable-gpu','--disable-dev-shm-usage','--dump-dom',fixture.as_uri()],capture_output=True,text=True,timeout=30)
    match=re.search(r'<div id="result">(.*?)</div>',r.stdout,re.S)
    assert match and match[1]=='PASS_BROWSER', (match[1] if match else r.stderr[-1500:])
print('PASS: real browser aircraft/family/variant selectors, independent quantities, mixed cart, CTLD and unfiltered modes, empty state and session reset')
