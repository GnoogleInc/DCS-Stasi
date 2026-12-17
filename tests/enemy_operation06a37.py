import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import enemy_counter18 as counter
import territory06
import release
from debug_bridge import DebugBridge

class Operation(unittest.TestCase):
    def setUp(self):
        self.site=next(k for k in sorted(counter.ELIGIBLE) if territory06.opening()[k]=='red')
        self.territory=dict(territory06.opening(),**{self.site:'blue'})
        self.rows={'900':dict(site=self.site,status='pending')}
    def test_evidence_flags(self):
        intel={self.site:dict(seconds=900,air=0,ground=3,airDefence=0)}
        self.assertEqual(counter.wire(self.rows),f'900:{self.site}:p')
        self.assertEqual(counter.wire(self.rows,intel,1000),f'900:{self.site}:p:g')
        intel[self.site]['airDefence']=1
        self.assertEqual(counter.wire(self.rows,intel,1000),f'900:{self.site}:p:h')
        self.assertEqual(counter.wire(self.rows,intel,2800),f'900:{self.site}:p')
    def test_receipt_and_timeout(self):
        rows=counter.confirm(self.rows,'900',1200,self.territory)
        self.assertEqual(rows['900']['deployedAt'],1200)
        state=dict(cash=250000,counterattacks=rows,observations={self.site:dict(seconds=900,losses=1)})
        concurrent=counter.procure(state,2100,self.territory,dict(starting_cash=250000),25)
        self.assertEqual(concurrent['counterattacks']['900'],rows['900'])
        self.assertTrue(all(r['site']!=self.site for k,r in concurrent['counterattacks'].items() if k!='900'))
        rows=counter.confirm(rows,'900',2999,self.territory)
        self.assertNotIn('outcome',rows['900'])
        rows=counter.confirm(rows,'900',3000,self.territory)
        self.assertEqual(rows['900']['outcome'],'inconclusive')
        with self.assertRaises(ValueError):
            counter.confirm(rows,'900:w',3001,self.territory)
        rows=counter.confirm(rows,'900:w',3001,dict(self.territory,**{self.site:'red'}))
        self.assertEqual(rows['900']['outcome'],'won')
    def test_abort_and_session(self):
        rows=counter.confirm(self.rows,'900:u',1800,self.territory)
        self.assertNotIn('deployedAt',rows['900'])
        self.assertEqual(rows['900']['outcome'],'inconclusive')
        session='a'*32
        line=release.prefix()+f'red operation {session} 900 {self.site} 1000 needs-support 1'.encode()
        self.assertEqual(DebugBridge.enemy_operation_plans(None,session,1001,[line])['900']['phase'],'needs-support')
        self.assertEqual(DebugBridge.enemy_operation_plans(None,session,1030,[line]),{})
        self.assertEqual(DebugBridge.enemy_operation_plans(None,'b'*32,1001,[line]),{})

if __name__=='__main__':
    unittest.main()
