# N02A-H — Built-in Stasi host protection (pseudocode revision 3)

15 December 2026. Owner intends laptop testing and wants system telemetry built into Stasi. One installation, one Start Stasi launcher, one Commander interface. No separate user-facing monitor required. The supervisor runs as an independent bundled process so a DCS/engine crash cannot kill its monitoring. This document is design only. Revision 2 makes verified AC power mandatory for normal campaign operation; sections 7–9 refine battery policy; sections 10–13 supersede earlier stop and lease pseudocode wherever they differ.

## 1. Integration and authority

Stasi supervisor launches its HostGuard child before campaign processes, retains it during engine replacement and until all owned processes exit. HostGuard uses a private local authenticated channel with authority and native adapter; Commander consumes a read-only host-only projection. No public player hardware details. The launcher shows preflight and stop reasons even if Commander fails. Guard never calls simulator APIs itself, edits hardware settings, controls fans/voltage, changes firmware, installs a kernel driver automatically, or terminates unrelated programs. Firmware/OS protections remain enabled. Software cannot guarantee against damage.

Known intended laptop: Ryzen AI 7 350, integrated Radeon 860M, approximately 24 GB visible RAM. Detect actual host and limits, do not assume this hardware. CPU Tjmax listed by AMD as 100 C; not a recommended target. Lower verified OEM limits take precedence. Do not apply CPU limit to GPU, SSD or battery.

TYPE Quality = VALID | UNAVAILABLE | STALE | INVALID | TIMEOUT
TYPE Reading = (device, sensor, metric, unit, value?, captured_monotonic_ms, provider_generation, quality)
TYPE SafetyState = STARTUP_HOLD | NORMAL | LIMITED | PROTECT | STOP_LATCHED
TYPE SafetyLease = (guard_instance, session, receiver_challenge, sequence, state, allowed_classes)
TYPE OwnedProcess = (retained_process_handle, creation_time, image_identity, session, launched_by_stasi)
TYPE WorkClass = ESSENTIAL | NORMAL | OPTIONAL

ESSENTIAL: event capture, verification, receipt reconciliation, bounded checkpoint/stop; NORMAL: new planning and native load-increasing mutations; OPTIONAL: terrain export, cache building, dense telemetry, benchmarks. Unknown work class denied. Safety overrides performance optimisation, temporarily and equally for both factions; no fictional losses, artificial strategic quotas or arbitrary destruction to save CPU.

## 2. Telemetry

| Metric | Candidate source | Cadence |
|---|---|---|
| CPU temperature, clocks, package power, throttle flags | verified OEM/approved read-only sensor provider | 1 s |
| GPU temperature, load, clocks, shared memory | verified provider/Windows counters | 1–2 s |
| RAM available and total | GlobalMemoryStatusEx | 1 s |
| System commit total and limit | GetPerformanceInfo | 1 s |
| CPU load and per-process CPU time | GetSystemTimes/GetProcessTimes | 1 s |
| DCS/engine/authority/guard private bytes and working set | GetProcessMemoryInfo | 1 s |
| Battery charge, AC status | GetSystemPowerStatus plus power-source notifications | 1 s while active; 5 s standby |
| Disk space, process I/O | GetDiskFreeSpaceEx, OS counters | 5 s |
| SSD temperatures/health, fans, battery temperature | approved read-only sensors if available | 2–5 s |
| New WHEA hardware events | Windows Event Log subscription | asynchronous |
| DCS model advance, callback cost, pending work, heartbeat | Stasi native adapter/integration | 1 s |

Shared GPU memory overlaps system RAM; never add twice. DXGI QueryVideoMemoryInfo describes the calling process's budget/usage, not arbitrary DCS usage. LibreHardwareMonitor is a candidate, not adopted; some sensors need administrator access. No automatic elevation; trusted supported provider only. Never treat an ACPI thermal zone as confirmed CPU die temperature without evidence. Distinguish sensor identity/units/quality. Missing/stale is not zero. No NPU dependency.

FUNCTION sample_due(now):
    FOR each provider:
        IF due AND no outstanding query: start bounded asynchronous query
        IF deadline expired: mark TIMEOUT, do not spawn another blocked query
    validate identity, generation, finite units and timestamps
    mark critical readings stale after 3 s; slower optional readings after max(3 s, 3*interval)
    update bounded snapshot and sample coverage
    never block guard on provider, network, DCS or disk

## 3. Preflight and policy

FUNCTION preflight():
    verify locally trusted profile, model/limit applicability and monotonic clock
    verify guard and receiver permissions
    require ten consecutive fresh 1-second CPU/RAM/commit/power samples and verified stable AC
    require sufficient physical RAM, commit and disk headroom
    IF verified CPU temperature unavailable OR AC not confirmed: STARTUP_HOLD
    IF active protect/stop threshold or required metric invalid: STARTUP_HOLD
    ELSE allow launch under NORMAL or LIMITED
    show precise unavailable sensor and reason in launcher/Commander

No unattended full laptop test without required CPU thermal coverage. Optional sensors can be unavailable and are shown explicitly. Diagnostic-only supervised runs require explicit owner approval and separate design gate; never claim protection coverage exists when it does not. Resume from sleep invalidates prior samples/leases; require revalidation. Guard samples use real monotonic time, not DCS model time.

Initial conservative tuning, not measured hardware limits:
| Metric | LIMITED | PROTECT | STOP_LATCHED |
|---|---|---|---|
| CPU, verified 100 C Tjmax sensor | >=85 C for 10 s | >=90 C for 5 s | >=95 C once |
| Available physical RAM | <4 GiB for 5 s | <2 GiB for 3 s | <1 GiB once |
| Available commit headroom | <4 GiB for 5 s | <2 GiB for 3 s | <1 GiB once |
| Free campaign/log volume | <10 GiB | <5 GiB | <2 GiB |
| CPU usage | >=90% for 15 s, optional-work reduction only | never on use alone | never on use alone |
| Battery / AC | AC online but verified sustained net discharge: limited | AC absent/unknown: revoke normal work immediately | confirmed unplug during live session: controlled stop; critical charge/OS critical: urgent stop |
| Required CPU/RAM/commit sensor stale | — | >3 s | >=15 s since last valid sample |
| New WHEA event | corrected fault, alert | >=3 corrected faults in 60 s | reported uncorrected/fatal |

For other thermal sensors, only use verified component-specific OEM thresholds; unknown limit => monitor-only with coverage warning. If lower CPU operating max L is established for exact device/sensor, clamp thresholds to at most L-15/L-10/L-5, validate ordering. Thermal dwell = continuous valid samples <=2 s apart, gaps reset dwell and trigger freshness check. Instant critical readings bypass dwell. CPU/GPU high utilisation itself is not damage. Fan zero at idle is not necessarily a fault. WHEA events deduplicate by boot and record ID; do not count historical events as new. Disk thresholds protect save integrity, not heat.

FUNCTION evaluate():
    IF stop_latched: return STOP_LATCHED
    desired = maximum severity of active rules
    IF desired exceeds current: enter desired
    ELSE IF recovery eligible continuously 60 s: step down one level
    publish current reasons, coverage and state
    intersect thermal/resource permissions with independent AC-power gate
    renew permissions for exact session and receiver challenge

Recovery: CPU <80 C or lower model-specific recovery limit; RAM and commit >=5 GiB; disk >=12 GiB; no new WHEA for 60 s; AC confirmed stable for 30 s and no unresolved battery stop; required readings fresh. CPU-load-only warning clears <75% for 60 s. Missing optional metrics do not block recovery from unrelated trigger. STOP_LATCHED persists until explicit owner acknowledgement, resolved cause and new preflight. No auto relaunch.

## 4. Safety control and graceful stopping

Receiver issues a new challenge every 1 s, using its own monotonic clock. A response is valid for at most 3 s from challenge issue, not receipt; see section 10. No replay or cross-clock timestamp comparison. Challenge/lease session/guard instance bound. New guard instance requires revalidation and new challenge; on expiry receivers fail closed for NORMAL/OPTIONAL. Native final invocation gate checks fresh lease before each new operation; authority cannot override it. In-flight native calls may return later; never abort native thread. Essential readback remains allowed within bounded resources. If guard dies, supervisor independently watches child and begins graceful stop after lease expiry plus 12 s without recovery; no engine-only restart clears a thermal stop.

NORMAL: verified stable AC, normal workload, optional only within measured headroom. Battery mode never permits NORMAL or OPTIONAL campaign workload.
LIMITED: pause bulk/export/benchmarks, reduce nonessential polling, reduce external planner worker concurrency (proposed laptop max normal 2 planning threads, limited 1; benchmark before final).
PROTECT: stop normal/optional admissions; allow essential receipts; request supported DCS pause or graceful stop if severe persists 10 s; if no confirmed reduction, escalate to stop.
STOP_LATCHED: revoke new work immediately, alert owner, request controlled stop of owned mission and engine; checkpoint only if safe, bounded and confirmed; never wait indefinitely for save while hot.

OVERVIEW stop_owned_session(reason) — normative state machine in section 11:
    latch stop reason durably when possible; disable relaunch
    notify supervisor, authority, adapter, Commander
    cancel optional jobs immediately
    stop new mutations; preserve already invoked receipts
    request verified checkpoint if resources/time allow
    request supported graceful mission/application close
    IF critical thermal or hardware stop: request close immediately; do not wait for checkpoint
    IF owned DCS still running after 5 s for critical stop or 15 s for other stop:
        IF pre-authorised emergency termination AND retained handle still matches launched process:
            terminate only that owned process; mark save uncertain
        ELSE alert owner to close DCS manually; do not terminate unrelated process
    stop owned engine/optional helpers; retain guard until owned workloads exit
    never shut down/reboot laptop automatically

Emergency termination opt-in during Stasi preflight, clearly explained; normal laptop test requires owner-supervised stop path if not authorised. Retained process handle protects against PID reuse; do not attach termination rights to an independently launched DCS. No generic kill-by-name, no thread suspension, no uncontrolled process priority or hard memory caps that crash DCS. No blanket claim that pausing DCS reduces GPU/CPU enough; verify temperature trend and process exit. Unresponsive Windows/hardware can prevent intervention. Firmware remains primary.

## 5. Commander and logs

Built-in host-only System page and compact status strip: CPU/GPU temp/load, available RAM/commit, DCS and engine memory/CPU, battery/AC, disk, callback overruns, native queue and simulation speed, guard heartbeat and sensor freshness, current safety state and explicit reasons. Trends 15 min, peak this run, timestamped events, export diagnostic bundle locally. No live values fabricated. UI unavailable => launcher tray/console warning. Owner can request controlled stop; never acknowledge a stop through an ordinary player command.

Provisional overhead goals: guard private memory <=64 MiB excluding optional helper, <=1% total CPU averaged over 60 s idle/normal polling; measure helper separately. Bounded in-memory ring: 900 one-second frames <=4096 bytes each = 3,686,400 bytes. Log rotation 4 x 8 MiB = 32 MiB disk limit for guard logs, separate from campaign saves. Disk full or logger stalled: drop only replaceable samples, retain explicit gaps and latest safety reason in memory; safety decisions continue. No auto-delete campaign files. No synchronous logs on simulation callbacks.

## 6. Reference fixtures (not executed)

| ID | Scenario | Expected |
|---|---|---|
| G01 | missing CPU temp at startup | hold; no unattended launch |
| G02 | valid CPU 86 C for 10 s | LIMITED; optional jobs paused |
| G03 | valid 91 C for 5 s | PROTECT; no new load |
| G04 | fresh 95 C | STOP_LATCHED immediately, close requested |
| G05 | CPU 100% at 70 C | optional reduction only, no thermal stop |
| G06 | RAM 0.8 GiB available | stop latched, no new native work |
| G07 | RAM high but commit <1 GiB | stop latched |
| G08 | GPU shared memory 4 GiB | not added twice to OS total |
| G09 | GPU temperature unsupported | unknown displayed, no invented limit |
| G10 | last CPU reading 4 s old | PROTECT |
| G11 | last CPU reading 15 s old | STOP_LATCHED |
| G12 | guard exits | lease expires; normal/optional denied, supervisor initiates stop |
| G13 | delayed/replayed lease response | rejected |
| G14 | engine replaced while hot | guard state and lease restrictions unchanged |
| G15 | DCS hangs during invocation | guard still samples; outstanding request uncertain |
| G16 | user independently runs unrelated DCS | not eligible for termination |
| G17 | PID reused | retained handle cannot target replacement |
| G18 | critical heat + slow checkpoint | close requested without waiting for save |
| G19 | recovery 30 s | no downgrade |
| G20 | recovery 60 s | one-level downgrade only |
| G21 | cooled after stop | no auto restart; owner acknowledgement/preflight |
| G22 | disk logger failure | bounded memory, safety evaluation continues |
| G23 | suspend/resume | old samples/leases invalid; revalidate |
| G24 | host with lower verified OEM max | thresholds lowered |
| G25 | stale WHEA historical event | no new fault count |
| G26 | native permission lost just after call begins | allow call return; preserve uncertainty |
| G27 | guard UI closed | guard continues; launcher warning fallback |
| G28 | no emergency termination permission | request graceful close, alert owner, no forced kill |

Validation order: synthetic sensor and clock fixtures; simulated hung provider/guard/engine, PID reuse and storage failure; measure guard overhead; actual laptop sensor identity and idle readings; controlled ordinary DCS workload with owner supervising; no deliberate overheating, resource exhaustion or bypass of OEM safeguards. Native pause/close and sensor availability remain unverified. No implementation until pseudocode gate. Sources: https://www.amd.com/en/products/processors/laptop/ryzen/ai-300-series/amd-ryzen-ai-7-350.html ; https://learn.microsoft.com/en-us/windows/win32/memory/memory-performance-information ; https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_4/nf-dxgi1_4-idxgiadapter3-queryvideomemoryinfo ; https://github.com/LibreHardwareMonitor/LibreHardwareMonitor . Review 15 December 2026.


## 7. Revision 2 — strict integrated battery policy

Owner direction: restrict Stasi massively whenever the laptop is not plugged in. Selected default: AC-only live simulation, bounded safe stop on unplug, optional read-only idle Commander on battery. No reduced active DCS mode, even for 100% battery. This is a conservative design decision, not a measured laptop power budget. No changes to system power plan, charge limits, BIOS, voltages, fans, battery firmware, or unrelated applications. Charge threshold/conservation mode belongs to OEM software; not under Stasi control.

TYPE PowerSource = AC_CONFIRMED | BATTERY | SHORT_TERM_DC | UNKNOWN
TYPE PowerGate = STARTUP_BLOCK | AC_STABILISING | AC_READY | BATTERY_DRAIN_STOP | POWER_UNKNOWN_HOLD | BATTERY_IDLE
TYPE PowerRecord = (source, charge_percent?, charging?, battery_present?, saver?, net_battery_watts?, quality, observed_monotonic_ms, generation)
TYPE BatteryStop = (latched, first_unplug_ms, reason, checkpoint_attempted, close_requested, owner_acknowledged)

Windows GetSystemPowerStatus ACLineStatus: 0 offline, 1 online, 255 unknown. BatteryLifePercent 255 means unknown, not 255% or full. BatteryFlag 255 means unknown, do not bit-test as a valid flag. AC power notification GUID_ACDC_POWER_SOURCE includes AC, DC and short-term DC; short-term DC is not confirmed mains. Use RegisterPowerSettingNotification / supported window or service notification path; treat notifications as immediate invalidation/hints and confirm status via fresh OS read. Poll at 1 s while active even if notifications fail; target detection <=1 s plus OS/scheduling delay, not hard guarantee. Positive unplug/DC notice closes gate before poll. Conflicting notification/query, failed call or stale power sample >3 s => UNKNOWN. Resume/sleep, provider restart or clock fault invalidates AC proof and all prior permits. Desktop without battery still requires confirmed AC for normal operation; no-battery flag must not be treated as AC proof by itself.

FUNCTION on_power_change_hint(hint):
    IF hint is DC, short-term DC, unknown, or contradictory:
        revoke NORMAL and OPTIONAL immediately
        invalidate previous AC-stability interval
    schedule immediate bounded power query
    do not perform native calls inside OS notification callback

FUNCTION update_power(now, sample):
    validate generation, units, quality and freshness
    IF sample invalid, stale or conflicting:
        close AC gate; record POWER_UNKNOWN_HOLD
        IF live session:
            request controlled stop after 3 s continuous uncertainty
        RETURN
    IF sample.source != AC_CONFIRMED:
        close AC gate
        invalidate AC stability
        IF live session AND no BatteryStop:
            latch battery stop once
            begin bounded checkpoint/close sequence
        ELSE IF no live session: BATTERY_IDLE
        RETURN
    IF new confirmed AC interval:
        begin stability timer
    IF continuously valid AC for >=30 s AND preflight passes:
        IF no stop latch OR explicit owner restart after stop completed:
            AC_READY
        ELSE:
            keep stop latched
    ELSE:
        AC_STABILISING
    no automatic restart

Normal startup requires stable AC for 30 s (including at least ten valid one-second preflight samples). Read-only idle mode may start on battery; it must not launch DCS, start campaign worker, advance campaign clocks, generate plans, mutate saved state, run exports, build caches, or host a live campaign. Close dormant engine rather than spin on a paused queue. Existing native DCS independently started by user cannot be killed; show explicit manual stop warning and refuse attachment/workload. No bypass via Commander, engine replacement, stale permit or old config. User can close Stasi entirely at any time.

OVERVIEW begin_battery_stop(now) — normative state machine in section 11:
    latch stop before any checkpoint request
    suspend all new simulation/planning and optional work
    stop external engine proposals; cancel background jobs
    preserve native critical event capture and in-flight readback
    issue supported graceful stop request sequence
    IF valid noncritical host state AND charge known >30% AND disk/save safe:
        request one bounded checkpoint, max wait 10 s from first unplug
        do not pause model before required checkpoint if that prevents it
        close DCS as soon as checkpoint confirmed or deadline reached
    ELSE:
        request DCS close immediately; no save wait
    IF OS critical OR charge <=10% OR critical thermal/hardware stop:
        apply urgent stop policy; no checkpoint delay
    IF charge <=30% OR unknown charge OR power status unreliable:
        no checkpoint wait; close immediately
    after close request, allow up to 15 s for graceful exit (5 s urgent)
    IF owned process remains AND owner pre-authorised emergency termination:
        use retained verified process handle only; mark save uncertain
    ELSE if still running:
        persistent visible warning; manual close required
    when workloads exited: BATTERY_IDLE, retain stop latch

Unplug latch is not cleared by immediate reconnection, so power flapping cannot thrash launch/stop or enable work halfway through a save. Once shutdown starts, finish it. Owner must explicitly relaunch or resume from verified checkpoint after stable AC and preflight; never automatically restart DCS on charger insertion. Campaign progression ends when native session stops; no offline catch-up. If no final checkpoint was verified, report last verified save time and unresolved operations. Existing emergency stop takes priority if conditions worsen during battery drain stop.

## 8. Battery idle and charging awareness

Battery idle: no campaign engine or simulator; retain lightweight launcher/guard and cached Commander only if owner leaves them open. Suspend chart animation, automatic log refresh, browser polling, all benchmarks, map generation, model/terrain exports, live native polling, discovery jobs, and all periodic work other than safety/AC detection and requested cached views. Guard power poll 5 s and notification-driven; active stop still 1 s. EcoQoS on Stasi-owned idle helpers where Windows supports it (SetProcessInformation ProcessPowerThrottling, verify result, no promise of watt cap). Never modify global Windows power plan or DCS thread affinity; no hard DCS CPU throttle claimed. Idle target <=0.5% total CPU averaged 60 s and <=64 MiB guard private bytes, no constant wakeups or periodic save writes. Browser/OS overhead separate. If unable to meet target, close optional UI/helpers and report. At <=20% or OS low-battery indication, close optional cached UI/server and retain only minimal launcher/guard until owner exits; at <=10% or OS critical, flush bounded safety log if possible and exit Stasi-owned idle components. No automatic laptop shutdown.

Read-only battery metrics if reliably available: charge %, charging/discharging, charge/discharge rate W, design/full-charge capacity Wh, health estimate full/design, temperature, cycle count and runtime estimate. Unknown stays unknown; use Windows estimate only when valid, no fabricated wattage/health. Never combine inconsistent battery sensor units or imply precise cell health. Do not treat 'not charging' as failure when OEM charge limit reached. If verified net discharge while AC reported (candidate >=5 W discharge for >=30 s, sample gaps <=2 s), enter LIMITED, stop optional work; if continues >=60 s total or charge falls >=2 percentage points in 5 min with corroborating valid discharge, controlled stop due insufficient adapter power. Thresholds provisional and must be verified against actual provider sign/units. Unknown net-rate sensor does not imply discharge; show coverage warning. Battery temperature safety threshold only verified OEM/component limit; no guessed generic battery max. No need to disable built-in protection or force charge cycling.

## 9. Battery fixtures (not executed)

| ID | Scenario | Expected |
|---|---|---|
| G29 | unplugged at 100% on startup | no DCS/engine launch; battery idle only |
| G30 | active AC, fresh DC notification | normal/optional permission revoked before query; confirm and stop |
| G31 | no notification, poll observes DC | revoke and stop; no wait for low charge |
| G32 | ACLineStatus=255 | UNKNOWN, not AC; hold then stop if live and persists 3 s |
| G33 | short-term DC/UPS | not AC ready |
| G34 | battery percent=255/unknown during unplug | skip checkpoint wait; request close |
| G35 | unplug at 75%, checkpoint verified after 4 s | close immediately after receipt; <=10 s checkpoint budget |
| G36 | unplug at 25% | immediate close request, no checkpoint wait |
| G37 | checkpoint cannot finish within 10 s | close; retain last verified save, unresolved receipt status |
| G38 | unplug and replug during shutdown | finish stop; no relaunch |
| G39 | 29 s stable AC | startup remains held |
| G40 | 30 s stable AC and preflight valid after manual restart | eligible to launch |
| G41 | engine restart while on battery | no normal permission, no new DCS launch |
| G42 | AC but OEM charge cap, no verified discharge | no discharge fault |
| G43 | verified 6 W discharge 30 s while AC | LIMITED; optional work off |
| G44 | discharge continues 60 s total while AC | controlled stop |
| G45 | missing discharge sensor | unavailable coverage; no invented watts |
| G46 | battery idle at 20% | optional cached UI/server stop |
| G47 | battery idle at 10% | owned idle components exit; no OS shutdown |
| G48 | OS sleep/resume during AC proof | invalidate proof/leases; revalidate |
| G49 | unplug during already granted native call | call may complete; no subsequent normal grant |
| G50 | stale AC permit replay after unplug | reject by generation/challenge/freshness |
| G51 | owner-launched unrelated DCS | no termination; visible manual stop warning |
| G52 | EcoQoS unsupported | idle still disables work, report unsupported, no system-wide power changes |

Sources for OS contracts: https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-system_power_status ; https://learn.microsoft.com/en-us/windows/win32/power/power-setting-guids ; https://learn.microsoft.com/en-us/windows/win32/procthread/quality-of-service ; https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-setprocessinformation . Reviewed 15 December 2026. G01–G52 are specifications only. Native graceful close, AC notification latency, sensor sign/units and idle resource use require validation. Never test by deliberately draining or overheating laptop.


## 10. Revision 3 — permissions and independent power consistency

Paper audit against N02A revision 5. Corrected ambiguity in permission renewal, shutdown ownership, AC launch race, repeated triggers, sensor dwell and partial startup. No threshold relaxation. The power gate is independent from thermal state and cannot be overridden by Commander/engine/authority. No live hardware tests.

TYPE GuardPermission = (GuardInstance, SessionOrLaunchId, ReceiverId, Challenge, Sequence, PowerGeneration, SafetyRevision, AllowedClasses)
TYPE PermitCache = (ExpectedGuard, CurrentSessionOrLaunch, ReceiverId, ChallengeIssuedAt, ChallengeId, HighestSequence, MinPowerGeneration, MinSafetyRevision, Expiry, AllowedClasses)

Each receiver owns one challenge at a time; renew every 1 s. A renewal may be pending while previous permission still valid. Previous permission expires at its original deadline. Each challenge accepts at most one response, and only from authenticated current guard instance. New challenge cannot itself extend previous permit. Receiver locally rejects replies past challenge issue + 3 s, even if newly delivered. Restrictive notification for exact guard/session invalidates cached permission and raises minimum generation/revision; older delayed permissive response cannot restore work. Use receiver monotonic clock only for permit expiry, not remote timestamps. Incomplete, invalid, lost or out-of-order response fails closed for normal/optional work on expiry, not indefinitely refreshed. Guard only issues NORMAL/OPTIONAL when AC_READY, safety permits, stop not latched and launch/session token valid.

On guard restart, supervisor fences old guard identity and all permissions before a new guard can issue permits; new process requires preflight and stable AC again. No fresh campaign launch or continued normal work automatically when old stop state is uncertain. Existing owned simulation on unknown guard status enters stop workflow. Guard and supervisor mutually heartbeat every 1 s; supervisor independent stop trigger if guard heartbeat/lease absent for 3 s (earlier conservative value, supersedes previous expiry + 12 s grace). Guard has retained ownership proof/authorisation via supervisor for emergency close if supervisor unavailable; otherwise visible manual stop required. Both may request same idempotent stop, only elected stop coordinator executes close/termination; if coordinator lost, replacement may act only after proving ownership and restoring earliest deadline or using immediate close without new checkpoint. No OS shutdown or unrelated process termination.

Launch sequence:
    verify no existing stop or launch in progress
    require stable AC >=30 s, preflight ten fresh samples, sufficient resources
    allocate unique LaunchId and permission receivers
    obtain current guard launch permission
    supervisor rechecks current permission immediately before process creation
    retain process handle, creation identity and session ownership before attach
    if revocation arrives during creation, close newly created owned process
    bootstrap adapter with exact session identity, new guard challenge
    allow restore-only capability after fresh session permit
    normal campaign after existing startup gate verifies READY

No atomicity promise between power change and OS process creation. Launch cannot be made safe by stale preflight alone. No auto retry after failed launch/power interruption. Power notification received with DC/contradiction invalidates prior AC interval; only fresh consistent observations can restart 30-second stability timer. If readings gap >2 s, reset consecutive AC interval and thermal dwell; critical freshness rules still apply. Unknown power for 3 continuous seconds triggers stop even when CPU and RAM are healthy. Confirmed unplug while live immediately latches stop. If replug before confirmation but actual source unknown, hold new work until stable AC; if stop latched, no cancellation.

## 11. One stop state machine with absolute deadlines

TYPE StopPhase = NONE | LATCHED | CHECKPOINT_WAIT | CLOSE_REQUESTED | TERMINATION_REQUESTED | EXIT_OBSERVED | MANUAL_STOP_REQUIRED | FINALIZED
TYPE StopRecord = (StopId, SessionOrLaunchId, FirstTriggerMonotonic, Causes, MaxSeverity, CheckpointRequested, CheckpointDeadline?, CloseRequestedAt?, ExitDeadline?, TerminationAttemptedAt?, OwnedProcessIdentity, LastVerifiedCheckpoint, SaveOutcome)
TYPE SaveOutcome = VERIFIED_NEW | LAST_VERIFIED_ONLY | UNKNOWN

Every stop cause uses same record per session/launch. Record latches before sending any side effect. Monotonic time local to coordinator. Later causes union into record; may shorten but never extend deadlines. Lost clock/coordinator state means no new checkpoint delay, request close immediately; urgent case uses urgent exit bound. Critical thermal/hardware, OS critical charge or charge <=10% are urgent. Battery unplug, missing/unknown power, persistent resource pressure and lost guard are controlled unless urgency rises. Unknown charge, <=30% on unplug, unsafe disk/memory, invalid sensors or no proven checkpoint capability => no checkpoint wait. Emergency termination only with prior explicit owner opt-in and verified retained process handle; no fake success if not authorised or denied.

FUNCTION raise_stop(cause, now):
    if no StopRecord:
        create record with FirstTriggerMonotonic=now, phase=LATCHED
    record cause and maximum severity
    revoke normal/optional permits; stop proposals and optional jobs
    if urgent:
        cancel checkpoint wait
        request_close_once(now)
        ExitDeadline = min(existing or infinity, now + 5 s)
    else if first stop AND safe checkpoint conditions:
        request one checkpoint
        CheckpointDeadline = FirstTriggerMonotonic + 10 s
        phase = CHECKPOINT_WAIT
    else if phase == LATCHED OR checkpoint conditions become unsafe:
        request_close_once(now)
    no later notification resets FirstTriggerMonotonic or checkpoint deadline

FUNCTION request_close_once(now):
    if CloseRequestedAt absent:
        record now and phase=CLOSE_REQUESTED
        send supported graceful close outside simulator callback
        ExitDeadline = now + (5 s urgent else 15 s)
    else if urgency increased:
        ExitDeadline = min(ExitDeadline, now + 5 s)
    retry only idempotent close notification at bounded rate; never reset deadline

FUNCTION stop_tick(now):
    if owned DCS process exit confirmed by retained handle:
        record EXIT_OBSERVED
        request stop of remaining owned heavy workloads
        finalize evidence and safe cleanup without blocking
        phase=FINALIZED only when all owned heavy workloads exited
        retain stop latch and last verified checkpoint; no auto restart
    else if phase == CHECKPOINT_WAIT:
        if valid verified receipt for this checkpoint OR deadline reached OR unsafe:
            request_close_once(now)
    else if phase == CLOSE_REQUESTED AND now >= ExitDeadline:
        if pre-authorised AND process identity still valid AND termination permitted:
            record TerminationAttemptedAt=now and phase=TERMINATION_REQUESTED before attempt
            attempt once on retained owned process handle
            mark SaveOutcome=UNKNOWN unless new verified checkpoint already committed
            if attempt denied or failed:
                phase=MANUAL_STOP_REQUIRED; alert owner
        else:
            phase=MANUAL_STOP_REQUIRED; alert owner
    else if phase == TERMINATION_REQUESTED AND now >= TerminationAttemptedAt + 5 s:
        phase=MANUAL_STOP_REQUIRED; alert owner
    else if phase == MANUAL_STOP_REQUIRED:
        retain stop latch, monitor process exit and critical readings
        persistent warning; no repeated kill attempts or automatic relaunch

For safe unplug maximum planned checkpoint wait 10 s + graceful exit window 15 s = 25 s from trigger to escalation; urgency may shorten. This is a deadline for requesting/escalating, not a guarantee process exits. Actual OS/hardware can be unresponsive. No new checkpoint after deadline even if replugged. If checkpoint receipt missing, retain last verified save and mark pending operations for reconciliation. No claim of complete progress preservation. While waiting for save do not pause model if save requires it; only bounded essential work allowed. Do not suspend DCS threads. Stasi cannot force DCS GPU/CPU to idle while active; actual close/pause effectiveness measured locally.

## 12. Sensor and idle policy refinements

Threshold rules operate on fresh samples of known metric identity and correct units. Dwell counts actual uninterrupted elapsed monotonic time, not number of repeated cached values; a provider may not refresh timestamp without a fresh observation. A stale mandatory metric holds active normal/optional permissions, escalates according to existing 3/15 s freshness policy, never considered recovered by a cached response. If required power status unknown, follow stricter 3 s stop rule. No mixed use of unsigned battery sentinel values as real charge. Battery idle only when owned heavy processes have confirmed exit; if DCS remains, show MANUAL_STOP_REQUIRED rather than a false idle indicator. At low battery (<=20%) cached UI closes only after heavy process exit or remains minimal warning path if manual intervention needed. At critical battery idle exits minimal components; if an owned heavy process still running, keep supervisor monitoring until exit or owner explicitly closes it; no claim that closing monitoring protects hardware. No repeated polling of optional sensors during battery idle.

Safety status may be logged asynchronously, but stop decisions do not wait for log or save. Persist stop latch when possible; if disk full or process crash loses latch, any subsequent launch requires manual request and fresh preflight, not restart-on-failure. Owner restart acknowledgement does not override active fault. On AC recovery >=30 s and all required checks valid, clear stop only following explicit owner request after old workloads confirmed stopped. If unable to confirm process exit or ownership, refuse launch to avoid duplicate workload. Existing thermal/resource recovery dwell 60 s applies independently; both must pass. No normal mode on battery at any charge.

## 13. Additional fixtures (not executed)

| ID | Input | Expected |
|---|---|---|
| G53 | response received 2.9 s after challenge | at most 0.1 s remaining permission; no new 3 s window |
| G54 | response after challenge expiry | reject |
| G55 | old AC permit after newer DC revision | reject; normal/optional closed |
| G56 | repeated identical response | does not renew lease |
| G57 | guard dies while supervisor healthy | independent stop after 3 s absence, no wait for engine |
| G58 | guard restarts during active stop | old guard fenced; no automatic reset/normal work |
| G59 | unplug between preflight and process creation | final gate denies or newly owned process stopped |
| G60 | duplicate close request after 8 s checkpoint wait | original 10 s deadline unchanged |
| G61 | unplug checkpoint wait then 95 C critical reading | skip remaining wait, immediate close, urgent deadline |
| G62 | already closing, critical event arrives | deadline shortened, never extended |
| G63 | stop coordinator crashes with lost clock | no fresh save wait; immediate close under proven ownership |
| G64 | termination denied/unavailable | MANUAL_STOP_REQUIRED, no false stopped state |
| G65 | process remains 5 s after termination attempt | manual intervention warning, no infinite kill loop |
| G66 | replug at shutdown, AC stable while old DCS alive | no launch; complete old stop first |
| G67 | DCS exit confirmed but engine still running | not battery idle/finalized; stop remaining owned workload |
| G68 | one cached 90 C sample returned ten times | no manufactured dwell or freshness |
| G69 | AC sample gap >2 s during preflight | stability interval reset |
| G70 | critical battery while DCS unresponsive and kill not authorised | retain visible manual close warning; not false idle |
| G71 | log disk full during stop | stop still proceeds; no auto-restart |
| G72 | power gate normal but temperature sensor stale | independent thermal gate denies work |

Review status: G01–G72 are specifications only. Host safety now has one normative stop flow and explicit permission expiry. The termination-requested state prevents repeat kill attempts while awaiting exit. Actual Windows notification delivery, guard/provider lifetime, emergency termination authorisation, sensor support and DCS close behaviour remain local validation gates. All timing/threshold choices are provisional conservative design decisions; no production implementation. Never induce real overheating, battery exhaustion or unsafe hardware conditions to test.
