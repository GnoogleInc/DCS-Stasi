"""Desktop-only, fast-forward updates for the Stasi checkout."""
import ctypes
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = re.compile(r'(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)GnoogleInc/DCS-Stasi(?:\.git)?/?', re.I)


def git(root, *args):
    exe = shutil.which('git')
    if not exe:
        raise RuntimeError('Install Git for Windows and reopen Stasi to use updates.')
    try:
        result = subprocess.run([exe,'-c','submodule.recurse=false',*args],cwd=root,
            env=dict(os.environ,GIT_TERMINAL_PROMPT='0',GCM_INTERACTIVE='Never'),
            stdin=subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,
            timeout=120,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    except subprocess.TimeoutExpired:
        raise RuntimeError('Git timed out. Check your connection and repository status.')
    if result.returncode:
        if args[0]=='rev-parse':
            raise RuntimeError('Open Stasi from a Git clone. A downloaded ZIP cannot pull updates.')
        if args[0] in ('fetch','pull'):
            raise RuntimeError('Git '+args[0]+' failed. Check GitHub access, sign-in and local file locks.')
        raise RuntimeError('Could not verify the Git checkout. Check the main branch and origin.')
    return result.stdout.decode('utf8','replace').rstrip('\r\n')


def checkout(root):
    if Path(git(root,'rev-parse','--show-toplevel')).resolve()!=root.resolve():
        raise RuntimeError('The app must be in the root of the Stasi checkout.')
    if not ORIGIN.fullmatch(git(root,'remote','get-url','origin')):
        raise RuntimeError('Origin must point to GnoogleInc/DCS-Stasi on GitHub.')
    if git(root,'branch','--show-current')!='main':
        raise RuntimeError('Switch to main before updating.')
    if git(root,'status','--porcelain','--untracked-files=no'):
        raise RuntimeError('Tracked files have local changes. Commit or stash them before updating.')
    return git(root,'rev-parse','HEAD')


def verify(root, before, target):
    if not all(re.fullmatch('[0-9a-f]{40}|[0-9a-f]{64}',x) for x in (before,target)):
        raise RuntimeError('Invalid Git revision.')
    if before!=git(root,'merge-base',before,target):
        raise RuntimeError('Local main has separate commits. Automatic update cancelled.')
    # Also protect ignored files that a checkout might otherwise overwrite.
    for path in git(root,'diff','--no-renames','--name-only','--diff-filter=A','-z',before,target).split('\0'):
        if path and os.path.lexists(root/path):
            raise RuntimeError('A new project file conflicts with a local file. Update cancelled.')


def check(root=ROOT):
    before=checkout(root)
    git(root,'fetch','--no-tags','origin','main')
    target=git(root,'rev-parse','FETCH_HEAD')
    if before==target:
        return None
    verify(root,before,target)
    return before,target


def pull(root,before,target):
    if checkout(root)!=before:
        raise RuntimeError('The checkout changed after the update check. Check again.')
    verify(root,before,target)
    # Pin the exact revision shown on the dashboard, even if main has moved.
    git(root,'pull','--ff-only','--no-rebase','--no-tags','origin',target)
    if git(root,'rev-parse','HEAD')!=target:
        raise RuntimeError('Git did not reach the selected update. Check your checkout.')


def restart_after_exit(pid, before, target):
    # The window has closed. Wait for the old Python process to release the DLL.
    win=ctypes.WinDLL('kernel32',use_last_error=True)
    win.OpenProcess.restype=ctypes.c_void_p
    handle=ctypes.c_void_p(win.OpenProcess(0x100000,False,pid))
    if handle:
        try:
            if win.WaitForSingleObject(handle,30000)!=0:
                raise RuntimeError('The previous host is still running. Update cancelled.')
        finally:
            win.CloseHandle(handle)
    elif ctypes.get_last_error()!=87:  # ERROR_INVALID_PARAMETER for a PID already gone
        raise RuntimeError('Could not confirm the previous host exited.')
    pull(ROOT,before,target)
    subprocess.Popen([str(ROOT/'Stasi.exe')],cwd=ROOT)


if __name__=='__main__':
    try:
        restart_after_exit(int(sys.argv[1]),*sys.argv[2:])
    except Exception as exc:
        ctypes.windll.user32.MessageBoxW(None,str(exc)+'\nReopen Stasi after checking the checkout.',
                                         'Stasi update failed',0x10)
