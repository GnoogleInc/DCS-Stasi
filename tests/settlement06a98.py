"""Compare host receipts and reserved balances against the Python fallback."""
import random
import sys
from unittest.mock import patch

sys.path.insert(0,'rebuild')
import native_campaign as native
import operations
import player_economy

native.prepare(print)
assert native.lib
rng=random.Random(98)

def compare(fn,*args):
    outcomes=[]
    for engine in (native.lib,None):
        with patch.object(native,'lib',engine):
            try:
                outcomes.append(fn(*args))
            except ValueError as error:
                outcomes.append(str(error))
    assert outcomes[0]==outcomes[1],(args,outcomes)


for i in range(500):
    cash,reserved,paid,due,new,refund=(rng.randrange(20000) for _ in range(6))
    account=dict(cash=cash,adjustment=-1200,weapon_spent=paid,weapon_debt=due)
    if i%2:
        account['weapon_refunded']=rng.randrange(paid+1)
    compare(player_economy.settle,account,new,reserved,refund)
    old=dict(blue=400,red=800,saved=1,serial=5,expired=0)
    after=dict(old,blue=new,red=refund,saved=i%4)
    for side in ('blue','red'):
        compare(operations.settle,old,after,account,side,due,reserved)

print('Native and fallback weapon, rescue and repair ledgers agree in 1500 cases.')
