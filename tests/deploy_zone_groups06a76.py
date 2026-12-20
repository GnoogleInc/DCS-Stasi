"""Interleaved batches retain a stable, immutable deployment-zone identity."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'rebuild'))
import ground06,territory06,world04,release
site=ground06.HQ
territory=territory06.opening()
def record(i,zone,recipe='abrams'):
    return dict(id=i,site=site,recipe=recipe,alive=True,x=i*100,z=0,heading=0,health=10000,manual_group=i,zone=zone)
rows=[record(1,1),record(2,2),record(3,1)]
assert ground06.parse(ground06.wire(rows),territory)==rows
assert ground06.advance(rows[:2],rows,territory)==rows
try: ground06.advance(rows,[dict(rows[0],zone=2),*rows[1:]],territory)
except ValueError: pass
else: raise AssertionError('Existing zone identity changed')
runtime=world04.patch_runtime(release.RUNTIME.read_bytes())
assert b'ground.siteMerge(site,zone)' in runtime
assert b'r.site==first.site and r.zone==first.zone' in runtime
print('Zone group checkpoint round trip and immutable identity passed')
