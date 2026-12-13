"""Developer packaging only. Run from the repository root."""
from pathlib import Path
import zipfile,hashlib
p=Path('releases/DCS_Stasi_Foundation_04b.miz')
old=Path(str(p).replace('04b','04a'))
assert hashlib.sha256(old.read_bytes()).hexdigest()=='d98bf457a552e0ea75d1ad376203e4d04989b76e95e6cdc95e0693d60738a29d'
path='l10n/DEFAULT/foundation.lua'
s=zipfile.ZipFile(old).read(path).decode().replace('04a','04b')
a=s.index('-- Data-only transport.')
b=s.index('local function tick(_,now)',a)
s=s[:a]+Path('rebuild/checkpoint.lua').read_text(encoding='utf8')+'\n'+s[b:]
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p,'w') as out:
 for i in z.infolist():
  data=z.read(i)
  out.writestr(i,s.encode() if i.filename==path else data)
with zipfile.ZipFile(old) as z,zipfile.ZipFile(p) as out:
 assert not out.testzip() and out.namelist()==z.namelist()
 for k in z.namelist():assert out.read(k)==(s.encode() if k==path else z.read(k))
Path(str(p)+'.sha256').write_text(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n')
