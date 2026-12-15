# N02B.8 · Mission settings, clocks and archive acceptance

15 December 2026 · Local design · Source baseline 01abcc22

## 1. Authority and existing behaviour

The host stages settings for a specific campaign and next launch. The
builder owns prepared files. The running mission owns physical time and
weather observations. The campaign authority owns elapsed progression.
Commander exposes requested, prepared and observed values separately.
Only the host can change a setting. Read-only clients see no edit action.

| Source | Finding and choice |
|---|---|
| rebuild/world04.py 23–39, 110–155 | Preserve date when setting time of day. Retain weather vector and forced numeric replacement checks. Track revision independently from save identity. |
| Same 202–233, 255–281, 299–341 | Keep alternate A/B archives, zip verification and atomic publication. Bind acceptance to the actual prepared copy and the exact settings revision. |
| rebuild/visibility07.py, launch03.py 149–150, lua/unit_labels.lua, docs/unit-labels.md | Preserve build-time F10 view and client category preset. Separate visible marker text from labels and client rendering proof. |
| src/mission/campaign/visibility.lua 1–41 | Historical faction memory and player export were separate. Neither a map setting nor labels authorise exposing private observations. |
| rebuild/lua/foundation.lua 363, 2968–2970, 3109–3129 | Site text is separate. Source checkpoint uses elapsed model seconds, 60-second save and 600-second income boundaries. Never derive these from adjusted daylight. |
| rebuild/StasiDebugHook.lua 119–175 | Preserve observer startup and nonblocking model-clock check. Gate mission use on current handshake, not elapsed wall time. |

Isolated source tests reproduced two hazards. With a stubbed host prepared
for A, accept_world accepted the same stamp tagged B. A newer pending
clock target present at acceptance was cleared while the older offset
was written. This demonstrates a missing comparison in that method,
not a reproduced live race. Separately a synthetic nested labels field
was changed while the expected direct forcedOptions field stayed absent.
A structural path check is needed even if there is just one regex match.

## 2. Operations and requested semantics

| Operation | Context and scope | Completion evidence |
|---|---|---|
| SETTINGS.STAGE | host authority, selected campaign, expected revision | durable new revision, pending next host only |
| SETTINGS.PREPARE | authorised host builder, inactive file | validated immutable manifest, sealed archive digest |
| SETTINGS.ACCEPT | startup authority, session challenge and exact build | one accepted settings receipt |
| SETTINGS.OBSERVE | native read, current session and source stamps | typed facts with validity and observation age |
| SETTINGS.PROGRESS | authority, ordered clock and pilot evidence | monotonic credited interval and due boundaries |

Archive compilation is normal host work, never a native callback. Native
observations start UNAVAILABLE pending build and context proof. No generic
live settings writer. The requested independent 6× daylight function
remains unsupported in the reviewed project. Do not multiply model time,
physics, recovery windows or income as a substitute. A client-rendered
preset is a prepared request, not evidence the client displayed it.

    SettingsKey = (campaign ID, save slot, selection generation, settings revision)
    BuildKey = (SettingsKey, checkpoint digest, template digest, runtime digest,
                effective options digest, build generation, archive slot)
    Acceptance = (BuildKey, sealed archive digest, launch ID, mission instance,
                  hook challenge, session, receipt ID)

Keep save slot distinct from the A/B filename. Separate embedded build
identity from external final archive digest to avoid self-reference. Use
full canonical digest for equality. A shortened display stamp alone is
insufficient. Bind startup to the actual launched file through verified
host evidence. An unverified manual copy remains unaccepted.

## 3. Stage and prepare

    stage(request):
        require host, current selection and exact expected settings revision
        reject unknown keys, duplicate keys, invalid values and unsupported mode
        persist pending revision and immutable payload atomically
        mark previously prepared revisions stale, leave live settings intact

    prepare(selection):
        pin settings, save, campaign, template, approved inputs and destination
        require normal power permit and proof destination is inactive
        compute effective time without changing campaign elapsed seconds
        validate weather and visibility inputs
        build private archive with embedded BuildKey and exact script identity
        require one mission, one expected runtime and one warehouses entry
        reject duplicate canonical archive paths and unexpected aliases
        verify controlled option paths and unchanged unrelated data
        reopen, check archive integrity and expected entry digests
        recheck selection, settings, power and inactive destination
        atomically replace only the inactive file, publish sealed manifest last

An abandoned file without a committed manifest is not eligible. Preserve
the prior known-good active archive. A stale build must not clear another
build's error or consume a new target. If both destinations are in use,
defer preparation. No live rewrite during compatible worker replacement.

    patch_options(document):
        locate exact table paths with a bounded non-executing parser
        require supported serialisation, unambiguous direct keys and value types
        insert missing controlled fields only in the intended parent
        preserve nested unrelated values, strings, comments and other settings
        reparse output and compare changed paths to the approved allowlist

Keep development view optview_all and campaign profile optview_allies as
explicit selections. Preserve the current forced labels mode 1 plus one
Config/View/Labels.lua. Source preset requests AIR and NAV within 5 km,
GND within 2.5 km, symbols out to 10 km and 5 km respectively. Do not
promise individual model names or an observed range. The historical
names_only parameter is not a reliable description of the packaged text.
Optional archive difficulty fields, when present, must agree with the
mission. Preserve the previous launch profile unless explicitly changed.

Weather uses the source thirteen-channel order. Validate finite scalar
types, exact length, source bounds and representable output before patch.
Temperature −80..80, QNH 600..900, visibility 0..200000, turbulence 0..200,
three wind pairs with speed 0..150 and direction 0..360, cloud base and
thickness 0..20000 and density 0..10. These are current project validation
bounds, not validated simulator capabilities. Reject ambiguous paths,
undersized vectors and silent truncation by zip-style pairing.

## 4. Acceptance and clocks

    accept(report):
        verify launch binding, session, challenge and exact BuildKey
        if same accepted receipt and same immutable evidence: replay only
        require matching full digest and reported A/B equals prepared A/B
        in one durable authority transaction:
            compare current selection, checkpoint, pending revision and target
            reject changed revision even if final target happens to be equal
            persist accepted effective offset, clear only that pending target
            record running file identity and acceptance receipt together
        allow startup to continue with remaining admission checks

A worker crash after commit replays the original receipt. A newer pending
request survives that replay. Reject wrong copy or stale report without
changing the active path or clock. Never advance READY solely from a
successful file write. N05 must supply atomic multi-record logic or an
equivalent journal. Reject a torn update until reconciled.

    effective_offset(savedSeconds, previousOffset, target):
        require checked integers, target absent or 0 <= target < 86400
        if absent: return previousOffset
        local = epoch + savedSeconds + previousOffset
        offset = previousOffset + target - seconds_since_midnight(local)
        require supported date, absolute offset <= 3155760000 and no overflow
        return offset

Use the source epoch 4 June 2020 at 11:10 and calendar arithmetic. A
pending target of zero means midnight. Distinguish absent, zero and false.
No live time jump. Store the launch date anchor and subsequent native
observations separately from credited campaign time. If native time advances
without pilots, never manufacture campaign progress or retroactive income.
N04/N05 must reconcile the next start from an approved calendar anchor.

    observe_interval(previous, current):
        require same mission generation and nondecreasing model samples
        reject duplicate interval ID, split at proven pause and pilot transitions
        credit only proven advancing segments with eligible pilots
        hold unknown spans for reconciliation, never extrapolate offline
        persist elapsed high-water mark and due obligations in one transaction
        coalesce save requests, retain each distinct income boundary exactly once

Use integer microseconds internally. Intervals are (previous,current].
Crossings for period P equal floor(current/P) minus floor(previous/P).
Represent overdue boundaries as a bounded cursor range for later authority
processing. Never perform an unbounded catch-up loop inside a native tick.
A replacement worker may process recorded segments once after continuity
proof. Heartbeats, expiry and the independent stop deadline use real
monotonic clocks. Campaign pause cannot disable observer startup or safety.

## 5. Bounds, faults and proof

Proposed typed settings request uses a 256 B header, eight 32 B digests,
thirteen 8 B weather fields and 152 B clock and flags = 768 B. A 512 B
observation with opaque references fits the ordinary evidence limit.
Never send archive bytes through the native bridge. Host-only preparation
requires independently measured workspace, disk and time limits, with
bounded input, cancellation points and no publication after stop. Only
cached read-only status remains available under battery restriction.

| IDs | Injection | Expected result |
|---|---|---|
| MS01–03 | target zero, target 86400, boolean target | midnight, reject, reject |
| MS04–06 | date rollover, offset overflow, malformed weather length | preserve intended date, reject, reject |
| MS07–09 | nested labels, duplicate forced table, quoted brace | preserve nested field, reject ambiguity, parse correctly |
| MS10–12 | wrong A/B, same clock with new revision, old receipt replay | refuse, refuse stale report, preserve new pending target |
| MS13–15 | active destination, crash before manifest, archive digest mismatch | no overwrite, reject orphan, block acceptance |
| MS16–18 | unsupported daylight, client rendering unknown, map profile change | no speed change, unverified status, next launch only |
| MS19–21 | no pilots, wall clock jumps, worker disconnect with missing span | no campaign progress, no bonus, hold gap |
| MS22–24 | 599 to 600 seconds, duplicate checkpoint, unplug during preparation | one income boundary, replay once, no publish |

Trace A. Save slot S has target midnight, build A revision 8. A new
target arrives at revision 9. A reports ready. The transaction rejects
revision 8 and preserves 9. Rebuild while respecting the actual in-use
file. A duplicate older receipt cannot consume 9.

Trace B. At 599 campaign seconds the last pilot exits. The model advances
120 s. No campaign boundary is crossed. One verified advancing second
after re-entry reaches 600. Both a save and one income boundary are due.
Repeated delivery of the interval does not add a second boundary.

Offline isolated source checks exercised all 86,400 targets at four
elapsed-time inputs with a negative offset (345,600 cases), five invalid
targets, and six flat option fixtures under repeated patching. The nested
and stale-copy counterexamples above remain regression requirements for
future implementation. No archive was hosted.

Local design complete. MS01–24 and the two traces require implementation
tests. N03 owns identity transport, N04 builder and startup acceptance,
N05 clock durability, N08 presentation, N09 economy and N10 native proof.
