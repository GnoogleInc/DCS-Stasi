"""Start Commander and DCS with a temporary Saved Games debug hook."""
import argparse
import importlib.util
from campaign04 import autosave
import csv
import hashlib
import tempfile
import logging
import time
from logging.handlers import RotatingFileHandler
import os
from contextlib import contextmanager, ExitStack
from pathlib import Path
import subprocess
import sys
import threading
import webbrowser
import socket
import secrets
from http.server import ThreadingHTTPServer

import release
import dedicated_host
import native_campaign
import liveries07
from commander03 import Reader, default_log, handler, CONFIG, private_ipv4
from debug_bridge import DebugBridge

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DCS = Path(r"D:\DCS World\bin-mt\DCS.exe")
MISSION = release.MISSION

HOOK_MARKER = b'-- Stasi local debug bridge.'


def processes():
    # Reuse the legacy launcher process guard, not its sandbox modifications.
    out = subprocess.check_output(
        ["tasklist", "/FO", "CSV", "/NH"], text=True, errors="replace", timeout=8,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    names = {"dcs.exe", "dcs_server.exe", "dcs_updater.exe"}
    rows = list(csv.reader(out.splitlines()))
    if not any(len(row) >= 2 and row[1].isdigit() for row in rows):
        raise ValueError("No process list returned")
    return sorted((row[0].lower(), row[1]) for row in rows
                  if len(row) >= 2 and row[0].lower() in names)


def report(message):
    logging.info(message)
    print(message, flush=True)


def monitor(child, reader, server_thread):
    missing = None
    previous = None
    seen = child is not None
    while server_thread.is_alive():
        try:
            current = processes()
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            # An unavailable process list is not evidence of a shutdown.
            current = None
            if previous != ("unknown", None):
                report(f"Cannot check DCS processes: {exc}")
        if current and any(name != "dcs_updater.exe" for name, _ in current):
            seen = True
        if not seen or (child is not None and child.poll() is None):
            missing = None
        elif current == []:
            if missing is None:
                missing = time.monotonic()
            if time.monotonic() - missing >= 30:
                report("No DCS process for 30 seconds. Stopping Commander.")
                return 0
        else:
            missing = None
        label = ("unknown" if current is None else
                 "running" if any(name != "dcs_updater.exe" for name, _ in current) else
                 "updating" if current else "waiting for DCS")
        reader.process_status = label
        if (label, current) != previous:
            report(f"DCS {label} {current or ''}")
            previous = (label, current)
        time.sleep(2)
    raise RuntimeError("Commander HTTP server stopped unexpectedly")

@contextmanager
def installed_debug_hook(bridge):
    # Only our own hook; never edit or remove another server's hooks.
    source=(ROOT/'rebuild'/'StasiDebugHook.lua').read_bytes()
    target=bridge.profile/'Scripts'/'Hooks'/'StasiDebugHook.lua'
    target.parent.mkdir(parents=True,exist_ok=True)
    owned = not target.exists()
    if not owned:
        existing = target.read_bytes()
        if existing.replace(b'\r\n', b'\n') != source.replace(b'\r\n', b'\n'):
            # Migrate our own earlier hook after an unclean exit: a known digest, or
            # the header line every Stasi hook carries. Anything else is someone
            # else's file and is never touched.
            normal = existing.replace(b'\r\n', b'\n')
            digest = hashlib.sha256(normal).hexdigest()
            if not normal.startswith(HOOK_MARKER) and digest not in {
                'd800a835338b16855042645909c9d273d1ee753f96cc7c79766110a15db70ac5',
                'fa9831a1bba72328b2568f4bc938dfad1285037ec1fe1a28476d6bae3b9eb8e1',
                '872ef3a5ed40256cbae68d6825acad7f9ac05799b2bbdaf5eb4b5051ce04ad12',
                '485eab64afeab804671a77c347d43a27faa0eae8032d55a3e7ea28766b949a48',
                '3ec88530a39fa5f3a90e947041756a5cb9cd4f667b7fada17d4030bf96cbf0c3',
                '8f973c2380442856442f0771b0b2555a749a70a7e31fc274c057b3851901e900',
                'f11d7242f6bd92632740a5d788e4d986520f4cf8584da2c1fe58531fecb1a5a3',
            }:
                raise RuntimeError(f'Conflicting StasiDebugHook.lua. Inspect {target}')
            with tempfile.NamedTemporaryFile(dir=bridge.root, suffix='.lua.bak', delete=False) as backup:
                backup.write(existing)
            report(f"Backed up previous Stasi hook to {backup.name}")
            if target.read_bytes() != existing:
                raise RuntimeError("Hook changed during startup")
            target.unlink()
            owned = True
    if owned:
        with target.open("xb") as hook:
            hook.write(source)
    pulse = bridge.root / "hook.pulse"
    try:
        pulse.unlink(missing_ok=True)
        yield
    finally:
        with bridge.lock:
            bridge.clear_request()
        if owned and target.exists() and target.read_bytes()==source:
            target.unlink()

def profile_authority(log):
    # Load only the shared lock module; the legacy launcher supports Python 3.9.
    spec=importlib.util.spec_from_file_location('stasi_profile_lock',ROOT/'next'/'engine'/'profile_lock.py')
    if spec is None or spec.loader is None:
        raise RuntimeError('Stasi profile ownership module unavailable')
    module=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    try:
        return module.ProfileLock(log.parent.parent)
    except (OSError,module.ProfileBusy) as exc:
        raise RuntimeError('Cannot acquire Stasi profile ownership; close other Stasi hosts and check the profile path.') from exc

def lan_binding(value):
    if value is None:
        return '127.0.0.1',None
    if value=='auto':
        addresses=[]
        # UDP connect only selects a local route; it does not send a packet.
        # Prefer the default-route interface over randomly ordered adapters.
        try:
            with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as route:
                route.connect(('192.0.2.1',9))
                candidate=route.getsockname()[0]
                if private_ipv4(candidate): addresses.append(candidate)
        except OSError:
            pass
        try:
            candidates=socket.getaddrinfo(socket.gethostname(),None,socket.AF_INET)
            addresses=list(dict.fromkeys(addresses+[row[4][0] for row in candidates if private_ipv4(row[4][0])]))
        except OSError:
            pass
        if not addresses:
            raise RuntimeError('No private IPv4 address found. Connect to your LAN or use --lan ADDRESS.')
        value=addresses[0]
        if len(addresses)>1:
            report('LAN addresses: '+', '.join(addresses)+' (use --lan ADDRESS to select another)')
    if not private_ipv4(value):
        raise ValueError('Commander LAN address must be a private IPv4 address')
    return value,secrets.token_urlsafe(18)


def main(argv=None,desktop=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dcs", type=Path, help="DCS executable or installation folder (dedicated mode)")
    parser.add_argument("--log", type=Path, help="Override the normal client log path (not used in dedicated mode)")
    parser.add_argument("--dedicated", action="store_true", help="Launch a headless Stasi server and automatically host the prepared mission")
    parser.add_argument("--profile", default=dedicated_host.PROFILE, help="Separate Saved Games name for dedicated mode")
    parser.add_argument("--game-port", type=int, default=dedicated_host.SERVER_PORT)
    parser.add_argument("--server-name", default="Stasi Syria")
    parser.add_argument("--max-players", type=int, default=8)
    parser.add_argument("--private-commander",action="store_true",help="Allow LAN game clients but keep Commander on this computer")
    parser.add_argument("--app-window",action="store_true",help="Open a laptop Commander window")
    parser.add_argument("--local-only", action="store_true", help="Bind Commander and the game to loopback only (dedicated mode)")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--lan", nargs="?", const="auto", metavar="ADDRESS", help="Allow private LAN access with temporary browser credentials. Optionally specify the host IPv4 address.")
    parser.add_argument("--fog-of-war", action="store_true", help="Normal campaign: native F10 fog of war. Default is unrestricted development visibility.")
    args = parser.parse_args(argv)
    args.desktop=desktop
    if os.name != "nt":
        raise RuntimeError("This launcher is intended for Windows.")
    if sys.version_info < (3, 9):
        raise RuntimeError("Python 3.9 or newer is required.")
    if args.dedicated:
        if args.log is not None:
            parser.error('--dedicated selects its own log via --profile; do not pass --log')
        if args.local_only and args.lan is not None:
            parser.error('--local-only and --lan cannot be combined')
        args.profile=dedicated_host.profile_name(args.profile)
        profile=default_log().parent.parent.parent/args.profile
        args.log=profile/'Logs'/'dcs.log'
        if not args.local_only and args.lan is None:
            args.lan='auto'
        if args.game_port==args.port or args.port==dedicated_host.WEB_PORT or args.game_port==dedicated_host.WEB_PORT:
            parser.error('Game, Commander and DCS Web GUI ports must be different')
        if not 1<=args.game_port<=65535 or not 1<=args.max_players<=64:
            parser.error('Invalid game port or player count')
    else:
        args.log=args.log or default_log()
        args.dcs=args.dcs or DEFAULT_DCS
        if not args.dcs.is_file() and args.dcs == DEFAULT_DCS:
            args.dcs = DEFAULT_DCS.parent.parent / "bin" / "DCS.exe"
    if not MISSION.is_file():
        raise FileNotFoundError(str(MISSION))
    args.log=args.log.resolve()
    args.log.parent.mkdir(parents=True,exist_ok=True)
    with profile_authority(args.log):
        if processes():
            raise RuntimeError("Close DCS and its updater before launching Stasi.")
        if args.dedicated:
            args.dcs=dedicated_host.server_executable(args.log.parent.parent,args.dcs)
        native_campaign.prepare(report)
        report("Campaign economy: in-process " + ("C++" if native_campaign.lib else "Python"))
        # Bind before starting DCS; never attach to or kill an unrelated server.
        reader=Reader(args.log)
        address,password=lan_binding(args.lan)
        args.game_address=address
        if args.private_commander:
            address,password='127.0.0.1',None
        lan_address=address if password else None
        with ThreadingHTTPServer((address,args.port),handler(reader,lan_address=lan_address,lan_password=password)) as server:
            debug=DebugBridge(reader,CONFIG['aircraft_prices'])
            debug.fog_of_war=args.fog_of_war
            report('F10 visibility: '+('Fog of war (campaign)' if args.fog_of_war else 'All (development)'))
            debug.arrival_liveries=liveries07.discover(args.dcs.resolve().parent.parent,debug.profile)
            report("Civilian arrival liveries: "+(", ".join(
                k+" ["+", ".join(v)+"]" for k,v in debug.arrival_liveries.items()) or "none found; using DCS defaults"))
            server.RequestHandlerClass=handler(reader,debug,lan_address=lan_address,lan_password=password)
            with installed_debug_hook(debug), autosave(debug,desktop.stage if desktop else None):
                campaign=debug.campaign
                if campaign.world_error and (desktop or not campaign.blocked):
                    raise RuntimeError(campaign.world_error)
                with ExitStack() as local:
                    if lan_address:
                        # Same host and command queue, separate loopback listener.
                        laptop=local.enter_context(ThreadingHTTPServer(('127.0.0.1',server.server_port),handler(reader,debug)))
                        worker=threading.Thread(target=laptop.serve_forever,daemon=True)
                        worker.start()
                        local.callback(worker.join)
                        local.callback(laptop.shutdown)
                        report(f"Laptop Commander: http://127.0.0.1:{server.server_port}")
                    return run_server(server,args,campaign.ready_path,reader,password)

def open_app(port):
    url=f'http://127.0.0.1:{port}'
    for root in ('ProgramFiles(x86)','ProgramFiles','LOCALAPPDATA'):
        if not os.environ.get(root): continue
        edge=Path(os.environ[root])/'Microsoft/Edge/Application/msedge.exe'
        if edge.is_file():
            subprocess.Popen([str(edge), '--app='+url])
            return
    webbrowser.open(url)

def run_server(server,args,mission,reader,password=None):
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        url = f"http://{server.server_address[0]}:{server.server_port}"
        report(f"Commander: {url}")
        if password:
            print("Open that URL on your desktop. Username: stasi",flush=True)
            print("Temporary Commander password: "+password,flush=True)
            print("Use only on your trusted private network. Do not forward this port to the internet.",flush=True)
        report(f"Reading: {args.log}")
        if getattr(args,'app_window',False):
            try: open_app(server.server_port)
            except OSError: report(f"Open http://127.0.0.1:{server.server_port} on this computer.")
        game_address=getattr(args,'game_address',server.server_address[0])
        desktop=getattr(args,"desktop",None)
        game_password=None
        if mission:
            if args.dedicated:
                game_password=dedicated_host.prepare(args.log.parent.parent,mission,game_address,name=args.server_name,port=args.game_port,players=args.max_players)
                report(f"Dedicated mission: {mission}")
                report(f"DCS direct connect: {game_address}:{args.game_port}")
                print("Temporary DCS game password: "+game_password,flush=True)
                print("Join as spectator, wait for Campaign READY, then select an aircraft.",flush=True)
            else:
                report(f"Host this mission in multiplayer: {mission}")
            report("Mission SHA-256: "+hashlib.sha256(mission.read_bytes()).hexdigest())
            if not args.dedicated:
                report("Select Blue Observer, unpause and wait for Campaign READY before choosing an aircraft.")
        else:
            report("Select a campaign in Commander for recovery, then host the file under Next host.")
        print("Keep this window open. Commander will stop when DCS exits.", flush=True)
        dcs = None
        if args.dedicated and not mission:
            report('Dedicated startup requires a prepared campaign. Select or recover it in Commander, then restart the launcher.')
            return monitor(None,reader,thread)
        try:
            command=dedicated_host.command(args.dcs,args.profile) if args.dedicated else [str(args.dcs.resolve())]
            dcs = subprocess.Popen(command, cwd=str(args.dcs.resolve().parent))
            report(f"Launched {args.dcs} (PID {dcs.pid})")
        except OSError as exc:
            if args.dedicated or desktop:
                raise RuntimeError(f"Could not start DCS: {exc}") from exc
            report(f"Start DCS manually. Could not launch {args.dcs}: {exc}")
        try:
            if desktop:
                desktop.started(mission,server.server_port,url if password else None,password,
                                game_address,game_password,reader)
            elif not args.dedicated:
                webbrowser.open(url)
        except Exception as exc:
            print("Open Commander manually:", url, "(", exc, ")", flush=True)
        return monitor(dcs, reader, thread)
    finally:
        server.shutdown()
        thread.join()

if __name__ == "__main__":
    try:
        logfile = ROOT / "Commander.log"
        logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s",
                            handlers=[RotatingFileHandler(logfile, maxBytes=1000000,
                                                          backupCount=2, encoding="utf-8")])
        report(f"Commander host starting. Foundation {release.CURRENT}. Log: {logfile}")
        sys.exit(main())
    except KeyboardInterrupt:
        report("Commander stopped. DCS was not terminated by the launcher.")
        sys.exit(130)
    except Exception as exc:
        logging.exception("Launcher failure")
        print("Launcher error:", exc, file=sys.stderr)
        sys.exit(1)

