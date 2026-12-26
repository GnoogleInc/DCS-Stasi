"""Build the two Windows x64 host binaries from source using Zig 0.13."""
import hashlib
import json
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'rebuild'))
from native_bundle import DIRECTORY, source_digest


def build():
    manifest = {}
    with tempfile.TemporaryDirectory() as folder:
        for name, filename in [('campaign','StasiCampaign.dll'),('worker','StasiWorker.exe')]:
            source = ROOT / 'next/engine' / (name + '.cpp')
            binary = Path(folder) / filename
            flags = ['-shared'] if name == 'campaign' else []
            subprocess.run([sys.executable, '-m', 'ziglang', 'c++', '-target', 'x86_64-windows-gnu',
                            '-std=c++20', '-O2', '-s', '-ffp-contract=off', *flags, str(source),
                            '-o', str(binary)], check=True)
            manifest[filename] = dict(source=source_digest(source),
                                      binary=hashlib.sha256(binary.read_bytes()).hexdigest())
        for filename in manifest:
            (DIRECTORY / filename).write_bytes((Path(folder) / filename).read_bytes())
        (DIRECTORY / 'campaign.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='ascii')


if __name__ == '__main__':
    build()
