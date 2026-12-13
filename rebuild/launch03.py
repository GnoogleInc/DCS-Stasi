"""Start Commander and DCS with a temporary Saved Games debug hook."""
import argparse
import csv
import os
from contextlib import contextmanager
from pathlib import Path
import subprocess
import sys
import threading
import webbrowser
from http.server import ThreadingHTTPServer

from commander03 import Reader, default_log, handler, CONFIG
from debug_bridge import DebugBridge

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DCS = Path(r"D:\DCS World\bin-mt\DCS.exe")
MISSION = ROOT / "releases" / "DCS_Stasi_Foundation_03f.miz"

def running_dcs():
    # Reuse the legacy launcher process guard, not its sandbox modifications.
    out = subprocess.check_output(
        ["tasklist", "/FO", "CSV", "/NH"], text=True, errors="replace",
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    names = {"dcs.exe", "dcs_server.exe", "dcs_updater.exe"}
    return any(row and row[0].lower() in names for row in csv.reader(out.splitlines()))

@contextmanager
def installed_debug_hook(bridge):
    # Only our own hook; never edit or remove another server's hooks.
    source=(ROOT/'rebuild'/'StasiDebugHook.lua').read_bytes()
    target=bridge.profile/'Scripts'/'Hooks'/'StasiDebugHook.lua'
    target.parent.mkdir(parents=True,exist_ok=True)
    owned=not target.exists()
    if not owned and target.read_bytes()!=source:
        raise RuntimeError('Conflicting StasiDebugHook.lua; inspect '+str(target))
    if owned:
        with target.open("xb") as hook:
            hook.write(source)
    try:
        yield
    finally:
        bridge.path.unlink(missing_ok=True)
        if owned and target.exists() and target.read_bytes()==source:
            target.unlink()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dcs", type=Path, default=DEFAULT_DCS)
    parser.add_argument("--log", type=Path, default=default_log())
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    if os.name != "nt":
        raise RuntimeError("This launcher is intended for Windows.")
    if sys.version_info < (3, 9):
        raise RuntimeError("Python 3.9 or newer is required.")
    if not args.dcs.is_file():
        raise FileNotFoundError(str(args.dcs))
    if not MISSION.is_file():
        raise FileNotFoundError(str(MISSION))
    if running_dcs():
        raise RuntimeError("Close DCS and its updater before launching Stasi.")
    mission = MISSION
    # Bind before starting DCS; never attach to or kill an unrelated server.
    reader=Reader(args.log)
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler(reader)) as server:
        debug=DebugBridge(reader,CONFIG['aircraft_prices'])
        server.RequestHandlerClass=handler(reader,debug)
        with installed_debug_hook(debug):
            return run_server(server,args,mission)

def run_server(server,args,mission):
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        url = f"http://127.0.0.1:{server.server_port}"
        print("Commander:", url, flush=True)
        print("Reading:", args.log, flush=True)
        print("Host this mission in multiplayer:", mission, flush=True)
        print("Keep this window open. Commander will stop when DCS exits.", flush=True)
        dcs = subprocess.Popen([str(args.dcs.resolve())], cwd=str(args.dcs.resolve().parent))
        try:
            webbrowser.open(url)
        except Exception as exc:
            print("Open Commander manually:", url, "(", exc, ")", flush=True)
        exit_code = dcs.wait()
        print("DCS exited with code", exit_code, flush=True)
        return exit_code
    finally:
        server.shutdown()
        thread.join()

if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("Commander stopped. DCS was not terminated by the launcher.")
        sys.exit(130)
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        print("Launcher error:", exc, file=sys.stderr)
        sys.exit(1)
