"""Session-scoped read-only warehouse export regression."""
import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import collect_warehouse_audit
import release


class Audit(unittest.TestCase):
    def test_complete_only(self):
        session='a'*32
        prefix=release.prefix()+b'warehouse audit '
        first=prefix+session.encode()+b' 1 2 renewable 1000 4,15,46,1 weapons.adapters.LAU_88'
        second=prefix+session.encode()+b' 2 2 market 96 4,4,8,1 weapons.missiles.AGM_65D'
        end=prefix+b'complete '+session.encode()+b' 2'
        rows={}
        self.assertIsNone(collect_warehouse_audit([first],session,rows))
        self.assertIsNone(collect_warehouse_audit([end],session,rows))
        audit=collect_warehouse_audit([second,end],session,rows)
        self.assertEqual(audit['count'],2)
        self.assertEqual(audit['items'][0]['count'],1000)
        self.assertEqual(audit['items'][1]['policy'],'market')
        self.assertIsNone(collect_warehouse_audit([first,second,end],'b'*32,{}))


if __name__=='__main__':
    unittest.main()
