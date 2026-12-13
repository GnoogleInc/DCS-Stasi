"""Windows manual-start session guard. No DCS launch."""
import argparse,contextlib,ctypes,csv,json,os,re,subprocess,sys,time,uuid,shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
PAT=re.compile(rb"(?m)^([ \t]*)(?:(?:--[ \t]*Antistasi 0\.31: filesystem access enabled;[ \t]*)|(?:--[ \t]*))?(sanitizeModule[ \t]*\([ \t]*['\"](os|io|lfs)['\"][ \t]*\)[ \t]*;?[ \t]*(?:--[^\r\n]*)?)(?=\r?$)")
def configuration(data,enable):
    seen=[]
    def sub(m):
        seen.append(m[3]);return m[1]+(b'-- Antistasi 0.31: filesystem access enabled; ' if enable and m[3] in (b'io',b'lfs') else b'')+m[2]
    result=PAT.sub(sub,data)
    if sorted(seen)!=[b'io',b'lfs',b'os']:raise ValueError('Unrecognised sandbox configuration; no changes made.')
    return result
def change(path,enable):
    old=path.read_bytes();new=configuration(old,enable)
    if enable:
        backup=path.with_name(path.name+'.antistasi031.bak')
        if not backup.exists():
            with backup.open('xb') as f:f.write(old);f.flush();os.fsync(f.fileno())
    if new!=old:
        temp=path.with_name(path.name+'.'+uuid.uuid4().hex+'.tmp')
        try:
            with temp.open('xb') as f:f.write(new);f.flush();os.fsync(f.fileno())
            os.replace(temp,path)
        finally:temp.unlink(missing_ok=True)
    if path.read_bytes()!=new:raise RuntimeError('Sandbox verification failed')
    print('io/lfs enabled; os restricted' if enable else 'Sanitisation restored: os, io and lfs restricted.',flush=True)
def running(updater=False):
    names={'dcs.exe','dcs_server.exe'}|({'dcs_updater.exe'} if updater else set())
    out=subprocess.check_output(['tasklist','/FO','CSV','/NH'],creationflags=0x08000000,text=True,errors='replace')
    return any(row and row[0].lower() in names for row in csv.reader(out.splitlines()))
@contextlib.contextmanager
def lock(path):
    import msvcrt
    with path.with_name('MissionScripting.lua.antistasi-session.lock').open('a+b') as f:
        if not f.tell():f.write(b'0');f.flush()
        f.seek(0);msvcrt.locking(f.fileno(),msvcrt.LK_NBLCK,1)
        try:yield
        finally:f.seek(0);msvcrt.locking(f.fileno(),msvcrt.LK_UNLCK,1)
@contextlib.contextmanager
def parent(pid):
    from ctypes import wintypes
    k=ctypes.WinDLL('kernel32',use_last_error=True);k.OpenProcess.argtypes=[wintypes.DWORD,wintypes.BOOL,wintypes.DWORD];k.OpenProcess.restype=wintypes.HANDLE;k.WaitForSingleObject.argtypes=[wintypes.HANDLE,wintypes.DWORD];k.WaitForSingleObject.restype=wintypes.DWORD;k.CloseHandle.argtypes=[wintypes.HANDLE]
    h=k.OpenProcess(0x00100000,False,pid)
    if not h:raise OSError('Launcher parent unavailable')
    try:yield lambda:k.WaitForSingleObject(h,0)==0x102
    finally:k.CloseHandle(h)
def collect_exit_files(run,profile):
    target=run/'DCS-exit';target.mkdir(exist_ok=True)
    for source in (profile/'Logs',profile/'AntistasiCommander031i'):
        if not source.is_dir():continue
        for f in source.iterdir():
            if not f.is_file():continue
            if f.name not in ('dcs.log','dcs.log.old','FlightTests.log','TestSuite.log','CrashTrace.log','state0.frame','state1.frame','session.txt') and not (source.name=='Logs' and f.suffix.lower() in ('.crash','.dmp','.zip') and time.time()-f.stat().st_mtime<600):continue
            try:shutil.copy2(f,target/f.name)
            except OSError as e:print('Capture failed:',f.name,e,flush=True)
    print('Exit evidence saved to',target,flush=True)
def guard(run):
    cfg=json.loads((run/'config.json').read_text());path=Path(cfg['path']);server=None;owned=False
    with parent(cfg['parent']) as alive,lock(path):
        def stop():return not alive() or (run/'stop').exists()
        try:
            if stop():return
            if running(True):raise ValueError('Close DCS/updater before starting Commander.')
            configuration(path.read_bytes(),True);owned=True;change(path,True)
            if stop():return
            with (run/'commander.log').open('wb') as f:
                server=subprocess.Popen([sys.executable,'-u',str(ROOT/'Commander'/'CommanderServer.py'),'--profile',cfg['profile']],stdout=f,stderr=subprocess.STDOUT,creationflags=0x08000000)
                deadline=time.monotonic()+25
                while not stop():
                    if server.poll() is not None:raise RuntimeError('Commander startup failed')
                    if b'Commander (host only):' in (run/'commander.log').read_bytes():break
                    if time.monotonic()>deadline:raise RuntimeError('Commander startup timeout')
                    time.sleep(.25)
                if stop():return
                print('Commander ready. Start DCS manually and host Antistasi_Syria_031x.miz. No startup deadline.',flush=True)
                seen=False
                from ProcessTrace import ProcessTrace,dcs_processes
                watcher=None
                try:watcher=ProcessTrace(run/'ProcessTrace.jsonl')
                except Exception as e:print('Process trace unavailable:',e,flush=True)
                while not stop():
                    if server.poll() is not None:raise RuntimeError('Commander exited')
                    processes=dcs_processes()
                    if watcher:
                        try:watcher.poll(processes)
                        except Exception as e:
                            print('Process trace unavailable:',e,flush=True);watcher.close();watcher=None
                    if processes:seen=True
                    elif seen:
                        print('DCS process exited; launcher did not request termination.',flush=True)
                        try:
                            collect_exit_files(run,Path(cfg['profile']))
                            if (run/'ProcessTrace.jsonl').exists():shutil.copy2(run/'ProcessTrace.jsonl',run/'DCS-exit'/'ProcessTrace.jsonl')
                        except OSError as e:print('Capture failed:',e,flush=True)
                        break
                    time.sleep(1)
        finally:
            try:
                if "watcher" in locals() and watcher:watcher.close()
                if server and server.poll() is None:
                    server.terminate()
                    try:server.wait(timeout=5)
                    except subprocess.TimeoutExpired:server.kill();server.wait()
            finally:
                if owned:change(path,False)
                if owned:print('Commander stopped; security restored.',flush=True)
                if owned and running():print('Close DCS fully to revoke existing Lua access.',flush=True)
def main():
    p=argparse.ArgumentParser();p.add_argument('--dcs',type=Path,default=Path(r'D:\DCS World'));p.add_argument('--profile',type=Path);p.add_argument('--restore',action='store_true');p.add_argument('--guard',type=Path);a=p.parse_args()
    if a.guard:guard(a.guard);return
    if os.name!='nt':raise ValueError('Windows host required')
    d=a.dcs;if_bin=d.name.lower() in ('bin','bin-mt');path=(d.parent if if_bin else d)/'Scripts'/'MissionScripting.lua'
    if running(True):raise ValueError('Close DCS and its updater first.')
    if a.restore:
        with lock(path):change(path,False)
        return
    from CommanderServer import select_profile
    profile=a.profile or select_profile()
    print('Temporarily enabling io/lfs. Host trusted missions only; os stays restricted.')
    run=ROOT/'Diagnostics'/'Sessions'/uuid.uuid4().hex;run.mkdir(parents=True)
    (run/'config.json').write_text(json.dumps({'path':str(path.resolve()),'profile':str(profile.resolve()),'parent':os.getpid()}))
    with (run/'guard.log').open('wb') as f:
        child=subprocess.Popen([sys.executable,'-u',str(Path(__file__).resolve()),'--guard',str(run)],stdin=subprocess.DEVNULL,stdout=f,stderr=subprocess.STDOUT,creationflags=0x208)
    offsets={}
    def show():
        for name in ('guard.log','commander.log'):
            f=run/name
            if f.exists():
                with f.open('rb') as stream:stream.seek(offsets.get(name,0));data=stream.read();offsets[name]=stream.tell()
                if data:print(data.decode(errors='replace'),end='',flush=True)
    try:
        while child.poll() is None:show();time.sleep(.3)
    except KeyboardInterrupt:
        (run/'stop').touch();child.wait()
    show();print('Diagnostics:',run)
    if child.returncode:raise RuntimeError('Session failed; see guard.log')
if __name__=='__main__':
    try:main()
    except (OSError,ValueError,RuntimeError,subprocess.SubprocessError) as e:print('Launcher error:',e);sys.exit(1)
