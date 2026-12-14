import sys
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
from debug_bridge import landing_status
import release

class LandingStatus(unittest.TestCase):
    def test_parallel_snapshot(self):
        session='a'*32
        run='b'*32
        rows='complete:1:1:1:-:0|inbound:2:2:2:0.3:0|queued:0:0:2:-:0|review:1:0:2:-:0|inbound:4:3:4:1.0,2.0:1'
        line=release.prefix()+f'landing suite {session} {run} review {rows}'.encode()
        result=landing_status([line],session)
        self.assertEqual(result['state'],'review')
        self.assertEqual(result['rows'][1]['gaps'],[0.3])
        self.assertEqual(sum(r['count'] for r in result['rows']),11)
        self.assertTrue(result['rows'][4]['approximate'])
        self.assertEqual(landing_status([line],'c'*32)['state'],'idle')

if __name__=='__main__':
    unittest.main()
