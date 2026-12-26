"""Syria campaign checkpoints. No browser or mission filesystem access required."""
import hashlib
import strategy
import operations as field_services
import world04
import inventory05
import economy05
import player_economy
from economy_worker import EconomyWorker
import enemy06
import enemy07
import enemy_loadout09
import enemy_intel13
import enemy_tracks
import enemy_upgrade16
import enemy_counter18
import territory06
import supply06
import ground06
import transport07
import release
from manage04 import Management,verify_orders,MAX,CONFIG
import json
import logging
import os
import re
import secrets
import threading
import time
import zlib
from contextlib import contextmanager

ID = re.compile(r'[0-9a-f]{32}')
ROW = re.compile(r'[aohlr]:[A-Za-z0-9_ /.-]{1,80}')
FINAL = {'collected','complete','lost','rejected','review'}


def checksum(text):
    return '%08x' % zlib.adler32(text.encode('ascii'))


def atomic(path, data):
    tmp = path.with_suffix('.tmp')
    with tmp.open('wb') as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    if tmp.read_bytes()!=data:
        raise OSError('Checkpoint verification failed')
    os.replace(tmp,path)


def validate(data):
    if data.get('release')!=release.CURRENT or type(data.get('version')) is not int or data['version']!=5:
        raise ValueError('Save is not from the current release. Start a new campaign.')
    if data['theatre']!='Syria' or type(data['seconds']) is not int or not 0<=data['seconds']<10**9:
        raise ValueError('Invalid campaign header')
    rows=data['fleet'].split('|')
    if not 1<=len(rows)<=250 or not all(ROW.fullmatch(row) for row in rows):
        raise ValueError('Invalid fleet')
    seen=set()
    for o in data['orders']:
        if not ID.fullmatch(o['id']) or o['id'] in seen or o['action'] not in ('supplier','receipt','aircraft','capture','supplies'):
            raise ValueError('Invalid order')
        seen.add(o['id'])
        if o['status']=='restart':
            if (o['action']=='supplier' and o['kind'] not in ('C-130','IL-76MD')) or o['action'] not in ('supplier','aircraft'):
                raise ValueError('Invalid interrupted delivery')
        elif o['status'] not in FINAL:
            raise ValueError('Invalid order state')
        if type(o['cost']) is not int or o['cost']<0 or (o['cost']==0 and (data['version']<5 or o['action'] not in ('aircraft','supplier','supplies'))) or not isinstance(o['basket'],dict):
            raise ValueError('Invalid manifest')
    verify_orders(data)
    economy05.validate_outages(data.get("outages",{}),data["seconds"])
    ground06.validate_charters(data.get("charters","none"),data["orders"])
    if data["version"]>=3:
        inventory05.validate_stock(data["inventory"])
    if 'airbase_inventory' in data:
        if data['version']!=5:
            raise ValueError('Secondary stock requires a territory checkpoint')
        inventory05.validate_sites(data['airbase_inventory'],data['territory'])
    if 'supply_ledger' in data:
        if data['version']!=5:
            raise ValueError('Supply ledger requires a version-5 checkpoint')
        ground=ground06.validate(data.get('ground',[]),data['territory'])
        supply06.validate(data['supply_ledger'],data['territory'],data['orders'],ground)
    elif 'ground' in data:
        raise ValueError('Ground records require a supply ledger')
    elif any(supply06.quantity(o) for o in data['orders']):
        raise ValueError('Missing supply ledger')
    field_services.validate(data)
    if data["version"]>=2:
        world04.valid_world(data)
    if data['version']==5:
        territory06.validate_capture_losses(data['territory'],data['world'].get('garrisonLosses',[]))
    if data['version']==5:
        enemy_counter18.validate_ownership(data['territory'],data.get('enemy',{}).get('counterattacks',{}),data['world'].get('garrisonLosses',[]))
    if 'enemy' in data:
        enemy06.validate(data['enemy'],CONFIG,data['seconds'],data.get('world',{}).get('garrisonLosses',[]))
    return data


def encode(data):
    return json.dumps(data,sort_keys=True,separators=(',',':'),allow_nan=False).encode()


def read(path):
    if path.stat().st_size>MAX:
        raise ValueError('File too large')
    return unpack(json.loads(path.read_bytes()))


def unpack(envelope):
    if not isinstance(envelope,dict) or set(envelope)!={'data','sha256'}:
        raise ValueError('Invalid save')
    data=envelope['data']
    if hashlib.sha256(encode(data)).hexdigest()!=envelope['sha256']:
        raise ValueError('Digest mismatch')
    return validate(data)


def inventory_view(data):
    # Display-only snapshot. Never use it to authorize a purchase.
    fleet={}
    for row in data.get('fleet','').split('|'):
        if row.startswith('a:'):
            kind=row[2:]
            fleet[kind]=fleet.get(kind,0)+1
    if data.get('fleet')=='new':
        from opening_stock import fleet as opening_fleet
        fleet=opening_fleet()
    received={}
    for order in data['orders']:
        if order['status']=='complete':
            for key,count in order['basket'].items():
                received[key]=received.get(key,0)+count
    journeys=[]
    if data.get('charters','none')!='none':
        for row in data['charters'].split('|'):
            _,site,mode,age,x,z,*rest=row.split(':')
            journeys.append(dict(site=int(site),mode=mode,age=int(age),x=int(x),z=int(z)))
    return dict(charters=journeys,groundLimit=ground06.LIMIT,seconds=data['seconds'],fleet=fleet,ammo=inventory05.stock_for(data),
                territory=territory06.initial(data),orders=data['orders'],received=received,
                airbaseAmmo=inventory05.validate_sites(data.get('airbase_inventory',{}),territory06.initial(data)),
                supplies=supply06.projection(supply06.initial(data),data['orders'],data['orders']),ground=data.get('ground',[]))


class Campaign(Management,world04.HostWorld):
    def __init__(self,bridge):
        self.b=bridge
        self.archive_root=bridge.profile/'StasiCampaign'/'Syria'
        # Release-scoped storage: an upgrade never silently imports older campaigns.
        self.root=self.archive_root/release.CURRENT
        self.root.mkdir(exist_ok=True,parents=True)
        self.setup()
        self.packet=bridge.root/'restore.txt'
        self.packet.unlink(missing_ok=True)
        self.defeat_file=bridge.root/'defeat.txt'
        self.defeat_file.unlink(missing_ok=True)
        self.economy={}
        self.enemy={}
        self.enemy_settings=enemy06.default_settings()
        self.territory=territory06.opening()
        self.services=field_services.validate(dict(seconds=0))
        self.outages={}
        self.boot=self.session=None
        self.message='Damaged selection. Choose a backup or start fresh.' if self.blocked else 'Waiting for Foundation '+release.CURRENT
        self.pos=0
        self.identity=None
        self.partial=b''
        self.parts={}
        self.latest=0
        self.saved_seconds=None
        self.inventory_view=None
        self.secondary_inventory={}
        self.supplies=None
        self.ground=[]
        self.transfers=[]
        self.enemy_grants={}
        self.enemy_manifest=bridge.root/'enemy-aircraft.txt'
        self.enemy_manifest.unlink(missing_ok=True)
        self.ground_budget=bridge.root/'ground-budget.txt'
        self.ground_budget.unlink(missing_ok=True)
        self.player_budget=bridge.root/'player-budget.txt'
        self.player_budget.unlink(missing_ok=True)
        self.weapon_total=self.weapon_committed=self.weapon_refunded=self.weapon_refund_committed=0
        self.fallback=False

    def read_enemy_settings(self):
        path=self.root/'enemy-aircraft.json'
        if not path.exists():
            return enemy06.default_settings()
        if path.stat().st_size>16384:
            raise ValueError('Enemy settings file too large')
        return enemy06.validate_settings(json.loads(path.read_bytes()))

    def enemy_settings_view(self):
        with self.guard:
            return dict(settings=self.read_enemy_settings(), defaults=enemy06.default_settings(),
                        options=enemy06.ROLE_MODELS, labels=[row[1] for row in enemy06.TIERS],
                        prices={model:CONFIG['aircraft_prices'][model]
                                for models in enemy06.ROLE_MODELS.values() for model in models},
                        session=self.session if self.loaded and self.b.startup_gate()=='ready' else None)

    def set_enemy_settings(self,settings,session):
        with self.guard:
            if not self.loaded or not self.session or session!=self.session or self.blocked or self.b.startup_gate()!='ready':
                raise RuntimeError('Wait for Campaign READY before editing enemy settings.')
            checked=enemy06.validate_settings(settings)
            atomic(self.root/'enemy-aircraft.json',encode(checked))
            self.enemy_settings=checked
            return self.enemy_settings_view()

    def load(self):
        self.fallback=False
        files=self.files(self.root)
        for path in files:
            try:
                return read(path)
            except (ValueError,KeyError,TypeError,AttributeError,RecursionError):
                self.fallback=True
                logging.warning('Damaged save %s',path)
        if files:
            raise RuntimeError('No valid campaign snapshot. Restore a backup before hosting.')
        return dict(seconds=0,fleet='new',orders=[])

    def publish_player_budget(self,session=None):
        session=session or self.session
        if session:
            discount=economy05.policy(CONFIG,economy05.productive(self.territory,self.outages))['factory_discount']
            book=getattr(self.b,'book',{})
            saved_session,saved=getattr(self.b,'saved_orders',(None,{}))
            reserved=0
            if book.get('session')==session:
                for order in book['orders']:
                    state=saved.get(order['id'],'submitted') if saved_session==session else 'submitted'
                    if order['status']!='rejected' and not economy05.charged(dict(order,status=state)):
                        reserved+=order['cost']
            cash=self.economy['cash']
            debt=self.economy.get('weapon_debt',0)
            allowance=max(0,cash-reserved-CONFIG['cash_reserve']-debt-self.services['blueDue'])
            wire=f"{session}|{cash}|{debt}|{discount}|{allowance}|{self.weapon_committed}|{self.weapon_refund_committed}"
            try:
                atomic(self.player_budget,wire.encode('ascii'))
            except OSError:
                logging.exception('Player treasury display sync deferred')

    def plan_enemy(self,state,territory,seconds,services):
        floor=max(CONFIG.get('cash_reserve',0),CONFIG['starting_cash']*self.enemy_settings['reservePercent']//100)
        state['commander']=strategy.decide(state,territory,seconds,floor,services['regroup'])

    def begin(self,boot):
        self.activate()
        data=self.load()
        session=secrets.token_hex(16)
        self.territory=territory06.initial(data)
        self.services=field_services.validate(data)
        self.outages=data.get('outages',{})
        self.supplies=supply06.initial(data)
        self.ground=ground06.validate(data.get('ground',[]),self.territory)
        self.transfers=self.supplies.get('transfers',[])
        self.economy=economy05.initial(data,CONFIG)
        self.weapon_total=self.weapon_committed=self.weapon_refunded=self.weapon_refund_committed=0
        self.publish_player_budget(session)
        self.enemy_settings=self.read_enemy_settings()
        self.enemy=enemy06.initial(dict(data,economy=self.economy),CONFIG)
        if 'commander' not in self.enemy:
            self.plan_enemy(self.enemy,self.territory,data['seconds'],self.services)
        self.enemy_grants={}
        flight='|'.join(o['id']+':'+o['kind'] for o in data['orders'] if o['status']=='restart') or 'none' 
        wire=';'.join([boot,session,str(data['seconds']),data['fleet'],flight])
        ammo,manifest=inventory05.restore(data)
        credit=supply06.construction_credit(self.supplies,self.ground)
        wire+=';'+';'.join(world04.wire(data)+[ammo+'/'+str(credit)+'/'+ground06.wire(self.ground)+'~'+transport07.wire(self.transfers)+"~"+data.get("charters","none")+"~"+economy05.outage_wire(self.outages)+"~"+data.get("services",{}).get("wire",field_services.EMPTY),manifest])
        wire+=';'+territory06.loss_wire(data)+';'+territory06.capture_wire(self.territory,data.get("enemy",{}).get("counterattacks",{}))
        wire+=';%d:0'%self.economy['carry']
        with self.b.lock:
            self.defeat_file.unlink(missing_ok=True)
            self.ground_budget.unlink(missing_ok=True)
            self.b.territory_view=(session,self.territory.copy())
            self.b.enemy_view=(session,enemy06.summary(self.enemy,data['seconds'],self.territory,data.get('world',{}).get('garrisonLosses',[]),CONFIG,self.enemy_settings))
            self.b.enemy_view[1]['rate']=enemy06.policy(CONFIG,economy05.productive(self.territory,self.outages))['rate']
            self.b.economy_view=(session,self.economy.copy(),data['orders'],data['seconds'])
            self.b.saved_orders=(session,{o['id']:o['status'] for o in data['orders']})
            self.b.supply_view=(session,self.supplies,data['orders'])
            self.inventory_view=inventory_view(data)
            self.secondary_inventory=self.inventory_view['airbaseAmmo']
            # Startup cannot finish without this manifest. Publish it before
            # releasing the restore packet; a failed write is retried by resume.
            atomic(self.enemy_manifest,enemy07.manifest(session,self.enemy,self.territory,seconds=data['seconds'],commitment=enemy06.progression(self.territory,self.enemy_settings,seconds=data['seconds'])['commitment']))
            atomic(self.b.root/('market-'+session+'.json'),encode(dict(session=session,orders=data['orders'])))
            atomic(self.packet,(wire+';'+checksum(wire)).encode('ascii'))
        self.session,self.boot=session,boot
        self.garrison_losses=data.get('world',{}).get('garrisonLosses',[])
        self.baseline={o["id"]:o["status"] for o in data["orders"]}
        self.parts={}
        self.latest=0
        self.saved_seconds=data['seconds']
        self.checkpoint_data=data if data.get('version')==5 else None
        self.message='Loading campaign at %ds'%data['seconds']
        logging.info(self.message)

    def commit(self,seconds,raw):
        rows,results,*extra=raw.split(';')
        flight_wire=extra.pop() if len(extra)==8 else None
        outcomes={}
        for pair in results.split('|') if results else []:
            key,state=pair.split(':')
            if not ID.fullmatch(key) or key in outcomes or state not in ('restart','applied','complete','lost','review','rejected'):
                raise ValueError('Invalid or repeated receipt')
            outcomes[key]=state
        if self.saved_seconds is not None and seconds<self.saved_seconds:
            raise ValueError('Campaign clock went backwards')
        with self.b.lock:
            book=json.loads((self.b.root/('market-'+self.session+'.json')).read_bytes())
        if book['session']!=self.session or not set(self.baseline).issubset({o['id'] for o in book['orders']}):
            raise ValueError('Incomplete or mismatched Market journal')
        orders=[]
        for o in book['orders']:
            # The mission snapshot, not a later browser poll, defines this cut.
            if o['id'] in self.baseline and self.baseline[o['id']]!='restart':
                state=self.baseline[o['id']]
            else:
                result=outcomes.get(o['id'])
                if result is None:
                    if self.baseline.get(o['id'])=='restart':
                        result='restart'
                    elif o['status']=='rejected':
                        result='rejected'
                    else:
                        continue
                state=('collected' if o['action'] in ('receipt','capture') else 'restart') if result=='applied' else result
            orders.append(dict(o,status=state))
        ground_wire=extra.pop() if len(extra)==7 else None
        if len(extra) in (4,5,6):
            stock,secondary=inventory05.parse_snapshot(extra.pop())
        else:
            stock=inventory05.stock_for(dict(orders=orders))
            secondary=self.secondary_inventory.copy()
        if not set(self.secondary_inventory)<=set(secondary):
            raise ValueError('Previously observed airbase inventory missing from checkpoint')
        capture_wire=extra.pop() if len(extra)==5 else None
        next_world=world04.snapshot(extra,orders)
        if not set(getattr(self,'garrison_losses',[])).issubset(next_world.get('garrisonLosses',[])):
            raise ValueError('Garrison losses cannot regenerate')
        next_territory=territory06.from_capture_wire(capture_wire,next_world.get('garrisonLosses',[])) if capture_wire is not None else self.territory.copy()
        flight_wire,track_wire=enemy_tracks.split(flight_wire)
        flight_wire,outcome_wire=enemy07.split_outcomes(flight_wire)
        flight_wire,counter_wire=enemy_counter18.split(flight_wire)
        counter=enemy_counter18.confirm(self.enemy.get('counterattacks',{}),counter_wire,seconds,self.territory,next_territory=next_territory)
        enemy_counter18.validate_reversion(self.territory,next_territory,counter,next_world.get('garrisonLosses',[]))
        counter=enemy_counter18.confirm(counter,None,seconds,next_territory)
        enemy_counter18.validate_ownership(next_territory,counter,next_world.get('garrisonLosses',[]))
        # Settle the elapsed period with the previous verified owners.
        charters="none"
        cargo_wire=None
        service_wire=field_services.EMPTY
        next_outages=self.outages
        if ground_wire is not None:
            ground_wire,cargo_wire,charters,damage_wire,service_wire=ground_wire.split('~')
            next_outages=economy05.parse_outages(damage_wire,seconds)
        earning=economy05.productive(self.territory,self.outages)
        productive=economy05.productive(next_territory,next_outages)
        calculate_income=getattr(self,'calculate_income',economy05.income)
        calculate_policy=getattr(self,'calculate_policy',economy05.site_policy)
        next_economy=economy05.advance(self.economy,self.saved_seconds,seconds,orders,CONFIG,earning,
                                       calculate_income=calculate_income,calculate_policy=calculate_policy)
        next_enemy=enemy06.advance(self.enemy,self.saved_seconds,seconds,earning,
                                   getattr(self,'garrison_losses',[]),next_world.get('garrisonLosses',[]),CONFIG,
                                   calculate_income=calculate_income,calculate_policy=calculate_policy)
        flight_wire,upgrade_wire=enemy_upgrade16.split(flight_wire)
        flight_wire,recon_wire=enemy_intel13.split(flight_wire)
        flight_states,loadout_requests=enemy_loadout09.split(flight_wire)
        operations=enemy07.advance(self.enemy,flight_states)
        next_enemy['airframes']=enemy07.recovered_rows(self.enemy,flight_states,self.territory)
        results=enemy07.merge_outcomes(self.enemy.get('sortieResults',{}),outcome_wire,self.session,next_enemy['airframes'])
        if results:
            next_enemy['sortieResults']=results
        if operations:
            next_enemy['operations']=operations
        else:
            next_enemy.pop('operations',None)
        intel=enemy_intel13.merge(self.enemy.get('intel',{}),recon_wire,next_enemy['airframes'],seconds)
        if intel:
            next_enemy['intel']=intel
        tracks=enemy_tracks.merge(self.enemy.get('tracks',{}),track_wire,self.session,next_enemy['airframes'],seconds)
        if tracks:
            next_enemy['tracks']=tracks
        else:
            next_enemy.pop('tracks',None)
        upgrades=enemy_upgrade16.confirm(self.enemy.get('upgrades',{}),upgrade_wire,seconds)
        if upgrades:
            next_enemy['upgrades']=upgrades
        if counter:
            next_enemy['counterattacks']=counter
        if ground_wire is None and self.ground:
            raise ValueError('Ground snapshot missing')
        if cargo_wire is None and self.transfers:
            raise ValueError('Supply transport snapshot missing')
        next_ground=ground06.advance(self.ground,ground06.parse(ground_wire,next_territory) if ground_wire is not None else [],next_territory)
        next_transfers=transport07.advance(self.transfers,transport07.parse(cargo_wire,next_ground) if cargo_wire is not None else [],next_ground,len(self.ground))
        next_supplies=supply06.advance(self.supplies,next_territory,orders,next_ground,next_transfers)
        service=field_services.parse(service_wire,seconds,next_ground,next_transfers)
        next_enemy,red_due=field_services.settle(self.services,service,next_enemy,'red',self.services['redDue'])
        self.plan_enemy(next_enemy,next_territory,seconds,service)
        if seconds>self.saved_seconds:
            priority=next_enemy['commander']['priority']
            reserve=self.enemy_settings['reservePercent']
            purchases={
                'air':lambda state:enemy06.procure(state,seconds,productive,CONFIG,self.enemy_settings,
                    regroup=state['commander']['mode']=='recover',
                    blocked_bases={k[1:] for k,t in service['repairs'].items() if t>seconds}),
                'ground':lambda state:enemy_counter18.procure(state,seconds,next_territory,CONFIG,reserve),
                'reinforce':lambda state:enemy_upgrade16.procure(state,seconds,next_territory,next_world.get('garrisonLosses',[]),CONFIG,reserve),
            }
            # A priority changes who can spend first, never the price or reserve.
            previous_orders=len(next_enemy.get('counterattacks',{}))
            first='air' if priority=='survey' else priority
            for action in sorted(purchases,key=lambda name:name!=first):
                next_enemy=purchases[action](next_enemy)
            if len(next_enemy.get('counterattacks',{}))!=previous_orders:
                # Put a newly funded operation into this same outgoing plan.
                self.plan_enemy(next_enemy,next_territory,seconds,service)
        next_grants=self.enemy_grants
        if flight_states not in (None,'pending'):
            next_enemy,next_grants=enemy_loadout09.authorize(next_enemy,loadout_requests,self.enemy_grants,next_territory,CONFIG,
                commitment=enemy06.progression(next_territory,self.enemy_settings,seconds=seconds)['commitment'],seconds=seconds)
        enemy_view=enemy06.summary(next_enemy,seconds,next_territory,next_world.get('garrisonLosses',[]),CONFIG,self.enemy_settings)
        enemy_view['rate']=enemy06.policy(CONFIG,productive)['rate']
        with self.b.lock:
            # Re-read reservations while holding the same lock as Market.
            # Do not debit cash that has already been committed to other orders.
            latest_book=json.loads((self.b.root/('market-'+self.session+'.json')).read_bytes())
            if latest_book['session']!=self.session:
                raise ValueError('Mismatched Market journal')
            confirmed={o['id']:o for o in orders}
            reserved=sum(o['cost'] for o in latest_book['orders']
                         if o['status']!='rejected' and confirmed.get(o['id'],o)['status']!='rejected'
                         and not economy05.charged(confirmed.get(o['id'],dict(o,status='submitted'))))
            weapon_cut=self.weapon_total
            refund_cut=self.weapon_refunded
            next_economy=player_economy.settle(next_economy,weapon_cut-self.weapon_committed,reserved,refund_cut-self.weapon_refund_committed)
            next_economy,blue_due=field_services.settle(self.services,service,next_economy,'blue',self.services['blueDue'],reserved)
            receipt=dict(wire=service_wire,blueDue=blue_due,redDue=red_due)
            data=validate(dict(version=5,release=release.CURRENT,opening_policy=territory06.OPENING_POLICY,territory=next_territory,inventory=stock,theatre='Syria',seconds=seconds,fleet=rows,orders=orders,
                           world=next_world,economy=next_economy,enemy=next_enemy,airbase_inventory=secondary,supply_ledger=next_supplies,ground=next_ground,charters=charters,outages=next_outages,services=receipt))
            self.store(data)
            self.checkpoint_data=data
            self.economy=next_economy
            self.weapon_committed=weapon_cut
            self.weapon_refund_committed=refund_cut
            self.supplies=next_supplies
            self.ground=next_ground
            self.transfers=next_transfers
            self.b.supply_view=(self.session,next_supplies,orders)
            self.enemy=next_enemy
            self.enemy_grants=next_grants
            self.b.enemy_view=(self.session,enemy_view)
            self.territory=next_territory
            self.services=dict(service,blueDue=blue_due,redDue=red_due)
            self.outages=next_outages
            self.b.territory_view=(self.session,next_territory.copy())
            self.b.economy_view=(self.session,next_economy.copy(),orders,seconds)
            self.b.saved_receipts=(self.session,{o['id']:o['kind'] for o in orders
                                  if o['action'] in ('supplier','aircraft','supplies') and o['status']=='complete'})
            self.garrison_losses=next_world.get('garrisonLosses',[])
            self.baseline={o['id']:o['status'] for o in orders}
            self.b.saved_orders=(self.session,self.baseline.copy())
            self.inventory_view=inventory_view(data)
            self.secondary_inventory=self.inventory_view['airbaseAmmo']
            self.publish_player_budget()
        try:
            credit=supply06.construction_credit(self.supplies,self.ground)
            atomic(self.ground_budget,(self.session+'|'+str(credit)).encode('ascii'))
        except OSError:
            logging.exception('Ground supply budget sync deferred until next checkpoint')
        try:
            atomic(self.enemy_manifest,enemy07.manifest(self.session,self.enemy,self.territory,self.enemy_grants,seconds=seconds,commitment=enemy06.progression(self.territory,self.enemy_settings,seconds=seconds)['commitment']))
        except (OSError,ValueError):
            logging.exception('Red aircraft manifest sync deferred until next checkpoint')
        self.saved_seconds=seconds
        self.world_dirty=True
        self.message='Saved at %ds · %s'%(seconds,time.strftime('%H:%M:%S'))
        logging.info('%s',self.message)

    def adjust_money(self,q,session):
        """Host-only signed adjustment saved before reporting success."""
        if (not isinstance(q,dict) or set(q)!={'faction','delta'} or q['faction'] not in ('blue','red')
                or type(q['delta']) is not int or not 0<abs(q['delta'])<=10**9):
            raise ValueError('Invalid treasury adjustment')
        with self.guard:
            if not self.loaded or self.blocked or not session or session!=self.session:
                raise RuntimeError('Wait for the active campaign before adjusting cash.')
            if self.checkpoint_data is None:
                raise RuntimeError('Save the campaign once before adjusting cash.')
            with self.b.lock:
                status=self.b._status()
                if not status['admitted'] or status['session']!=session:
                    raise RuntimeError('Wait for Campaign READY and a current mission heartbeat.')
                faction,delta=q['faction'],q['delta']
                current=self.economy if faction=='blue' else self.enemy
                if faction=='blue':
                    from market03 import summary
                    spendable=summary(self.b,CONFIG)['availableCash']
                else:
                    spendable=current['cash']
                if delta<0 and -delta>spendable:
                    raise RuntimeError('Cannot remove more than unreserved available cash.')
                updated=dict(current,cash=current['cash']+delta,adjustment=current.get('adjustment',0)+delta)
                if not 0<=updated['cash']<10**12 or not -10**12<updated['adjustment']<10**12:
                    raise RuntimeError('Treasury adjustment exceeds supported balance.')
                if faction=='blue':
                    updated['defeated']=False
                data=dict(self.checkpoint_data,economy=self.economy,enemy=self.enemy)
                data['economy' if faction=='blue' else 'enemy']=updated
                validate(data)
                self.store(data)
                self.checkpoint_data=data
                if faction=='blue':
                    self.economy=updated
                    self.publish_player_budget()
                    self.b.economy_view=(session,updated.copy(),data['orders'],data['seconds'])
                else:
                    self.enemy=updated
                    self.b.enemy_view=(session,enemy06.summary(updated,data['seconds'],self.territory,data['world'].get('garrisonLosses',[]),CONFIG,self.enemy_settings))
                self.world_dirty=True
                logging.info('Debug %s treasury adjustment %+d; balance %d',faction,delta,updated['cash'])
                return dict(faction=faction,delta=delta,cash=updated['cash'])

    def store(self,data):
        files=self.files(self.root)
        index=int(files[0].stem[5:])+1 if files else 1
        dest=self.root/('save-%012d.json'%index)
        encoded=encode(dict(data=data,sha256=hashlib.sha256(encode(data)).hexdigest()))
        if len(encoded)>MAX:
            raise ValueError('Campaign exceeds supported size')
        atomic(dest,encoded)
        if read(dest)!=data:
            raise OSError('Checkpoint read-back failed')
        for old in files[4:]:
            try:
                old.unlink(missing_ok=True)
            except OSError:
                logging.warning('Could not prune old checkpoint %s',old)

    def cleanup_restore(self):
        if not self.loaded:
            return
        try:
            self.packet.unlink(missing_ok=True)
        except OSError as exc:
            self.message='Campaign restored · waiting for restore file cleanup: '+str(exc)
            return
        if self.message.startswith('Campaign restored · waiting for restore file cleanup:'):
            self.message='Campaign restored · %ds · autosave every 60s'%self.saved_seconds

    def line(self,line):
        marker=release.prefix() if release.prefix() in line else None
        if marker is None:
            return
        prefix=line.split(marker,1)[0]
        if prefix and b'SCRIPTING' not in prefix:
            return
        text=line.split(marker,1)[1].rstrip(b'\r').decode('ascii','replace')
        if text.startswith('resume '):
            boot,_,tag=text[7:].partition(' ')
            if ID.fullmatch(boot) and (boot!=self.boot or (not self.loaded and not self.packet.exists())):
                if self.accept_world(tag):
                    self.begin(boot)
            return
        if not self.session:
            return
        if text.startswith('player weapon ledger '+self.session+' '):
            parts=text.split()
            if len(parts)==6 and all(value.isdecimal() for value in parts[-2:]):
                charged,refunded=map(int,parts[-2:])
                if self.weapon_total<=charged<10**12 and self.weapon_refunded<=refunded<=charged:
                    self.weapon_total,self.weapon_refunded=charged,refunded
            return
        if text.startswith('startup report '):
            parts=text.split()
            if len(parts)==5:
                _,_,identity,stage,challenge=parts
                if ((identity==self.session and self.loaded) or (identity==self.boot and stage=='restore')) and stage in (
                        'restore','warehouse','warehouse_error','enemy','secondary','slots','ready') and re.fullmatch(r'[a-f0-9]{1,64}',challenge):
                    atomic(self.b.root/'startup-report.txt',f'{identity}|{stage}|{challenge}'.encode('ascii'))
            return
        if text.startswith('restored '+self.session+' '):
            self.loaded=True
            self.message='Campaign restored · '+text.split('seconds=')[-1]+'s · autosave every 60s'
            logging.info(self.message)
            self.cleanup_restore()
        if not text.startswith('save '+self.session+' '):
            return
        _,_,seq,part,rest=text.split(' ',4)
        seq=int(seq)
        if seq<=self.latest:
            return
        if part!='end':
            if not rest.endswith('!') or len(rest)>701 or not 1<=int(part)<=1497:
                raise ValueError('Bad checkpoint chunk')
            # Lua emits one complete sequence at a time. A missing end line
            # must not retain abandoned snapshots for the rest of a long host.
            if self.parts:
                pending = next(iter(self.parts))[0]
                if seq < pending:
                    return
                if seq > pending:
                    self.parts.clear()
            self.parts[(seq,int(part))]=rest[:-1]
            return
        fields=rest.split()
        count,seconds,digest=fields[:3]
        request=fields[3] if len(fields)==4 else None
        if not 1<=int(count)<=1497:
            raise ValueError('Bad checkpoint size')
        if self.parts and seq < next(iter(self.parts))[0]:
            return
        pieces=self.parts
        self.parts={}
        if len(pieces)!=int(count) or any((seq,i) not in pieces for i in range(1,int(count)+1)):
            raise ValueError('Incomplete mission checkpoint')
        raw=''.join(pieces[seq,i] for i in range(1,int(count)+1))
        if checksum(raw)!=digest:
            raise ValueError('Incomplete mission checkpoint')
        # Fleet, receipts, three world fields, losses, captures, warehouses.
        if raw.count(';') not in (8,9):
            raise ValueError('Missing '+release.CURRENT+' warehouse snapshot')
        self.commit(int(seconds),raw)
        self.latest=seq
        if self.waiting and request==self.waiting:
            self.confirmed=self.waiting
            self.waiting=None
            self.request.unlink(missing_ok=True)

    def poll(self):
        try:
            with self.b.reader.path.open('rb') as f:
                stat=os.fstat(f.fileno())
                identity=(stat.st_dev,stat.st_ino)
                if identity!=self.identity or stat.st_size<self.pos:
                    self.identity=identity
                    self.pos=0
                    self.partial=b''
                f.seek(self.pos)
                chunk=f.read(1024*1024)
                self.pos=f.tell()
        except FileNotFoundError:
            return
        lines=(self.partial+chunk).split(b'\n')
        self.partial=lines.pop()[-4096:]
        for line in lines:
            try:
                with self.guard:
                    self.line(line)
            except Exception as exc:
                self.message='Save error · '+str(exc)
                logging.exception('Campaign persistence failure')

    def watch(self,stop):
        with EconomyWorker() as worker:
            self.calculate_income=worker.income
            self.calculate_policy=worker.policy
            try:
                self.watch_loop(stop)
            finally:
                self.calculate_income=economy05.income
                self.calculate_policy=economy05.site_policy

    def watch_loop(self,stop):
        while True:
            try:
                self.poll()
                with self.guard:
                    if self.loaded and self.packet.exists():
                        self.cleanup_restore()
                    self.refresh_world()
                    if self.waiting and time.monotonic()-self.issued>45:
                        self.waiting=None
                        self.request.unlink(missing_ok=True)
                        self.message='Save unconfirmed. Unpause and check the hook before retrying.'
            except OSError as exc:
                self.message='Cannot read DCS log · '+str(exc)
            if stop.wait(1):
                self.poll()
                return


@contextmanager
def autosave(bridge, select_campaign=None):
    campaign=bridge.campaign=Campaign(bridge)
    campaign.setup_world()
    from development_build import fingerprint
    if campaign.stage_development_build(fingerprint()):
        logging.info('New development build: fresh campaign selected; previous saves retained')
    if select_campaign is not None:
        select_campaign(campaign)
    campaign.refresh_world()
    # Ignore the previous run's log. DCS rotates or truncates at startup.
    try:
        st=bridge.reader.path.stat()
        campaign.pos=st.st_size
        campaign.identity=(st.st_dev,st.st_ino)
    except FileNotFoundError:
        pass
    stop=threading.Event()
    thread=threading.Thread(target=campaign.watch,args=(stop,),daemon=True)
    thread.start()
    try:
        yield
    finally:
        stop.set()
        thread.join()
        campaign.packet.unlink(missing_ok=True)
        campaign.request.unlink(missing_ok=True)
        campaign.defeat_file.unlink(missing_ok=True)
        campaign.ground_budget.unlink(missing_ok=True)
        campaign.player_budget.unlink(missing_ok=True)
        campaign.enemy_manifest.unlink(missing_ok=True)

