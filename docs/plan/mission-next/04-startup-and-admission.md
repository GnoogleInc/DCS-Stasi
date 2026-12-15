# N04 · Package, startup, admission and configuration

15 December 2026 · Local design · Baseline d73d72bd

## 1. Source review

- Start Stasi.cmd and rebuild/launch03.py 112–175 provide one entry point,
  local Commander, hook ownership, optional path fallback and launch. Keep
  the single entry point. Separate worker restart from this launch path.
- src/mission/startup.lua stages work and stops on failure. Keep visible
  progress. Replace any fallback that would run a full restore in one turn
  with bounded N02A operations.
- rebuild/release.py distinguishes current from display-compatible releases.
  Only the selected approved build can accept mutations. An older log
  cannot unlock the new gate.
- rebuild/world04.py and N02B.8 own next-host preparation. Keep the active
  file immutable. N02B.8 exact A/B and clock revision checks supersede
  acceptance by short stamp.
- The N02 assembled intermediate 5793–5872 and 6975–6983 verifies stores
  and fields before ordinary reconciliation. It allows isolated hostile
  fields to remain deferred after a first attempt. D123 goes further.
  Keep remote checks outside the HQ admission dependency.
- rebuild/StasiDebugHook.lua 69–170 handles observer entry, forced spectator
  checks and challenge-bound fallback when a mission reply is missing.
  Keep one admission decision through the whole session. A callback pulse
  alone proves neither restore nor readiness.

## 2. Immutable launch plan

    Launch = (launch ID, installation fingerprint, selected profile,
              campaign ID, save slot, selection generation, checkpoint digest,
              BuildKey, sealed digest, configuration revision, hook digest)
    Binding = (Launch, mission instance, challenge, SessionKey,
               binding generation, authority incarnation, capability digest)
    Admission = (Binding, revision, phase, permitted roles, blocked scopes,
                 outstanding checks, reason codes, expiry, power generation)

Resolve paths only from approved installation and profile roots. Keep
runtime, host configuration and release hashes separate from the worker
version. Reject duplicate inputs, ambiguous profiles, unsupported schema
and missing mandatory capabilities before mutation. Fingerprint the launch
according to the changed-playable-build rule. Pure documentation and
runtime observations are excluded. A compatible in-session replacement
uses N03 without producing another launch. Never overwrite a different
campaign or silently treat a damaged selection as empty.

| Change | Boundary |
|---|---|
| Compatible planner binary | N03 read-only attach and epoch change |
| Supported host setting | typed host transaction with expected revision and explicit effective time |
| Clock, weather, labels or F10 profile | N02B.8 next prepared archive |
| Mission bootstrap, native operation schema or callback owner | require appropriate mission or host restart and requalification |
| Safety policy or supervisor | independent owned lifecycle, no weakening by Commander or planner |

Adopt the existing typed hook boundary as comparison control only. A new
adapter must be installed, authenticated and qualified for the actual host.
No general file access or change to the DCS installation is required by
this design. If a supported integration profile later requires a separate
host change, inventory and prove that dependency before activation.

## 3. Boot without a pilot dependency

    start():
        open lightweight local status and independent supervisor
        if battery or unknown power: show cached status only, return
        require stable AC preflight, valid sensors, resource and ownership checks
        acquire one host lease, refuse unrelated running DCS or updater
        reserve Commander endpoint and verify selected profile
        resolve launch and durable state, validate N02B.8 prepared copy
        verify ownership before installing any temporary hook
        bind authenticated authority in closed state, start owned simulator
        publish exact file and waiting reason for multiplayer hosting

    on_mission_begin():
        invalidate old admission, rotate challenge, establish exact current binding
        permit spectator and verified non-unit Blue Observer only
        keep pulse and role checks alive while model clock is paused
        wait for supported model clock before calling mission code
        validate launch manifest, boot identity, hook and mission capabilities
        accept archive exactly once, open RESTORING with explicit permits

    restore_visit():
        take one bounded eligible operation in dependency order
        validate ledger and reconcile held scopes before projecting inventory
        establish HQ and territory identity, then required warehouses
        restore HQ stock, serials and required local outstanding claims
        hold unverified remote fields, manifests and every dependent action
        queue remaining checks fairly after local restore and ramp allocation
        require fresh aircraft projection and matching server and mission census
        publish immutable proof for current admission revision

Never wait for an ordinary aircraft slot to start restore. If the listen
host must unpause, display the exact Blue Observer instruction before the
first mission call. That role neither checks out stock nor advances income.
Restore mode allows only enumerated restoration operations. Do not create
campaign work merely to warm a cache. No new pilot claim during restore.

A conflicting hook path or unknown ownership blocks installation without
removing the file. Verify the exact backed-up digest and current ownership
on cleanup. Leave independently modified files untouched. On launch failure
unwind owned resources in reverse order, preserving state and recovery data.
Never infer process ownership from executable name alone. Late launcher
exit cannot tear down another launch's hook or request file.

## 4. One gate and scoped availability

    decide_gate(state):
        if stop latched: CLOSING
        if binding stale or capability projection missing: deny new work
        if required restore or field proof missing: remain RESTORING
        if incomplete census or premature occupants unresolved: remain locked
        if required global coverage lost after admission: DEGRADED
        otherwise READY with explicit unavailable local scopes

    check_action(request):
        always allow verified spectator exit through normal DCS checks
        apply N02B.6 observer exemption during startup
        compare full current session, grant revision, lease and actor role
        require READY and every resource in request scope eligible
        repeat critical checks at actual native grant
        return scoped reason on refusal, never a second READY decision

Before initial READY compare the complete current binding, server census,
mission observation and safety revisions again in the gate owner. A later
gap revokes affected permissions immediately. A scoped fault can leave
unrelated fields operable only with provable isolation. If scope is unknown,
close ordinary admission globally. A worker outage alone stops planner
proposals. It neither resets player admission nor authorises new planner
work. Preserve protected occupants. N02A controls phase transitions.
After a gate fault reopen only through the verified recovery transition
allowed for that phase. No automatic relaunch after power restoration.

| Published reason | Player-facing text |
|---|---|
| HOST_WAIT | Host the listed Syria mission. |
| MODEL_WAIT | Host, enter Blue Observer and unpause. Aircraft slots are locked. |
| RESTORE | Restoring the selected campaign and checking open transactions. |
| FIELD_WAIT | Checking friendly airfields and their stock. |
| CENSUS_WAIT | Checking player slots before opening aircraft access. |
| READY | Campaign ready. Choose an available aircraft. |
| SCOPE_HELD | This location is unavailable while its stock is checked. |
| STOPPING | New actions are closed. The host is stopping. |

Commander and chat render the same admission revision. The hook alone
announces READY after consuming current authority proof and completing
local enforcement. A delayed status cannot replace a newer revision.
Display completed and required counts when known, last progress age,
blocked scope and next safe action. Never report a successful checkpoint
until verified. Keep detailed causes host-only. A pause with no eligible
pilots allows admission and monitoring without campaign progression.

## 5. Interruption and proof

- Crash after preparation before acceptance leaves the pending revision.
  A new attempt checks both active file identity and current selection.
- Hook receives a valid direct reply and delayed fallback. Consume one
  current challenge and never regress to an earlier startup observation.
- Failed HQ warehouse blocks initial READY. An isolated remote warehouse
  blocks only dependent actions. Failed hostile fields remain deferred.
- Last pilot leaves while a worker is being replaced. Protect remaining
  crew and hold campaign time. Rejoining requires no previous pilot.
- Unplug during restore revokes ordinary and restore permits. N02A-H owns
  the stop. Do not wait for remaining fields or delete unresolved records.

Proposed 1,024 B admission summary includes 256 B binding, eight 32 B
digests, sixteen 16 B counters or flags and 256 B reason metadata. Large
scope lists require immutable paged proof. No truncated permission list.
Gate checks use a local complete revision, never synchronous transport.
Record initial gate duration, per-stage age, callback budget overruns,
premature admissions, missed revocations and duplicate announcements.

| IDs | Cases | Expected |
|---|---|---|
| BO01–03 | failed preflight, occupied endpoint, foreign hook | no ordinary launch or foreign modification |
| BO04–06 | wrong archive, older log, stale fallback | no unlock |
| BO07–09 | observer only, paused host, first pilot absent | restore can start after unpause, no pilot prerequisite |
| BO10–12 | unknown pilot, missed callback, failed spectator readback | retain protection and block negative proof |
| BO13–15 | deferred hostile field, failed HQ stock, missing scope page | local exclusion, startup block, fail closed |
| BO16–18 | simultaneous first slots, worker replacement, no pilots | serialise checkout, preserve gate, pause progression |
| BO19–21 | power loss, stale cleanup, hook edited externally | stop once, reject old cleanup, preserve external edit |
| BO22–24 | older status, lost READY chat, Commander restart | ignore, retain authority, display current revision |

Offline Boolean exercise enumerated 16,384 combinations of ten required
core predicates (field and secondary checks in the model denote required
local checks only) and four local, hostile, observer and pilot flags. Sixteen
combinations met all core predicates. Eight allowed the chosen local
scope, eight allowed progress and eight had a deferred hostile field.
This is a dependency check only. BO01–24 and live startup remain untested.

Local startup design complete. N03 transport qualification, N05 storage,
N08 exact UI, N10 Windows lifecycle, sensor and multiplayer checks remain.

### Decision reconciliation

D123 makes local HQ readiness authoritative. The assembled 06a30 path
waits for additional synchronisation. The proposed gate permits verified
HQ slots without waiting for the enemy manifest, all distant field attempts
or a fully displayed reserve fleet. Quarantine a deferred field and any
shared scope that cannot be isolated. Never present an unavailable field
as selectable stock. Preserve the 30-second mission notice and hook chat
with the same revision. A skipped message cannot unlock the gate.

D128 permits startup work while the host spectates. Keep restore, manifest
reconciliation and read-only planning preparation independent of pilot count.
For the owner's no-pilot pause, do not advance campaign time or commit new
simulation assignments during the pause. This differs from the historical
spectator dispatch path. D130 opening review becomes eligible after the first
advancing campaign second and verified prerequisites. Do not use wall time.
