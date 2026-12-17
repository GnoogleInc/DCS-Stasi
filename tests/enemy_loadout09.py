"""Paid native simulator payload handshake regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_loadout09 as loadout
import enemy07
import enemy_ammo08 as ammo
import territory06


class RedLoadout(unittest.TestCase):
    def setUp(self):
        self.territory=territory06.opening()
        self.base=sorted(ammo.BASES)[0]
        self.config=dict(starting_cash=250000,catalog={
            'r3s':dict(kind='weapon',item='weapons.missiles.R-3S',price=400),
            'r60':dict(kind='weapon',item='weapons.missiles.R-60',price=400)})
        self.state=dict(cash=185000,airframes=[dict(at=300,base=self.base,model='MiG-21Bis',role='fighter')])
        self.state=ammo.procure(self.state,300,self.territory,self.config,25)

    def test_request_roundtrip_and_idempotent_issue(self):
        states,requests=loadout.split('none~300:1')
        self.assertEqual(states,'none')
        issued,grants=loadout.authorize(self.state,requests,{},self.territory,self.config)
        self.assertEqual(issued['ammo']['issues']['300']['basket'],{'r3s':2})
        self.assertEqual(loadout.authorize(issued,requests,grants,self.territory,self.config),(issued,grants))
        self.assertTrue(enemy07.manifest('a'*32,issued,self.territory,grants).endswith(b'~300:1:r3s'))
        unchanged,new=loadout.authorize(issued,{'300':'2'},grants,self.territory,self.config)
        self.assertEqual((unchanged,new),(issued,{}))
        unchanged,new=loadout.authorize(issued,{},grants,self.territory,self.config)
        self.assertEqual((unchanged,new),(issued,{}))
        again,new=loadout.authorize(issued,{'300':'2'},{},self.territory,self.config)
        self.assertEqual(again['ammo']['issues']['300']['serial'],2)
        self.assertEqual(ammo.summary(again,self.territory,self.config)['stock'],32)

    def test_no_grant_without_stock_or_owned_base(self):
        unstocked=dict(self.state);unstocked.pop('ammo')
        self.assertEqual(loadout.authorize(unstocked,{'300':'1'},{},self.territory,self.config),(unstocked,{}))
        captured=dict(self.territory,**{self.base:'blue'})
        self.assertEqual(loadout.authorize(self.state,{'300':'1'},{},captured,self.config),(self.state,{}))

    def test_invalid_requests(self):
        for wire in ('none~300:0','none~300:1|300:2','none~a:1'):
            with self.assertRaises(ValueError):
                loadout.split(wire)
        self.assertEqual(loadout.split('none~300:1|301:1|302:1')[1],{'300':'1','301':'1','302':'1'})


if __name__=='__main__':
    unittest.main()

