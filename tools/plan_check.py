"""Check the development plan, without executing any gameplay cases."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
plan = root/'docs'/'plan'
catalogue = (plan/'tests.md').read_text(encoding='utf8')
areas = re.findall(r'^## ([A-Z]+)$', catalogue, re.M)
rows = re.findall(r'^\| ([A-Z]+-\d{2}) \| ([OHMR]) \| ([^|]+) \| ([^|]+) \|$', catalogue, re.M)
ids = {row[0] for row in rows}
assert len(ids) == len(rows) == int(re.search(r'(\d+) planned checks', catalogue)[1])
assert set(areas) == {case.split('-')[0] for case in ids}
for area in areas:
    group = [row[0] for row in rows if row[0].startswith(area+'-')]
    assert group == [f'{area}-{i:02}' for i in range(1,len(group)+1)], area
for page in sorted(plan.glob('*.md')):
    text = page.read_text(encoding='utf8')
    for path in re.findall(r'\]\(([^)]+)\)', text):
        if path.startswith('#'):
            assert path[1:].upper() in areas, path
        elif '://' not in path:
            assert (page.parent/path).is_file(), (page,path)
    for case in re.findall(r'\b[A-Z]+-\d{2}\b', text):
        if case not in ('STASI-02', 'C-17', 'IL-78'):  # a log tag and an aircraft, not case IDs
            assert case in ids, (page,case)
print(f'Plan references OK. {len(ids)} specified cases in {len(areas)} areas. No gameplay executed.')
