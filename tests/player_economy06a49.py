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
    with zipfile.ZipFile(release.MISSION) as z:
        flags=world04.unlimited_munition_warehouses(z.read('warehouses'))
        values=re.findall(rb'\["unlimitedMunitions"\]\s*=\s*(true|false)',flags)
        assert values and set(values)=={b'true'}
        runtime=world04.patch_runtime(z.read(release.SCRIPT))
        assert b'playerEconomy.poll(now)' in runtime
        assert b'StasiDebug.playerEconomy' in runtime

if __name__=='__main__':
    test()
    print('player economy tests passed')
