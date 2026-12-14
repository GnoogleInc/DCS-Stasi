"""Hash playable source inputs, excluding docs, logs and generated saves."""
import hashlib
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
EXTENSIONS={'.py','.lua','.html','.js','.css','.json','.txt'}
# Restrict to shipped runtime/Commander sources, not tests or generated data.
DIRECTORIES=('rebuild','src/Commander')

def fingerprint(root=ROOT):
    root=Path(root)
    files=[]
    for directory in DIRECTORIES:
        base=root/directory
        if not base.is_dir():
            raise ValueError('Missing playable source directory: '+directory)
        files.extend(p for p in base.rglob('*')
                     if p.is_file() and not p.is_symlink()
                     and p.suffix.lower() in EXTENSIONS
                     and not any(part.startswith('.') or part=='__pycache__'
                                 for part in p.relative_to(root).parts))
    digest=hashlib.sha256(b'stasi-development-build-v1\0')
    for p in sorted(files,key=lambda p:p.relative_to(root).as_posix()):
        name=p.relative_to(root).as_posix().encode('utf8')
        content=p.read_bytes()
        # Windows Git checkout newline style is not a gameplay change.
        content=content.replace(b'\r\n',b'\n')
        digest.update(len(name).to_bytes(4,'big')+name)
        digest.update(hashlib.sha256(content).digest())
    return digest.hexdigest()
