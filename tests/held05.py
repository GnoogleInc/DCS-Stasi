"""A ramp-display fault holds an aircraft for one session, never across a restart."""
import unittest
import checkpoints04


class Held(unittest.TestCase):
    setUp=checkpoints04.Checkpoints.setUp
    runlua=checkpoints04.Checkpoints.runlua

    def test_display_fault_is_not_persisted(self):
        self.runlua('assert(not ready)')
        self.runlua("""
assert(ready)
env.warning=print
local r=fleet.records[2]
r.display={name='AS-PARK-x',stand={id=5},rad=12,phase='creating',since=0}
failDisplay(r,'display not observed')
local _,sum=Fleet.counts(fleet)
assert(r.state=='held' and sum.held==1 and rampDisabled)   -- still held this session
fleet.records[3].state='held'                              -- a hold with no display fault
checkpoint(60)
""")
        rows=self.c.load()['fleet'].split('|')
        self.assertEqual(rows[1][0],'a')   # fault cleared in the save
        self.assertEqual(rows[2][0],'h')   # any other hold is still saved
        self.runlua('assert(not ready)')
        self.runlua("""
assert(ready and not rampDisabled)
assert(fleet.records[2].state=='available' and fleet.records[3].state=='held')
""")


if __name__=='__main__':
    unittest.main()
