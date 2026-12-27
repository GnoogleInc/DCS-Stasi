"""Local-only Stasi desktop lifecycle. The LAN Commander cannot launch processes."""
import ctypes
import json
import logging
import os
import secrets
import subprocess
import desktop_update
import sys
import threading
import time
import webbrowser
from http.server import BaseHTTPRequestHandler
from host_http import ThreadingHTTPServer, admission, read_body
from logging.handlers import RotatingFileHandler
from pathlib import Path

import campaign04
import native_campaign as native
import dedicated_host
import launch03
import release
import territory06
from manage04 import Management, MAX

ROOT = Path(__file__).resolve().parents[1]


def checkpoints(profiles):
    """Use the normal integrity checks without opening a host, hook or save queue."""
    rows = []
    for mode, profile in profiles.items():
        index = Management()
        index.base = profile/'StasiCampaign'/release.THEATRE/release.CURRENT
        index.selection = dict(active='original', next=None)
        index.history_cache = {}
        index.blocked = False
        for row, path in index.history_entries():
            rows.append((dict(id=row['token'], name=row['id'], mode=mode, valid=row['valid'],
                              time=row['time'], seconds=row.get('seconds'), cash=row.get('cash'),
                              available=row.get('available')), path))
    return sorted(rows,key=lambda pair:pair[0]['time'],reverse=True)


def client_path(requested):
    roots = [requested] if requested else [launch03.DEFAULT_DCS, launch03.DEFAULT_DCS.parent.parent]
    if not requested:
        for drive in ('C:', 'D:', 'E:', 'F:'):
            for name in ('DCS World','DCS World OpenBeta'):
                roots.extend([drive+'/'+name, drive+'/Games/'+name,
                              drive+'/Program Files/Eagle Dynamics/'+name])
    for root in roots:
        path = dedicated_host.executable(root)
        if path and path.name.lower()=='dcs.exe':
            return path
    raise RuntimeError('Select your DCS World installation folder or DCS.exe in Host settings.')


class Desktop:
    def __init__(self, notify, home=None):
        home = home or launch03.default_log().parents[2]
        self.profiles = {'local':home/'DCS', 'dedicated':home/dedicated_host.PROFILE}
        self.notify = notify
        self.lock = threading.RLock()
        self.phase = 'idle'
        self.campaign = None
        self.stopping = self.checking = False
        self.available = self.install = None
        self.message = 'Choose your campaign.'
        self.details = {}
        self.events = []
        self.config = Path(os.environ.get('LOCALAPPDATA',str(home)))/'StasiCommander'/'paths.json'
        try:
            paths = json.loads(self.config.read_bytes())
            self.paths = {k:str(paths.get(k,'')) for k in self.profiles}
        except (OSError,ValueError,AttributeError):
            self.paths = {k:'' for k in self.profiles}

    def note(self, message):
        with self.lock:
            self.message = message
            self.events = [(time.strftime('%H:%M:%S'),message)] + self.events[:11]

    def view(self, scan=False):
        with self.lock:
            data = dict(phase=self.phase, message=self.message, release=release.CURRENT,
                        events=self.events, paths=self.paths, stopping=self.stopping,
                        checking=self.checking, update=self.available[1][:12] if self.available else None,
                        **self.details)
        if scan and data['phase']=='idle':
            data['saves'] = [row for row,_ in checkpoints(self.profiles)]
        return data

    def stage(self, campaign):
        # Called under the target profile's exclusive lock, before the first MIZ.
        self.campaign=campaign
        (campaign.b.root/'shutdown.txt').unlink(missing_ok=True)
        self.select_campaign(campaign)
        clock=getattr(self,'clock',None)
        if clock is not None:
            campaign.stage_clock(clock)

    def select_campaign(self, campaign):
        choice = self.choice
        args = dict(revision=campaign.revision,session=campaign.session)
        if choice=='new':
            if campaign.blocked or campaign.selection['next'] or campaign.files(campaign.root):
                campaign.command(dict(args,action='new'))
            self.note(f'Preparing a new {release.THEATRE} campaign.')
            return
        if choice=='import':
            envelope = self.imported
        else:
            path = next((p for r,p in checkpoints(self.profiles) if r['valid'] and r['id']==choice),None)
            if path is None:
                raise RuntimeError('The selected save changed or is unavailable. Refresh the save list.')
            if not campaign.blocked and campaign.files(campaign.root)[:1]==[path]:
                if campaign.selection['next']:
                    campaign.command(dict(args,action='cancel'))
                self.note('Resuming the current campaign.')
                return
            pending=campaign.selection['next']
            if not campaign.blocked and pending and path==campaign.folder(pending['slot'])/'save-000000000001.json':
                self.note('Using the previously staged save.')
                return
            envelope = json.loads(native.read_checkpoint(path,MAX))
        campaign.command(dict(args,action='import',file=envelope))
        self.note('Checkpoint verified and staged. The original is preserved.')

    def start(self, q):
        if not isinstance(q,dict) or q.get('mode') not in self.profiles:
            raise ValueError('Select a hosting mode.')
        mode=q['mode']
        choice=q.get('choice')
        if not isinstance(choice,str) or not choice or not isinstance(q.get('path',''),str):
            raise ValueError('Choose a campaign first.')
        with self.lock:
            if self.phase!='idle' or self.checking:
                raise RuntimeError('A host is already running.')
            clock=q.get('clock')
            if clock is not None and (type(clock) is not int or not 0<=clock<86400):
                raise ValueError('Choose a valid time of day.')
            self.clock=clock
            self.choice=choice
            self.imported=q.get('file')
            self.available=None
            self.phase='starting'
            self.details={'mode':mode}
            self.notify('B')
            self.note('Checking DCS and campaign files.')
            threading.Thread(target=self.run,args=(q,),daemon=False).start()

    def run(self,q):
        mode=q['mode']
        message='DCS closed. The host has finished saving.'
        try:
            if self.choice=='import':
                campaign04.unpack(self.imported)
            path=q.get('path','').strip()
            if path.startswith(('\\\\','//')):
                raise ValueError('Choose a local DCS installation.')
            args=[]
            if mode=='dedicated':
                exe=dedicated_host.server_executable(self.profiles[mode],path or None,prompt=lambda _: '')
                args.append('--dedicated')
                if q.get('share') is not True:
                    args.append('--private-commander')
            else:
                exe=client_path(path)
            if q.get('fog') is True:
                args.append('--fog-of-war')
            self.paths[mode]=str(exe)
            self.config.parent.mkdir(parents=True,exist_ok=True)
            self.config.write_text(json.dumps(self.paths),encoding='utf8')
            self.open_browser=mode=='dedicated' and q.get('browser') is True
            self.note('Preparing the dedicated server.' if mode=='dedicated' else 'Preparing local multiplayer.')
            launch03.main(args+['--dcs',str(exe)],desktop=self)
        except (Exception,SystemExit) as exc:
            logging.exception('Desktop host failed')
            message='Could not start or maintain the host. '+str(exc)
        finally:
            with self.lock:
                self.stopping=False
                self.campaign=None
                self.imported=None
                self.details={}
                self.phase='idle'
                self.note(message)
                self.notify('I')

    def control(self, action):
        with self.lock:
            if action=='stop':
                c=self.campaign
                if self.phase!='running' or self.stopping or not c:
                    raise RuntimeError('No active campaign to shut down.')
                token=c.command(dict(action='save',revision=c.revision,session=c.session))['request']
                self.stopping=True
                self.note('Saving before shutdown. Keep the simulation unpaused.')
                threading.Thread(target=self.finish_stop,args=(c,c.session,token),daemon=True).start()
                return
            if self.phase!='idle' or self.checking:
                raise RuntimeError('Wait until hosting and update checks have finished.')
            if action=='switch-theatre':
                if not (ROOT/'Stasi.exe').is_file():
                    raise RuntimeError('The Stasi desktop executable is missing.')
                self.phase='closing'
                self.notify('T')
            elif action=='check':
                self.checking=True
                self.available=None
                self.note('Checking GitHub main for updates…')
                threading.Thread(target=self.check_update,daemon=True).start()
            elif action in ('update','quit'):
                if action=='update':
                    if not self.available:
                        raise RuntimeError('Check for updates first.')
                    self.install=self.available
                self.phase='closing'
                self.notify('Q')
            else:
                raise ValueError('Unknown desktop action.')

    def check_update(self):
        try:
            revisions=desktop_update.check()
            message=('Update available · '+revisions[1][:12]+'. Pull and restart to install.'
                     if revisions else 'Up to date with GitHub main.')
        except (OSError,RuntimeError) as exc:
            revisions=None
            message=str(exc)
        with self.lock:
            self.available=revisions
            self.checking=False
            self.note(message)

    def finish_stop(self,c,session,token):
        path=c.b.root/'shutdown.txt'
        try:
            deadline=time.monotonic()+48
            while time.monotonic()<deadline:
                with self.lock:
                    if self.campaign is not c:
                        return
                    if c.session!=session:
                        raise RuntimeError('Campaign session changed. Shutdown cancelled.')
                    if c.confirmed==token:
                        campaign04.atomic(path,session.encode('ascii'))
                        self.note('Save confirmed. Waiting for DCS to close…')
                        break
                    if c.waiting!=token:
                        raise RuntimeError('Save was not confirmed. DCS was left running.')
                time.sleep(.25)
            else:
                raise RuntimeError('Save timed out. Unpause DCS and try again.')
            deadline=time.monotonic()+55
            while time.monotonic()<deadline:
                if self.campaign is not c:
                    return
                time.sleep(.5)
            raise RuntimeError('Save confirmed. DCS has not closed yet. Close it normally if prompted.')
        except (RuntimeError,OSError) as exc:
            with self.lock:
                if self.campaign is c:
                    self.stopping=False
                    self.note(str(exc))
        finally:
            with self.lock:
                if self.campaign is c:
                    path.unlink(missing_ok=True)

    def started(self,mission,port,lan,password,address,game_password,reader):
        local='http://127.0.0.1:'+str(port)
        with self.lock:
            self.details.update(local=local,lan=lan,password=password,mission=str(mission),
                                game=address+':10308' if game_password else None,gamePassword=game_password)
            self.phase='running'
            self.note('Dedicated DCS launched.' if game_password else 'DCS launched. Host the prepared mission in multiplayer.')
        if self.open_browser:
            try:
                webbrowser.open(local)
            except OSError:
                self.note('Open '+local+' to use Commander in your browser.')


def handler(desktop):
    token=secrets.token_hex(32)
    page=release.localise((ROOT/'rebuild'/'Desktop.html').read_text(encoding='utf8'))
    page=page.replace('__OTHER_MAP__','Syria' if release.CAUCASUS else 'Caucasus')
    page=page.replace('__DESKTOP_TOKEN__',token).encode()
    class Control(BaseHTTPRequestHandler):
        def reply(self,code,value):
            html=isinstance(value,bytes)
            body=value if html else json.dumps(value,allow_nan=False).encode()
            self.send_response(code)
            self.send_header('Content-Type','text/html; charset=utf-8' if html else 'application/json')
            self.send_header('Content-Length',str(len(body)))
            self.send_header('Cache-Control','no-store')
            self.send_header('X-Frame-Options','DENY')
            self.send_header('Referrer-Policy','no-referrer')
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            code=admission(self,desktop=True)
            if code<0:
                return self.send_error(-code)
            if self.path=='/':
                return self.reply(200,page)
            if self.path=='/theatre':
                return self.reply(200,[[round(s['x']),round(s['z']),s['kind']=='airbase'] for s in territory06.SITES])
            if self.path in ('/status','/saves'):
                return self.reply(200,desktop.view(self.path=='/saves'))
            self.send_error(404)

        def do_POST(self):
            n=admission(self,desktop=True,token=token)
            if n==-400:
                return self.reply(400,{'error':'Invalid request headers or length.'})
            if n<0:
                return self.send_error(-n)
            try:
                self.connection.settimeout(10)
                q=json.loads(read_body(self,n))
                if self.path=='/host':
                    desktop.start(q)
                elif isinstance(q,dict) and set(q)=={'action'}:
                    desktop.control(q['action'])
                else:
                    raise ValueError('Expected a desktop action.')
                self.reply(202,{'ok':True})
            except (ValueError,RuntimeError,TypeError,RecursionError,OSError) as exc:
                self.reply(400,{'error':str(exc)})
        def log_message(self,*args):
            pass
    return Control


def main():
    pipe=sys.stdout
    sys.stdout=open(os.devnull,'w')
    def notify(s):
        try:
            print(s,file=pipe,flush=True)
        except OSError:
            pass
    logging.basicConfig(level=logging.INFO,format='%(asctime)s %(message)s',
                        handlers=[RotatingFileHandler(ROOT/'Commander.log',maxBytes=1000000,backupCount=2,encoding='utf8')])
    win=ctypes.WinDLL('kernel32',use_last_error=True)
    win.OpenProcess.restype=ctypes.c_void_p
    parent=ctypes.c_void_p(win.OpenProcess(0x100000,False,int(sys.argv[1])))
    if not parent:
        raise OSError('Cannot monitor the Stasi desktop window.')
    native.prepare(logging.info,packaged_only=True)
    desktop=Desktop(notify)
    with ThreadingHTTPServer(('127.0.0.1',0),handler(desktop)) as server:
        server.timeout=0.5
        notify('P'+str(server.server_port))
        while win.WaitForSingleObject(parent,0)==258:
            server.handle_request()
    if desktop.install:
        # Run separately so a loaded campaign DLL cannot block a fast-forward.
        try:
            subprocess.Popen([sys.executable,'-I',str(ROOT/'rebuild/desktop_update.py'),
                              str(os.getpid()),*desktop.install],cwd=ROOT,
                             creationflags=subprocess.CREATE_NO_WINDOW)
        except OSError as exc:
            ctypes.windll.user32.MessageBoxW(None,str(exc),'Stasi updater could not start',0x10)

if __name__=='__main__':
    main()
