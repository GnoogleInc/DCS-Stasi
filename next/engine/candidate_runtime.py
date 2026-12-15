"""Inspect a candidate runtime without writing a mission archive or save."""
import argparse
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile
from parking_candidate import prepare
import native_fence_candidate
import native_workload_fence

LIMIT = 4 * 1024 * 1024


def assemble(template, script, legacy_patch):
    """Read the immutable template and reuse the complete legacy patch chain."""
    with zipfile.ZipFile(template) as archive:
        members = [entry for entry in archive.infolist() if entry.filename == script]
        if len(members) != 1 or not 0 < members[0].file_size <= LIMIT:
            raise ValueError('missing, duplicate or oversized mission runtime')
        source = archive.read(members[0])
    patched = legacy_patch(source)
    if type(patched) is not bytes or not 0 < len(patched) <= LIMIT:
        raise ValueError('invalid legacy runtime')
    candidate = prepare(patched)
    if len(candidate) > LIMIT:
        raise ValueError('candidate runtime exceeds budget')
    return candidate


def assemble_fenced(template, script, legacy_patch, hook_source):
    """Inspect a matched mission/hook pair; never install either component."""
    if type(hook_source) is not bytes or not 0 < len(hook_source) <= LIMIT:
        raise ValueError('invalid hook source')
    candidate = native_fence_candidate.mission(assemble(template,script,legacy_patch))
    hook = native_fence_candidate.hook(hook_source)
    if max(len(candidate),len(hook)) > LIMIT:
        raise ValueError('fenced candidate exceeds budget')
    return candidate,hook


def assemble_workload_fenced(template, script, legacy_patch, hook_source):
    candidate,hook = assemble_fenced(template,script,legacy_patch,hook_source)
    candidate,hook = native_workload_fence.mission(candidate),native_workload_fence.hook(hook)
    if max(len(candidate),len(hook)) > LIMIT:
        raise ValueError('workload fence exceeds budget')
    return candidate,hook


def syntax_check(source, compiler):
    """Trusted local luac only, compile without executing the mission."""
    compiler = Path(compiler).resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix='stasi-candidate-') as tmp:
        path = Path(tmp)/'foundation.lua'
        path.write_bytes(source)
        subprocess.run([str(compiler), '-p', str(path)], cwd=tmp, check=True, timeout=20)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--luac', type=Path, help='Optional trusted Lua 5.1 compiler executable')
    parser.add_argument('--native-fence', action='store_true', help='Inspect the stop-only candidate mission and companion hook')
    args = parser.parse_args()
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]/'rebuild'))
    import world04
    from lua_syntax07 import check_numeric_concat
    hook = None
    if args.native_fence:
        hook_source = (Path(__file__).resolve().parents[2]/'rebuild'/'StasiDebugHook.lua').read_bytes()
        result,hook = assemble_workload_fenced(world04.TEMPLATE,world04.SCRIPT,world04.patch_runtime,hook_source)
    else:
        result = assemble(world04.TEMPLATE, world04.SCRIPT, world04.patch_runtime)
    check_numeric_concat(result)
    if args.luac is not None:
        syntax_check(result,args.luac)
        if hook is not None:
            syntax_check(hook,args.luac)
    if hook is not None:
        print(f'candidate hook: {len(hook)} bytes sha256={hashlib.sha256(hook).hexdigest()}')
        print('Stop-only fence; no live marker publisher or permit channel.')
    print(f'candidate source: {len(result)} bytes sha256={hashlib.sha256(result).hexdigest()}')
    print('Lua compiler check: '+('passed' if args.luac is not None else 'not run'))
    print('No mission archive or save was written. Not approved for live use.')


if __name__ == '__main__':
    main()
