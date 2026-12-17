"""Unlimited native ammo and host-side player billing regression tests."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"rebuild"))
import economy05, player_economy, world04
from manage04 import CONFIG
import release,zipfile,re

def test():
    raw=b'["unlimitedMunitions"] = false, ["unlimitedFuel"] = false, ["unlimitedAircrafts"] = false'
    patched=world04.unlimited_munition_warehouses(raw)
    assert b'["unlimitedMunitions"] = true' in patched
    assert b'["unlimitedAircrafts"] = false' in patched
    e=dict(earned=0,carry=0,cash=CONFIG['starting_cash'],defeated=False)
    e=player_economy.settle(e,3500,0)
    assert e['cash']==CONFIG['starting_cash']-3500 and e['weapon_spent']==3500
    assert economy05.validate(e,[],CONFIG)==e
    repeated=player_economy.settle(e,0,0)
    assert repeated==e
    returned=player_economy.settle(e,0,0,2000)
    assert returned['cash']==CONFIG['starting_cash']-1500 and returned['weapon_refunded']==2000
    assert economy05.validate(returned,[],CONFIG)==returned
    assert player_economy.settle(returned,0,0,0)==returned
    assert economy05.advance(returned,0,600,[],CONFIG)['weapon_refunded']==2000
    cancelled=player_economy.settle(e,1000,e['cash'],1000)
    assert cancelled==e  # uncommitted refund cancels the matching unpaid load
    try:player_economy.settle(returned,0,0,2000)
    except ValueError:pass
    else:raise AssertionError('excess refund accepted')
    debt=player_economy.settle(e,e['cash']+500,1000)
    assert debt['cash']==1000 and debt['weapon_debt']==1500
    economy05.validate(debt,[],CONFIG)
    recovered=player_economy.settle(debt,0,0)
    assert recovered['cash']==0 and recovered['weapon_debt']==500
    advanced=economy05.advance(recovered,0,600,[],CONFIG)
    assert advanced['weapon_debt']==500 and advanced['weapon_spent']==recovered['weapon_spent']
    cleared=player_economy.settle(advanced,0,0)
    assert cleared['weapon_debt']==max(0,500-advanced['cash'])
    economy05.validate(cleared,[],CONFIG)
    assert player_economy.price_rows()['weapons.missiles.AIM_120C'][1]==3500
    # Host receives an atomic, monotonic charge/refund pair. Replay or stale
    # reports cannot turn a refund into repeated money.
    from campaign04 import Campaign
    from types import SimpleNamespace
    host=SimpleNamespace(session='test',weapon_total=0,weapon_refunded=0)
    for line in ('5000 0','5000 2000','5000 2000','4000 0','5000 6000'):
        Campaign.line(host,release.prefix()+('player weapon ledger test '+line).encode())
    Campaign.line(host,release.prefix()+b'player weapon ledger other 6000 3000')
    assert (host.weapon_total,host.weapon_refunded)==(5000,2000)
    with zipfile.ZipFile(release.MISSION) as z:
        flags=world04.unlimited_munition_warehouses(z.read('warehouses'))
        values=re.findall(rb'\["unlimitedMunitions"\]\s*=\s*(true|false)',flags)
        assert values and set(values)=={b'true'}
        runtime=world04.patch_runtime(z.read(release.SCRIPT))
        assert b'playerEconomy.poll(now)' in runtime
        assert b'StasiDebug.playerEconomy' in runtime
        assert b'Fleet.weaponReturn(id,timer.getTime())' in runtime
        assert b'Fleet.weaponSample(id,e.initiator,timer.getTime())' in runtime

if __name__=='__main__':
    test()
    print('player economy tests passed')
