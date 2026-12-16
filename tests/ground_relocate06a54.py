"""Persistent game relocation and command encoding."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06 as g,territory06
territory=territory06.opening()
r=dict(id=1,site=g.HQ,recipe='m113',alive=True,x=10,z=20,heading=0,health=5000,manual_group=1)
planned=dict(r,relocation=dict(x=50,z=-70,heading=1000))
assert g.parse(g.wire([planned]),territory)==[planned]
assert g.advance([r],[planned],territory)==[planned]
assert g.spent([r])==g.spent([planned])
assert g.advance([planned],[dict(r,x=50,z=-70,heading=1000)],territory)[0]['health']==5000
assert g.commander_order(dict(action='relocate',unit=1,x=50,z=-70,heading=90,drive=False))==('relocate','R1:50:-70:90:0')
try:
    g.validate([dict(planned,alive=False,health=0)],territory)
except ValueError: pass
else: raise AssertionError('dead unit relocation accepted')
print('Relocation round trip, costs, condition and typed command passed')
