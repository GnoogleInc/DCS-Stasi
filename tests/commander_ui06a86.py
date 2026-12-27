"""Optional Playwright check with the selected catalogue and simulated HTTP replies."""
from pathlib import Path
import json,sys,os
sys.path.insert(0,'rebuild')
import commander_map, commander03, frontline21, release
from playwright.sync_api import sync_playwright
s=frontline21.catalogue()
state=dict(status='recent',hook='active',admitted=True,territoryReady=True,elapsed=460,territory={str(k['id']):k['owner'] for k in s['sites']},cash=90000,groundControl=dict(session='a'*32,enabled=True),terrainRows=224,fogOfWar=False,deployZones=[],journeys=[],enemyObjectives=[dict(site=120,action='cap',score=83,reason='guard-base',status='selected')],enemy=dict(seconds=460,commander=dict(mode='defend',reason='Repeated contacts',priority='air',site=release.HQ.upper(),review=900)),enemyLiveFlights={'15':dict(group='G',site=120,job='cap',phase='airborne',position=dict(x=60000,z=50000),fuel=88,path=[dict(x=60000,z=60000,y=0,speed=0),dict(x=-120000,z=32000,y=5000,speed=160),dict(x=40000,z=-20000,y=0,speed=90)],workIndex=2)})
state['territory']['120']='neutral'
state['enemyPresence']=dict(seconds=460,verified=1,pending=0,airborne=1,missing=0,
                            cruise='fired',cruiseCount=2,cruiseAt=123,ballistic='tasked')
orders=[]
errors=[]
def serve(route):
 url=route.request.url.split('local')[-1]
 if url=='/':return route.fulfill(body=commander03.commander_page(commander03.HTML),content_type='text/html')
 if url.startswith('/api/terrain'):return route.fulfill(body=commander_map.relief({i:[0 if j<80 else 10 for j in range(224)]for i in range(224)}),content_type='image/png')
 if url=='/api/ground':orders.append(route.request.post_data_json);return route.fulfill(json={'id':'1'*32})
 route.fulfill(json={'/api/sites':s,'/api/state':state,'/api/reference':{'captureCost':{'ground':5000,'air':15000},'goods':{},'manualGround':[]},'/api/catalog':[]}.get(url,{}))
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path=os.environ.get('STASI_TEST_CHROMIUM'))
 page=b.new_page(viewport={'width':1480,'height':890});page.set_default_timeout(5000)
 page.route('**/*',serve)
 page.on('pageerror',lambda e:errors.append(str(e)))
 for mode in ('Ground','Air'):
    page.goto('http://local/')
    page.wait_for_selector('#theatre image')
    page.click('#toggleCapture')
    page.select_option('#captureTarget','120')
    page.click('#capture'+mode)
    page.wait_for_function("groundRequest !== null")
    assert orders[-1]=={'action':'capture','site':120,'mode':mode.lower()}
    assert page.locator('#captureAir').is_disabled()
 page.get_by_role('tab',name='Enemy',exact=True).click()
 report=page.locator('#enemyReport').inner_text()
 assert '2 fired · first at 00:02:03' in report and 'Ordered · awaiting shot' in report,report[:1100]
 page.get_by_role('tab',name='Map',exact=True).click()
 page.click('#toggleRed')
 page.select_option('#redFlight','15')
 page.click('#redFocus')
 assert page.locator('#deskShapes polyline').count()==1
 assert 'Repeated contacts' in page.locator('#redPanel').inner_text()
 assert '5,000 m' in page.locator('.wpList').inner_text()
 page.click('#redPaths')
 assert page.locator('#deskShapes polyline').count()==0
 page.click('#redPaths')
 state['fogOfWar']=True
 page.wait_for_function("!document.querySelector('#deskShapes polyline')")
 assert 'Repeated contacts' not in page.locator('#redPanel').inner_text()
 rail=page.locator('#tabs').bounding_box()
 assert 'Logistics' not in page.locator('#tabs').inner_text()
 for name in ('Overview','Ground forces','Enemy','Intelligence','Campaign','Treasury','Quick reference','Debug','Map'):
    page.get_by_role('tab',name=name,exact=True).click()
    page.locator('.content').evaluate('(e)=>e.scrollTop=500')
    assert page.locator('#tabs').bounding_box()==rail,name
 page.click('#mapStock')
 view=page.locator('#theatre').get_attribute('viewBox')
 for name in ('Orders','Supplies','Warehouse','Buy'):
    page.click(f'[data-stock-page="{name}"]')
    assert page.locator(f'[data-stock-page="{name}"]').get_attribute('aria-pressed')=='true'
    assert page.locator('#theatre').get_attribute('viewBox')==view
    assert page.locator('#tabs').bounding_box()==rail
 assert page.locator('#supplyBuyAmount').is_visible()
 page.click('#stockClose')
 page.set_viewport_size(dict(width=820,height=800))
 page.click('#toggleCapture')
 assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
 assert not errors,errors
 b.close()
print('Both dispatch modes, queue lock, AI overlay, fog, logistics and narrow layout passed')
