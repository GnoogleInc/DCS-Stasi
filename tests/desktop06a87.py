"""Run with Python from the checkout. Uses only temporary profiles and mock DCS."""
import os
import sys
import threading
import tempfile
import json
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from http.server import ThreadingHTTPServer

sys.path.insert(0,'rebuild')
import desktop, campaign04, commander03, inventory05, territory06, economy05, release, world04


def campaign(host,mode):
    profile=host.profiles[mode]
    root=profile/'StasiDebug'
    root.mkdir(parents=True,exist_ok=True)
    c=campaign04.Campaign(SimpleNamespace(root=root,profile=profile))
    c.setup_world()
    c.stage_development_build('1'*64)
    return c


def test_browser(host):
    from playwright.sync_api import sync_playwright
    requests=[]
    def record(q):
        requests.append(q)
        host.details=dict(local='http://127.0.0.1:'+str(web.server_port),mode=q['mode'],
                          mission='Missions/Stasi/Test.miz',game='192.168.1.4:10308',gamePassword='test')
        host.phase='running'
    with ThreadingHTTPServer(('127.0.0.1',0),desktop.handler(host)) as app, \
         ThreadingHTTPServer(('127.0.0.1',0),commander03.handler(commander03.Reader(Path('missing.log')))) as web, \
         patch.object(desktop.desktop_update,'check',return_value=('a'*40,'b'*40)), \
         patch.object(host,'start',record),sync_playwright() as pw:
        for server in (app,web):
            threading.Thread(target=server.serve_forever,daemon=True).start()
        b=pw.chromium.launch(executable_path=os.environ.get('STASI_TEST_CHROMIUM'))
        page=b.new_page(viewport=dict(width=1380,height=850))
        errors=[]
        page.on('pageerror',lambda e:errors.append(str(e)))
        base='http://127.0.0.1:'+str(app.server_port)
        assert page.request.post(base+'/host',data={}).status==403
        page.goto(base)
        page.wait_for_function('phase==="idle"')
        assert page.request.post(base+'/control',data={'action':'quit'}).status==403
        page.click('#checkUpdate',timeout=5000)
        page.wait_for_selector('#installUpdate',timeout=6000)
        assert page.locator('#quitApp').is_enabled()
        assert page.locator('#resume').is_enabled()
        rail=page.locator('nav').bounding_box()
        page.click('#load')
        page.locator('#list button:enabled').first.click()
        page.click('[data-mode=dedicated]')
        if os.environ.get('STASI_TEST_IMAGE'):
            page.screenshot(path=os.environ['STASI_TEST_IMAGE'])
        page.click('#start')
        page.frame_locator('#embed').locator('#theatre').wait_for(timeout=8000)
        assert requests[0]['share'] and requests[0]['mode']=='dedicated'
        frame=page.frame_locator('#embed')
        frame.locator('#tabs').wait_for(state='hidden',timeout=5000)
        frame.locator('#mapStock').click(timeout=5000)
        frame.locator('#stockClose').wait_for(timeout=5000)
        assert page.locator('nav').bounding_box()==rail
        page.click('[data-page=Campaign]')
        page.frame_locator('#embed').locator('#campaignDetail').wait_for(timeout=5000)
        assert page.locator('nav').bounding_box()==rail
        page.click('[data-page=home]')
        assert page.locator('nav').bounding_box()==rail
        assert page.locator('#stopHost').is_enabled()
        page.once('dialog',lambda dlg:dlg.dismiss())
        page.click('#stopHost',timeout=5000)
        assert host.phase=='running'
        assert 'Test.miz' not in page.locator('#connectionInfo').inner_text()
        host.phase='idle';host.details={}
        page.wait_for_function('phase==="idle"')
        page.click('#new')
        page.click('[data-mode=local]')
        page.click('#start')
        page.wait_for_function('phase==="running"')
        assert requests[-1]['choice']=='new' and requests[-1]['mode']=='local'
        assert not errors,errors
        b.close()
        for server in (app,web):
            server.shutdown()


with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp)
    host=desktop.Desktop(lambda _:None,home)
    assert host.view(True)['saves']==[]
    c=campaign(host,'local')
    host.choice='new'
    host.stage(c)
    assert c.next_state()['fleet']=='new'
    data=dict(version=5,release=release.CURRENT,theatre=release.THEATRE,orders=[],fleet='a:Su-25T',
              seconds=75,territory=territory06.opening(),opening_policy=territory06.OPENING_POLICY,
              inventory=inventory05.stock_for(dict(fleet='new',orders=[])),
              economy=economy05.initial(dict(orders=[]),commander03.CONFIG),
              world=dict(stands={},flight=None,weather=world04.DEFAULT))
    campaign04.validate(data)
    c.store(data)
    rows=host.view(True)['saves']
    assert len(rows)==1 and rows[0]['valid']
    host.choice=rows[0]['id']
    host.stage(c)
    assert not c.selection['next'] and c.next_state()==data
    other=campaign(host,'dedicated')
    host.stage(other)
    assert other.next_state()==data and c.next_state()==data
    other.refresh_world()
    assert other.ready_path and other.ready_path.exists(),other.world_error
    host.choice='new'
    host.stage(other)
    assert other.next_state()['fleet']=='new' and c.next_state()==data
    host.choice='import'
    host.imported=json.loads(c.files(c.root)[0].read_bytes())
    host.stage(other)
    assert other.next_state()==data
    host.imported['data']['seconds']=111
    try:
        host.stage(other)
        raise AssertionError('tampered save accepted')
    except ValueError:
        pass
    assert other.next_state()==data
    if os.environ.get('STASI_TEST_CHROMIUM'):
        test_browser(host)
print('Desktop campaign discovery, same-profile resume, cross-profile hosting, import and integrity passed')
