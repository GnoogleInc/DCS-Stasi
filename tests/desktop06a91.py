"""Real local Git fast-forward and desktop lifecycle with a simulated DCS hook."""
import re
import subprocess
import sys
import time
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch

sys.path.insert(0,'rebuild')
import desktop
import desktop_update as updater


def refuse(fn,*args):
    try:
        fn(*args)
    except RuntimeError:
        return
    raise AssertionError('Unexpectedly accepted request')


with TemporaryDirectory() as d:
    root=Path(d)
    local=root/'local'
    origin=root/'upstream'
    def run(where,*args):
        subprocess.run(['git',*args],cwd=where,check=True,stdout=subprocess.DEVNULL)
    run(root,'init','-q','-b','main','upstream')
    def publish(content):
        (origin/'code').write_text(content)
        run(origin,'add','.')
        run(origin,'-c','user.name=test','-c','user.email=test@example.invalid','commit','-qm',content)
    publish('first')
    run(root,'clone','-q',str(origin),'local')
    refuse(updater.check,local)
    with patch.object(updater,'ORIGIN',re.compile(re.escape(updater.git(local,'remote','get-url','origin')))):
        assert updater.check(local) is None
        publish('second')
        versions=updater.check(local)
        assert versions and (local/'code').read_text()=='first'
        (local/'code').write_text('user edit')
        refuse(updater.pull,local,*versions)
        assert (local/'code').read_text()=='user edit'
        (local/'code').write_text('first')
        publish('third')
        updater.pull(local,*versions)
        assert (local/'code').read_text()=='second'
        updater.pull(local,*updater.check(local))
        assert updater.check(local) is None
        (local/'new').write_text('local')
        (origin/'new').write_text('server')
        publish('fourth')
        refuse(updater.check,local)
        assert (local/'new').read_text()=='local'
        run(local,'switch','-q','-c','test-only')
        refuse(updater.check,local)

    events=[]
    app=desktop.Desktop(events.append,home=root)
    token='3'*32
    session='b'*32
    c=SimpleNamespace(session=session,b=SimpleNamespace(root=root),revision=1,
                      confirmed=None,waiting=token,command=lambda q:dict(request=token))
    app.phase='running'
    app.campaign=c
    for action in ('check','update','quit'):
        refuse(app.control,action)
    app.control('stop')
    refuse(app.control,'stop')
    stop=root/'shutdown.txt'
    assert not stop.exists()
    c.waiting=None
    for _ in range(20):
        if not app.stopping: break
        time.sleep(.05)
    assert not app.stopping and not stop.exists()
    c.waiting=token
    app.control('stop')
    c.confirmed=token
    for _ in range(20):
        if stop.exists():break
        time.sleep(.05)
    assert stop.read_text()==session
    app.campaign=None
    app.stopping=False
    app.phase='idle'
    refuse(app.control,'update')
    with patch.object(updater,'check',return_value=versions):
        app.control('check')
        for _ in range(20):
            if not app.checking:break
            time.sleep(.05)
        app.control('update')
        assert app.install==versions and events==['Q']

print('Git checks, pinned pull, conflict protection, save acknowledgement and desktop exit passed')
