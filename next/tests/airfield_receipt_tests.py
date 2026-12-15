"""Source-format airfield evidence fixtures; no native or monetary effects."""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'engine'))
from durable_outbox import Envelope
from airfield_receipts import review_airfield

S,R='a'*32,'b'*32
prefix=b'INFO [STASI-06a30] '

def ack(state, session=S, request=R):
    return prefix+f'debug ack session={session} id={request} result={state} detail=fixture'.encode()

def report(atc='normal', rapid='off', runway='22', session=S):
    return prefix+f'airfield {session} {atc} {rapid} none 0 0 {runway}'.encode()

def env(kind):
    return Envelope(1,R,'c'*64,0,f'airfield|{kind}|1'.encode(),S)

checks=0

def check(ok):
    global checks
    checks+=1
    if not ok: raise AssertionError(f'check {checks}')

def review(kind,lines,expected):
    got=review_airfield(env(kind),lines,window_complete=True)
    check(got.state==expected)
    check((got.evidence_digest is not None)==(expected=='corroborated_candidate'))

for kind,observed in [('Normal',report()),('Silent',report(atc='silent')),('RapidOn',report(rapid='on')),('RapidOff',report()),('Runway04',report(runway='04')),('Runway22',report()),('RunwayAuto',report(runway='automatic'))]:
    review(kind,[ack('queued'),observed,ack('applied')],'corroborated_candidate')
    review(kind,[observed,ack('applied')],'applied_unverified')
    review(kind,[ack('queued'),observed,ack('applied'),ack('rejected')],'contradictory')
for kind in ('AlignOn','AlignOff'):
    review(kind,[ack('queued'),report(),ack('applied')],'applied_unverified')
review('Silent',[ack('queued'),report(),ack('applied')],'applied_unverified')
review('Normal',[ack('queued'),report(session='d'*32),ack('applied')],'applied_unverified')
review('Normal',[ack('queued'),report(),ack('queued',request='d'*32),ack('applied')],'applied_unverified')
review('Normal',[ack('queued'),report(),ack('applied',request='d'*32)],'queued')
review('Normal',[ack('rejected')],'terminal_review_required')
review('Normal',[ack('review')],'terminal_review_required')
review('Normal',[ack('applied'),ack('queued')],'contradictory')
review('Normal',[],'unknown')
check(review_airfield(env('Normal'),[ack('queued'),report(),ack('applied')]).state=='incomplete_window')
for bad in ([b'x'*4097],[b'x']*513,[b'a\nb']):
    try: review_airfield(env('Normal'),bad,window_complete=True)
    except ValueError: check(True)
    else: check(False)
print(f'{checks} airfield evidence assertions passed')
