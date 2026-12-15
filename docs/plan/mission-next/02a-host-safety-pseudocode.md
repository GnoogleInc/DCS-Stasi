# N02A-H — Built-in Stasi host protection (pseudocode revision 1)

15 December 2026. Owner intends laptop testing and wants system telemetry built into Stasi. One installation, one Start Stasi launcher, one Commander interface. No separate user-facing monitor required. The supervisor runs as an independent bundled process so a DCS/engine crash cannot kill its monitoring. This document is design only.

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
| Battery charge, AC status | GetSystemPowerStatus | 2 s |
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
    require ten consecutive fresh 1-second CPU/RAM/commit samples
    require sufficient physical RAM, commit and disk headroom
    IF verified CPU temperature unavailable: STARTUP_HOLD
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
| Battery | unplugged, limit optional work | <=20% for 5 s | <=10% or OS critical |
| Required CPU/RAM/commit sensor stale | — | >3 s | >=15 s since last valid sample |
| New WHEA event | corrected fault, alert | >=3 corrected faults in 60 s | reported uncorrected/fatal |

For other thermal sensors, only use verified component-specific OEM thresholds; unknown limit => monitor-only with coverage warning. If lower CPU operating max L is established for exact device/sensor, clamp thresholds to at most L-15/L-10/L-5, validate ordering. Thermal dwell = continuous valid samples <=2 s apart, gaps reset dwell and trigger freshness check. Instant critical readings bypass dwell. CPU/GPU high utilisation itself is not damage. Fan zero at idle is not necessarily a fault. WHEA events deduplicate by boot and record ID; do not count historical events as new. Disk thresholds protect save integrity, not heat.

FUNCTION evaluate():
    IF stop_latched: return STOP_LATCHED
    desired = maximum severity of active rules
    IF desired exceeds current: enter desired
    ELSE IF recovery eligible continuously 60 s: step down one level
    publish current reasons, coverage and state
    renew permissions for exact session and receiver challenge

Recovery: CPU <80 C or lower model-specific recovery limit; RAM and commit >=5 GiB; disk >=12 GiB; no new WHEA for 60 s; AC connected (or explicitly approved battery mode with charge >30%); required readings fresh. CPU-load-only warning clears <75% for 60 s. Missing optional metrics do not block recovery from unrelated trigger. STOP_LATCHED persists until explicit owner acknowledgement, resolved cause and new preflight. No auto relaunch.

## 4. Safety control and graceful stopping

Guard sends every 1 s. Receiver initiates a unique challenge, starts its own local monotonic 3 s expiry window, accepts only fresh matching response and strictly increasing sequence; no replay or cross-clock timestamp comparison. Challenge/lease session/guard instance bound. New guard instance requires revalidation and new challenge; on expiry receivers fail closed for NORMAL/OPTIONAL. Native final invocation gate checks fresh lease before each new operation; authority cannot override it. In-flight native calls may return later; never abort native thread. Essential readback remains allowed within bounded resources. If guard dies, supervisor independently watches child and begins graceful stop after lease expiry plus 12 s without recovery; no engine-only restart clears a thermal stop.

NORMAL: normal workload, optional only within measured headroom.
LIMITED: pause bulk/export/benchmarks, reduce nonessential polling, reduce external planner worker concurrency (proposed laptop max normal 2 planning threads, limited 1; benchmark before final).
PROTECT: stop normal/optional admissions; allow essential receipts; request supported DCS pause or graceful stop if severe persists 10 s; if no confirmed reduction, escalate to stop.
STOP_LATCHED: revoke new work immediately, alert owner, request controlled stop of owned mission and engine; checkpoint only if safe, bounded and confirmed; never wait indefinitely for save while hot.

FUNCTION stop_owned_session(reason):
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
