"""Opt-in in-memory patch of the legacy source. Never writes a MIZ or save."""
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]/'native'
SETUP=b'local ready=false\n'
POLL=b'            landingTests.runwayReport(b,now)\n'
RESERVE=b'                local list,keep,reserved=reserve(b)\n'
MARK=b'-- STASI_NEXT_PARKING_CANDIDATE\n'


def prepare(source):
    if type(source) is not bytes or MARK in source or source.count(SETUP)!=1 or source.count(POLL)!=1 or source.count(RESERVE)!=1:
        raise ValueError('unexpected or already patched legacy source')
    producer=(ROOT/'parking_observation.lua').read_bytes()
    schedule=(ROOT/'parking_schedule.lua').read_bytes()
    # Isolate module locals in nested functions; preserve the existing allocator.
    module=MARK+b'do\n    local function producer()\n'+producer+b'\n    end\n    local function schedule()\n'+schedule+b'\n    end\n    local sampling=schedule()\n    landingTests.parkingObserver=sampling.new(producer(),log)\n    landingTests.parkingReservations=sampling.reservations(log)\nend\n'
    # Existing report tick and safe/idle gate. No extra world clearance queries.
    poll=POLL+b'            if safe and not busy and now>=pauseSyncUntil and next(players)~=nil then\n                pcall(landingTests.parkingObserver,b,debugSession,now,campaignOffset+math.floor(now-started),true)\n            end\n'
    reserve=RESERVE+b'                pcall(landingTests.parkingReservations,debugSession,now,campaignOffset+math.floor(now-started),list,reserved)\n'
    return source.replace(SETUP,module+SETUP).replace(POLL,poll).replace(RESERVE,reserve)
