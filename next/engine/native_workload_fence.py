"""Extend the candidate stop latch to audited script entry points.

Deliberately patch explicit anchors, not DCS API globals. New or changed
callback registration sites require another audit before assembly.
"""
from native_fence_candidate import MARK, replace

WORKLOAD_MARK = b'-- STASI_NEXT_WORKLOAD_FENCE\n'
ENTRIES = (
    b'function StasiDebug.restore(packet)\n',
    b'function StasiDebug.groundBudget(session,credit)\n',
    b'function StasiDebug.enemyAircraft(session,wire)\n',
    b'function StasiDebug.saveNow(session,id)\n',
)
PLAYER = (
    b'function transport.command(args)\n',
    b'function ground.marker(e)\n',
)
DRAW = b'function territoryMap.draw(_,now)\n'
EVENT = b'world.addEventHandler({onEvent=function(_,e)\n'
EVENTS = tuple(EVENT + line for line in (
    b'    if not e.initiator then return end\n',
    b'    local touch=E.S_EVENT_RUNWAY_TOUCH and e.id==E.S_EVENT_RUNWAY_TOUCH\n',
    b'    local death=e.id==E.S_EVENT_DEAD or e.id==E.S_EVENT_CRASH or e.id==E.S_EVENT_UNIT_LOST\n',
    b'    local ok,err=pcall(ground.marker,e)\n',
))
INTEL = b'world.addEventHandler({onEvent=function(_,e)Fleet.intel.event(e)end})'
SLOT = b'function callbacks.onPlayerTryChangeSlot(id,side,slot)\n'
# Some callbacks are declared before StasiDebug exists. Resolve at invocation.
GATE = b'    if StasiDebug and StasiDebug.hostFenced and StasiDebug.hostFenced() then return end\n'


def mission(source):
    if type(source) is not bytes or source.count(MARK)!=1 or WORKLOAD_MARK in source:
        raise ValueError('expected one base mission fence')
    # Count the audited registration sites, including the compact intel handler.
    if source.count(b'world.addEventHandler(')!=5 or source.count(b'timer.scheduleFunction(')!=2:
        raise ValueError('native workload callback inventory changed')
    source=replace(source,MARK,MARK+WORKLOAD_MARK)
    for anchor in ENTRIES:
        source=replace(source,anchor,anchor+b'    if StasiDebug.hostFenced() then return "unavailable" end\n')
    for anchor in (*PLAYER,DRAW):
        source=replace(source,anchor,anchor+GATE)
    for anchor in EVENTS:
        source=replace(source,anchor,EVENT+GATE+anchor[len(EVENT):])
    source=replace(source,INTEL,b'world.addEventHandler({onEvent=function(_,e)\n'+GATE+b'    Fleet.intel.event(e)\nend})')
    return source


def hook(source):
    if type(source) is not bytes or source.count(MARK)!=1 or WORKLOAD_MARK in source:
        raise ValueError('expected one base hook fence')
    original=b'''    local checked,marker=pcall(lfs.attributes,lfs.writedir().."StasiDebug/host-stop.txt")
    if not checked or marker then hostStopped=true end
    if hostStopped then
'''
    source=replace(source,original,b'    if hostStopObserved() then\n')
    anchor=b'local hostStopped=false\n'
    source=replace(source,anchor,anchor+WORKLOAD_MARK+b'''local function hostStopObserved()
    if not hostStopped then
        local checked,marker=pcall(lfs.attributes,lfs.writedir().."StasiDebug/host-stop.txt")
        if not checked or marker then hostStopped=true end
    end
    return hostStopped
end
''')
    # Check even if no simulation frame has yet observed the stop. Spectators
    # remain allowed; existing pilots are not ejected by this extension.
    source=replace(source,SLOT,SLOT+b'    if DCS.isServer() and hostStopObserved() and side~=0 and slot~="" then return false end\n')
    return source
