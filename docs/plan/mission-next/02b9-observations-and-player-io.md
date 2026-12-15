# N02B.9 · Observation projection and player interfaces

15 December 2026 · Local design · Source baseline b693eac8

N02A lists observations, menus, marks and messages separately from mission
settings. This closes the remaining interface gap before catalogue review.
No changes to faction behaviour or gameplay permissions.

## 1. Source and boundary

| Reference | Finding | Choice |
|---|---|---|
| src/mission/campaign/visibility.lua 1–41 | remembered facts and player export have different consumers | retain separate projections, never copy the host census into faction knowledge |
| rebuild/ground_manager.py and lua/intelligence_manager.lua 1–45, 62–110 | scheduled samples, 512-entry side store, expiry after 60 s and rotating non-player cursor | a full initial enumeration and a fixed first 16 players are not bounded fair coverage. Rotate both populations and expose omissions. |
| rebuild/lua/ground_construction.lua 513–559, 687–717, 837–941 | 90 s guides, 180 s drafts, coalition checks, consumed IDs, three removal passes and queue of eight | retain familiar command grammar. Move expensive work outside callbacks and bind cleanup to exact mark generation. |
| rebuild/player_menus.py and lua/supply_transport.lua 249–286 | exact removal of historical debug registrations, current group cargo actions | keep player cargo menu and host-only diagnostics distinct |
| rebuild/lua/foundation.lua 357–363, StasiDebugHook.lua 44–55 | site overlays and startup chat | both display existing state. A successful send cannot change it. |

## 2. Interface register

| Operation | Class and context | Required outcome |
|---|---|---|
| OBS.SAMPLE | OPTIONAL READY, mission | bounded source facts with coverage quality |
| OBS.PROJECT | host authority, approved recipient scope | independently filtered immutable view |
| UI.MARK_INPUT | NORMAL READY, mission event | authenticated scope and ordered typed intent or explicit refusal |
| UI.MARK_PUBLISH | OPTIONAL READY, mission | exact owned ID and generation or display unknown |
| UI.MARK_REMOVE | OPTIONAL READY, mission | verified removal of same generation or unresolved cleanup |
| UI.MENU_SYNC | NORMAL READY, mission | desired group menu revision, registration evidence or disabled action |
| UI.MESSAGE | OPTIONAL permitted lifecycle, hook or mission by profile | best-effort scoped notification only |

No native profile enabled by this document. Essential safety signalling
uses N02A control latches independently of optional UI. Host status can
remain visible from cached state without issuing native UI work on battery.
Critical events already belong to N02A. Optional sampling cannot replace
them or supply a physical grant.

## 3. Ordered observation

    observe_visit(job):
        require current source, role, audience revision and optional budget
        take next observer from pinned bounded membership cursor
        require bounded native getter and room for its worst approved result
        copy validated supported fields with explicit per-field validity
        mark errors, overflow, stale generation and omitted rows as incomplete
        publish only immutable source-stamped facts, release native handles

    project(fact, recipient):
        require same session and authorised audience at publication and delivery
        derive allowed fields from source provenance and current policy
        omit unauthorised fields including IDs and counts revealing hidden rows
        retain quality, age and observation order for fields actually supplied
        reject superseded generation and never fill gaps from unrestricted census

Use stable observer identity plus binding generation. A bare numeric ID is
insufficient on reuse. Separate timestamps for independent facts. A newer
failure cannot refresh older knowledge. Expiry means unknown, not destroyed.
A failed read and a verified empty result remain distinct. A complete page
does not prove complete theatre coverage. Drop optional work first under
pressure, report omitted count only to authorised diagnostics. Retain
independent cursors across visits, rebuild on membership change and never
assume list materialisation is free. Keep source 10 s refresh, 60 s expiry
and up to 16 entries per population as provisional comparison parameters.
Charge one bounded step per observation under N02A. Do not do 32 native
calls in a single callback. Preserve the 512-row source limit as a tested
profile candidate. Full tables must expose incomplete status.

## 4. Marker identity and one-command semantics

    MarkKey = (session, producer generation, native ID, creation generation)
    Edit = (MarkKey, revision, actor proof, audience, position, digest)
    Draft = (draft ID, creator scope, source revision, configuration,
             expiry, settings mark generations, confirmation receipt)

    capture(event):
        reserve ordered source stamp before copying bounded event
        ignore verified scripted creation echoes
        reject oversized, malformed or unauthorised command without execution
        on lost event latch affected scope and prevent stale processing
        queue immutable edit, never enumerate all groups or mutate world here

    evaluate(edit):
        validate session, current mark generation, latest edit and actor proof
        if duplicate accepted command: replay only its scoped result
        require current READY, player role and relevant manager permissions
        parse complete allowlisted command, reject unknown or duplicate fields
        resolve stable referenced entities and catalogue revision
        if draft edit: require matching draft owner, revision and unexpired ID
        if review: update draft only, return preview
        if confirm: freeze exact parameters and compare draft revision
        commit one intent identity and enqueue at owner, or reject explicitly
        publish outcome independently of marker cleanup

Blue visibility is an audience hint. Require verified Blue player authority
for gameplay changes. If a callback cannot establish that identity, disable
that mutation profile and preserve authorised alternatives. Never grant
host control from a coalition mark. Preserve plan, build, deploy, recover,
capture and help entry points through typed owner requests. No command
text evaluation. A stale edit, session change or wrong draft owner cannot
modify an accepted intent. A confirm through an editable settings mark and
a fallback build command share one draft confirmation key. Revision changes
before acceptance invalidate the earlier preview. Later edits cannot rewrite
dispatched work.

    cleanup(mark, disposition):
        require exact consumed generation and matching ownership evidence
        if mark replaced, edited by another owner or identity uncertain: abstain
        schedule one authorised removal after the creation callback
        inspect current supported panel evidence before declaring absence
        on unknown result keep diagnostic, never rerun gameplay intent

Consume recognised authorised single-use commands on acceptance or explicit
rejection per source. Keep valid review drafts editable. Never remove unrelated
marks. A repeated native removal needs proven non-effect and fresh ownership,
not a blind retry count. Retire guides, labels and draft marks through one
owned-ID registry. Reserve every primitive ID before publishing a composite.
Source 780000 and 790000 ranges are hints, not evidence of ownership. Partial
publication leaves tracked IDs for cleanup. Reuse requires confirmed release.
If edit generations or remove-time exclusion cannot be proven, leave the
mark for manual cleanup instead of risking somebody else's marker.

## 5. Menus, messages and limits

    sync_menu(binding):
        compare desired group generation, role, aircraft and catalogue revision
        retain current exact registration if unchanged
        revoke old callback token before scheduling removal
        install only supported entries with fresh token and group proof
        on partial failure invalidate affected actions and record exact paths

The native path stays local. A callback must pass N02B.6 and N02B.7 again.
If cleanup is uncertain, do not stack duplicate menus. Never permit Commander
debug through an unused player menu token. Target chat by current connection,
group output by current group generation and coalition output only for
intentionally shared facts. Queue pressure may coalesce equivalent notices.
Omitting a notification cannot change READY or suppress a durable receipt.

Proposed maximum critical input is 512 B including 128 B source and identity,
64 B position and scope, 256 B UTF-8 and 64 B metadata. Refuse oversize,
invalid UTF-8 and embedded controls instead of truncation. Map long internal
IDs through pinned references. Keep at most eight pending construction
commands in this source-compatible profile. Queue saturation returns busy
before spending. Limit guide IDs to 12 in the legacy guide profile including
both text and circle. Reserve the pair together. A proposed 128 B replaceable
fact fits one 256 B telemetry slot. No event-ring substitution. Exact text
grammar, arena layout and menu path caps require N03/N08 evidence.

| IDs | Cases | Expected result |
|---|---|---|
| IO01–03 | reused observer ID, full table, source unavailable | no inherited facts, incomplete coverage, unknown |
| IO04–06 | audience changed, hidden row, stale page | drop old delivery, no count leak, reject stale projection |
| IO07–09 | scripted add, later authorised edit, duplicate confirmation | ignore echo, validate actor, one intent |
| IO10–12 | reversed edits, reused ID, cleanup result unknown | reject superseded edit, preserve replacement, no repeated spend |
| IO13–15 | forged coalition hint, expired draft, ninth queued request | deny, reject, busy |
| IO16–18 | partial guide, old menu token, failed chat | track created IDs, refuse action, preserve state |
| IO19–21 | 257-byte text, callback gap, revoked power | no truncation, hold relevant scope, no new native UI |
| IO22–24 | two confirmation paths, missing recipient, unsupported getter bound | one decision, suppress message, disable affected sampling |

Trace A. A draft is confirmed through the editable marker. A fallback
command arrives before the success notice. Both resolve the same receipt.
The original mark ID has since been reused. Cleanup abstains.

Trace B. An observation batch is ready when audience permission changes.
The old view is withdrawn. A new projection uses only eligible facts, even
if the host holds a richer copy. No cross-audience cached counts survive.

Offline cursor arithmetic covered fixed lists of 1–513 entries in batches
of up to 16. A seven-Boolean input filter checked 128 combinations of
script echo, scope, generation, validity, permission, readiness and duplicate
status. Exactly one combination submitted new work. Replay in the model
means lookup only, subject to current disclosure checks. No native UI run.

Local interface design complete. IO01–24 and both traces are specifications.
N03 must bind event order and projection audience, N04 exact hook capability,
N05 durable decisions, N08 actor policy and presentation, N10 native tests.
