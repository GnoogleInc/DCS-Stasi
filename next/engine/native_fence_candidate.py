"""Opt-in stop-only fence for candidate mission and companion host hook.

Not a live permit channel. No production launcher publishes the marker yet.
"""
from pathlib import Path

MARK = b'-- STASI_NEXT_HOST_FENCE\n'
STOP_FILE = 'host-stop.txt'
SETUP = b'StasiDebug={}\n'
TICK = b'local function tick(_,now)\n'
SUBMIT = b'function StasiDebug.submit(session,id,action,kind,quantity,manifest)\n'
RELOAD = b'function StasiDebug.reloadArrival(session,id,kind,source)\n'
RECOVER = b'function StasiDebug.recoverFromMap(session,id,kind,action)\n'
HOOK_SETUP = b'local callbacks={}\n'
HOOK_POLL = b'    lastPoll=now\n'


def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError('native fence anchor changed: '+repr(old))
    return source.replace(old,new)


def mission(source):
    if type(source) is not bytes or MARK in source:
        raise ValueError('invalid or already fenced mission candidate')
    module = b'''do
    local stopped=false
    function StasiDebug.hostFenced() return stopped end
    function StasiDebug.fenceHost(session)
        if type(session)~="string" or #session~=32 or not session:match("^[a-f0-9]+$") or session~=debugSession then
            return "wrong session"
        end
        if not stopped then stopped=true;pcall(log,"host safety fence session="..session) end
        return "fenced"
    end
end
'''
    source=replace(source,SETUP,SETUP+MARK+module)
    # Stop the original tick before native mutations or checkpoint work. Never
    # turn unconsumed queued work into a successful or rejected receipt.
    source=replace(source,TICK,TICK+b'    if StasiDebug.hostFenced() then return now+2 end\n')
    for anchor in (SUBMIT,RELOAD,RECOVER):
        source=replace(source,anchor,anchor+b'    if StasiDebug.hostFenced() then return "unavailable" end\n')
    return source


def hook(source):
    if type(source) is not bytes or MARK in source:
        raise ValueError('invalid or already fenced hook candidate')
    source=replace(source,HOOK_SETUP,HOOK_SETUP+MARK+b'local hostStopped=false\n')
    # A stop-only marker is intentionally not a grant or a freshness proof.
    # Keep the latch across onMissionLoadBegin and never resume on deletion.
    poll=b'''    local checked,marker=pcall(lfs.attributes,lfs.writedir().."StasiDebug/host-stop.txt")
    if not checked or marker then hostStopped=true end
    if hostStopped then
        if type(startupSession)=="string" and #startupSession==32 and startupSession:match("^[a-f0-9]+$") then
            local code=string.format("if StasiDebug and StasiDebug.fenceHost then return StasiDebug.fenceHost(%q) end return 'unavailable'",startupSession)
            local dispatch="if StasiDebug then "..code.." end if a_do_script then return a_do_script("..string.format("%q",code)..") end return 'unavailable'"
            pcall(net.dostring_in,"mission",dispatch)
        end
        return
    end
'''
    return replace(source,HOOK_POLL,HOOK_POLL+poll)


def publish_stop(root):
    """Candidate marker only. Caller must own the profile; never clear it here."""
    path=Path(root)/STOP_FILE
    try:
        with path.open('xb') as f:
            f.write(b'STOP\n')
    except FileExistsError:
        pass
    return path
