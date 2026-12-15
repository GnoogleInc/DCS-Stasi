# N02B.5 · Terrain and world observations

15 December 2026 · Revision 3 · Pseudocode only. Source baseline 485771e8.
Level 4 ceiling. This extends Fleet.placement and the N02B.2 field registry.
The reader has no create, retire, stock, admission or accounting rights.
A successful observation describes a particular request at a particular time.
Only the existing manager can decide whether to act on it.

## 1. Source audit

Traced source composition through rebuild/world04.py 189–197. ground06.py
loads ground_construction.lua and supply_transport.lua. site_scenery.py
precedes aircraft_manager.py and ground_manager.py. The latter rewrites
garrison checks in foundation.lua. All Lua references below are in rebuild/lua.
This is a source trace. Generated payload and complete caller census still pending.

| Source | Existing behaviour | Change required in the design |
|---|---|---|
| ground_manager.lua 40–84 | Checks runway rows and nonempty parking. Skips stands without positions. Filters by airbase origin before testing strips. Writes candidate height before finishing. | Validate all applicable rows, index physical extents, publish immutable results only on completion. |
| ground_construction.lua 93–146 | HQ checks its own field. Remote searches within 4 km. Foundation calls nine placement checks with extra land and height tests. | Include adjacent fields, retain role rules and check obstruction across the entire foundation. |
| site_scenery.lua 41–55 | Site radius plus 4,500 m field lookup, nine terrain samples and common clear. | Preserve diagonal factor 0.71 and site containment. Sparse samples cannot certify continuous terrain. |
| foundation.lua 419–434 | Sphere radius r+65, optional cargo/scenery categories, name exclusion, default radius 18, vertical test 32 and horizontal margin 4. | Require justified bounds, explicit coverage and exact exclusions. |
| aircraft_manager.lua 139–175 | Pending air departures and live unit searches have different volumes. Failed field reads can produce false. | Keep both predicates distinct. Missing geometry gives UNKNOWN. |
| foundation.lua 1367–1385 | Three tracks, up to 512 intervals, nominal 400 m. | Report actual spacing, sample count and missing ranges. Never label a sampled maximum as a continuous bound. |
| ground_construction.lua 624–665 | Surface, height and optional road lookup for movement. | Return separate road availability and terrain evidence. A missing road response establishes no surface fact. |

## 2. Typed observations

All operations are read-only. A fixed profile binds purpose, applicable layers,
coordinate frame, sample rule, tolerances, permitted exclusions and cost limits.
Callers cannot weaken a profile by dropping a category or passing a smaller radius.

| Operation | Input | Completed result |
|---|---|---|
| TERRAIN.POINTS | ordered finite horizontal points, required channels | per-index height in metres and/or surface code with validity bits |
| TERRAIN.PROFILE | footprint, role, fresh/restore authority, heading | sample verdict, extremes, failing index and rule |
| FIELD.INTERSECTIONS | bounded shape, purpose, registry revision | intersecting full CoverageKey values, layer mask and coverage proof including empty sets |
| WORLD.OVERLAP | bounded volume, object classes, exclusion proof | blocking witness or complete negative observation |
| PLACEMENT.CHECK | immutable layout plus owner and reservation revision | composite evidence for the requesting manager |
| TERRAIN.CORRIDOR | endpoints, half-width, spacing and range | indexed heights, actual spacing and sampled peak |
| WORLD.ROAD_POINT | network profile, point, allowed displacement | validated optional point, no result, unsupported or unknown |

Use world (x,y,z) with y vertical. Project to land (x,z) as {x=x,y=z}.
Never reuse world altitude as the second horizontal coordinate. Validate all
derived offsets, extents, units, finite arithmetic and map domain before dispatch.
The existing ±1,000,000 m centre guard alone cannot establish map coverage.
No substitution of zero for invalid heights. Negative finite elevations are valid
where the terrain profile permits them. Reject malformed requests before charging
native calls. Unsupported profiles remain disabled.

    QueryKey = session + mission instance + map/build revision + profile revision
             + requester generation + immutable request digest + job generation
    Evidence = QueryKey + observation sequence + model and monotonic intervals
             + required/completed masks + first failure + witness reference
             + field index epoch + field revision vector reference
             + occupancy epoch + reservation revision + continuity epoch

Pin referenced data before publication. Never treat a digest as proof of availability.
Use the existing authority fence for worker changes. A late response from the old
worker cannot grant permission. Preserve original evidence for pending receipts.
No native object handles leave the observation callback.

## 3. Ground sampling and geometry

    profile(plan):
        check role domain and restore entitlement from N02B.3
        if decorative: return decorative_profile(plan)
        choose HQ delta 3 m or remote delta 2 m
        for each required anchor:
            require surface 1, allow 4 only for authorised non-foundation restore
            compare four cardinal heights at 12 m to anchor using role delta
        for foundation:
            anchors = product([-55,0,55], [-55,0,55]) in source world axes
            require all nine land and within 2 m of centre
            require other living foundation centres at least 200 m away
            test complete pad envelope and each child with its own clearance
        return sampled result with exact profile, never continuous certification

    decorative_profile(plan):
        for each of the nine source points:
            require site containment, surface 1 and delta <= 2 m from centre
        return sampled result with exact profile, never continuous certification

Preserve source
role domains for each anchor. Deduplicate identical channel reads only within
the same valid terrain revision. Nine foundation anchors require 45 distinct
height points and nine surface reads before any extra model checks. The square
corners lie 77.782 m from centre. A 55 m disc misses them. Include actual
model overhang as well. Unknown model bounds preclude a clear verdict.

    fields(shape, purpose):
        pin complete registry epoch for area and purpose
        include source minimum neighbourhood and all intersecting expanded bounds
        require applicable field classes, aliases and layer inventories resolved
        for each candidate in stable field key order:
            pin the full CoverageKey from section 10.2
            transform horizontal displacement into validated strip axes
            test shape against each protected rectangle and stand disc
            record invalid rows as gaps, retain independently valid blockers
        recheck epoch including additions, removals and empty tiles
        return verdict and pinned coverage

For ground exclusion use half-length +150 m and half-width +150 m,
stand radius 100 m. For a disc of radius r compute local coordinates
u=dx*cos(a)+dz*sin(a), v=−dx*sin(a)+dz*cos(a), a=−course per source.
Distance squared to rectangle is max(abs(u)−L,0)² + max(abs(v)−W,0)².
Compare with r². For stands compare centre distance with 100+r.
Conservative contact blocks under this proposed profile, including equality
where legacy strict comparisons differ. Validate course conventions and rounding
before enabling. A conservative outer envelope hit can reject a candidate but
cannot establish an actual collision. Use separate aircraft on-field rules
(+25/+15 m and 50 m in source). Never infer runway occupation from a ground
setback. Unproved required taxiway coverage stays UNKNOWN.

## 4. Search completeness and contention

    overlap(request):
        require bounded enumeration profile for every required class
        derive enclosing search volume from complete overlap predicate
        for each required class:
            check budget, authority and continuity before entry
            invoke protected search with bounded visitor
            visitor(object):
                charge visit including duplicates and rejected objects
                on exhaustion mark TRUNCATED and request stop
                copy validated identity, bounds and pose while valid
                on missing evidence mark GAP, never silently skip
                skip only exact authorised generation and scope
                on definite conflict retain witness and request stop
            record termination cause and native completion evidence
        include pending claims, displays, moving occupancy and static reservations
        return reduce(all observations)

For a centre-based spherical query enclosing a cylinder with horizontal
limit H and vertical limit V use at least sqrt(H²+V²), rounded outward.
H includes object origin offset, maximum supported radius, candidate radius,
margin and any justified motion allowance. V also covers the applicable
vertical offsets. Require proof of native selection semantics and category
bounds. If unbounded, disable negative results for that profile.
Never assume a callback can interrupt the native engine.

    reduce(evidence):
        return interpret(evidence.query, evidence) from section 10.2
        // Preserve coverage and reasons even with a positive witness.

A name match cannot exclude a replacement object. Ignore one's own reservation
only with the exact claim token. Never hide the physical object behind that token.
A positive witness from failed enumeration needs independently valid identity
and geometry. Otherwise keep the failure only. BLOCKED grants no removal right.

    final_check(manager, claim):
        reserve existing scheduler and evidence capacity before work
        verify manager fence, AC permit, continuity and pinned static inputs
        obtain fresh dynamic coverage for entire proposed effect
        under existing ordered manager turn:
            compare claim, reservation and occupancy revisions again
            compare registry epoch and every full CoverageKey
            reject expired evidence on either clock or interrupted coverage
            require complete coverage, placement CLEAR and unchanged authority immediately before grant
            pass evidence into existing manager grant path once

A reservation serialises Stasi writers only. External movement can still occur.
No claim of atomicity with DCS. Require a proven coherence window or a single
bounded observation turn. Never stitch separate live sweeps into a negative
without that proof. After invocation retain the claim and follow N02B.1
verification even if geometry changes. Do not retry an uncertain effect.

## 5. Cost and interruption

    advance(job):
        if cancelled, stale, power revoked or deadline exceeded:
            stop new reads, release unpublished scratch, invalidate partial clear
            keep any references pinned by effects, report reason
        else if next bounded step cannot fit: yield with cursor and age
        else execute one charged step and record actual cost
        on overrun stop further work for this turn, flag profile for review

Use N02A shared provisional 1 ms and eight steps, no extra per-manager budget.
Charge indexing, conversion, each native call, each visitor and evidence work.
Even at one step per channel the 54 foundation reads take at least seven turns.
Only stable revision-backed inputs can span them. An indivisible search with
unproved visitor or native time bounds remains disabled for grants. Yielding
forever is not recovery. Expire queued work at its original deadline and
report the limiting category. Prioritise pending verification over previews.
On battery or unknown AC obey the independent supervisor stop path. No live
query from cached UI and no automatic restart.

For corridor length d > 0 request n=ceil(d/spacing) intervals. Use global
indices 0..n and three tracks. Split ranges without changing n. A zero-length
segment requests a centre point only unless the profile supplies an axis.
Enforce N02A 64 KiB bulk limit including metadata, backpressure and range
checks. Missing ranges, mismatched revisions or conflicting duplicates prevent
completion. If mandatory spacing cannot fit, decline or subdivide. Optional
coarse previews must expose actual spacing. Keep static cache design in N06.

## 6. Adverse fixtures and expected outcomes

Each numbered case is a specification. No live DCS execution.

| IDs | Cases in order | Expected result |
|---|---|---|
| TW01–03 | swapped altitude and z, nonfinite offset, out-of-domain corner | reject invalid frame or coordinates before dispatch, verify projection against asymmetric reference |
| TW04–06 | negative valid elevation, missing height, exception after centre | retain value, UNKNOWN, UNKNOWN without candidate mutation |
| TW07–09 | authorised restore on 4, new build on 4, foundation restore on 4 | surface pass only, reject, reject |
| TW10–12 | HQ delta 3, remote delta 2.01, pad corner delta 2.01 | pass height rule, reject, reject |
| TW13–15 | centre 4,100 m away with strip reaching candidate, malformed stand, empty incomplete registry | include strip, UNKNOWN, UNKNOWN |
| TW16–18 | tangent disc, rotated rectangle corner outside disc, missing taxi layer required | block, pass this predicate, UNKNOWN |
| TW19–21 | unavailable cargo category, silent callback truncation without proof, stale name exclusion | UNKNOWN, UNKNOWN, inspect replacement |
| TW22–24 | fresh blocker then unrelated gap, stale blocker, visitor limit without hit | BLOCKED with gap, STALE, UNKNOWN |
| TW25–27 | registry changes from empty, same geometry revalidated with new validity revision, competing claim | discard old clearance in all three |
| TW28–30 | moved object between slices without continuity, paused model with expired wall age, worker replacement | no grant from any prior clearance |
| TW31–33 | battery during sampling, restore AC, oversized indivisible search | stop, remain stopped, disable profile |
| TW34–36 | missing corridor range, conflicting duplicate, zero-length no axis | incomplete, invalidate job, centre only |
| TW37–39 | failed road query, invalid stand after grant, unknown radius | no inferred road, retain effect for review, no clearance |

### Walkthroughs

1. Two owners preview the same point at reservation revision 7. A claims
   first and publishes 8. B cannot commit against 7. Its fresh query sees
   the pending footprint before A's native object appears.
2. A field catalogue returns no matches at epoch 12. A foundation alias
   appears at 13. Even an empty field vector fails the epoch comparison.
3. Candidate radius 20, object radius 61, margin 4, horizontal offset 84
   and height difference 31. Both legacy overlap predicates hold. The
   centre lies outside the legacy 85 m sphere. A cylinder of limits 85
   and 32 needs at least 90.82400564 m after outward rounding under the
   assumed centre model. This is a geometric counterexample, not a DCS trace.
4. A 204,801 m segment needs 513 intervals at 400 m. Capping at 512 gives
   400.001953125 m. Preserve 1,542 indexed samples across chunks or reject
   that resolution. A missing last chunk cannot publish a final peak.

### Review boundary

Offline arithmetic checked 1,440 synthetic rectangle corner rotations at
integer degrees, the pad lattice, the sphere counterexample, a synthetic
offset strip and the spacing threshold. These checks establish arithmetic
only. Still require assembled caller coverage, native enumeration and
termination semantics, exact model envelopes, field registry completeness,
terrain stability, callback cost and host interruption measurements.
N03 must specify bounded encoding and references. N05 must retain pending
effect evidence. N06 must specify cache invalidation. N10 must exercise
fixtures and measure maximum callback time, queue age and stop latency.
No new gameplay behaviour or native permission follows from this design.

## 7. Revision 2 · Bounded execution and expiry

This section controls scheduling and lifetime where the earlier sketches omit
a guard. The numbers below are proposed storage limits and accounting rules.
They do not assert how quickly DCS will answer.

### 7.1 Ownership and charges

Use N02A's existing queues and clocks. A standalone admitted read owns one
normal record. A manager prerequisite uses its existing validation step or a
separately admitted read with an explicit dependency. Never allocate a nested
record while holding the only slot needed for its completion. Reserve all
required capacity before dependent admission or defer the parent. The final
dynamic check is part of the manager's bounded grant turn. A bulk job is
never a substitute for this check. Mandatory post-invocation evidence stays
in the original verification lane. Optional previews cannot become mandatory
by changing a request flag.

| Work | Charge and yield boundary |
|---|---|
| Validate a request | One bounded header or one indexed row per visit. No traversal hidden in admission. |
| Sample stable terrain | One channel at one point per observation visit including validation and append to pre-reserved row. |
| Resolve fields | One bounded index entry or one geometry primitive comparison per visit. Revalidate the pinned input revision on resume. |
| Search live objects | One indivisible call only if its entire visit limit, stop behaviour and elapsed bound fit the approved profile. Charge every visitor against that limit. |
| Publish, release, reclaim | Separate N02A maintenance visits. One bounded transition each. No recursive release of a whole dependency graph. |

The shared limit is eight steps and 1,000 µs per callback, whichever runs
out first. The earlier seven-turn estimate is an arithmetic floor ignoring
lane rotation. With maintenance and four regular lanes continuously eligible,
one observation visit occurs per eight scheduled steps. Thus 54 full rotations
cost 432 steps for 54 observation opportunities. Even if every callback fits
eight steps and this job owns every observation visit, that takes 54 full
callbacks from a rotation boundary before extra work. Short callbacks, other
jobs and backpressure extend elapsed time. No bound in seconds follows.

    visit(job, tick):
        check owner lease, stop latch, job generation and caller authority
        check monotonic and model clocks, input revisions and original deadlines
        if invalid: close eligibility immediately, queue bounded cleanup, return
        if no reserved destination: mark WAIT_BUFFER, return
        bound = approved maximum for next indivisible step including return checks
        if bound missing or exceeds whole tick limit: hold unsupported profile
        else if bound > remaining tick time: defer without advancing cursor
        else:
            stage one result privately, measuring actual elapsed time
            recheck latches, clocks, current token, input revisions and budget
            if overrun: record elapsed, suppress clearance, suspend profile for review
            else if invalidated: discard staged result, close eligibility
            else if failed: record gap, advance only under explicit partial-read policy
            else: commit row and cursor together under owner control

No synchronous wait for a buffer, host reply or scheduler turn. A visit
that defers still consumes a step. Park WAIT_BUFFER until a release or
deadline makes it eligible. Preserve the rotating cursor. No catch-up work.
A search visitor can request termination but cannot promise interruption.
No yielding through a native iterator or retaining borrowed handles. If
a live search plus final fences and invocation cannot fit the approved
manager turn, disable that grant path pending a proven coherence protocol.

### 7.2 Local storage and transfer

Use the existing 16,384 B standalone record. Keep N02A's 1,024 B header,
2,048 B receipt and 2,048 B evidence partitions unchanged. Within its
11,264 B payload propose a 256 B immutable query descriptor, 256 B private
cursor and up to 336 explicit 32 B input rows. Generated ranges instead
use checked parameters in the descriptor. They cannot extend the inline
array. An embedded aircraft or ground prerequisite cannot borrow these
bytes from an already full variant. A separate read must fit independently.
If referenced geometry or evidence cannot stay pinned within the existing
budget, defer admission. No new arena.

| Private cursor partition | Bytes | Contents |
|---|---:|---|
| Identity | 64 | immutable request digest and input revision digest |
| Progress | 64 | eight U64 values for phase, next row, total rows, channel, range start, committed count, sequence and gap mask |
| Clocks | 64 | admission, first observation, latest observation and expiry on each of two clocks |
| Publication | 32 | four U64 fields of the N02A publication token |
| Control | 32 | owner generation, cancellation epoch, status and first failure index as U64 |

Header carries the session and record identity. Digests require the original
pinned inputs. Encode unset timestamps and absence explicitly through status
bits. Validate actual representation and alignment before enabling. Never
copy the private cursor from a worker response.

For indexed terrain results only, propose one outstanding chunk per job from
the existing shared bulk pool. A 128 B header plus 2,044 × 32 B rows fits
65,536 B exactly. Header budget is 32 B publication token, 32 B request
digest, 32 B range fields (sequence, first, count, total) and 32 B content
digest. Bind full job identity, immutable revisions, profile, channel schema
and observation interval through the associated pinned record and receipt.
A row uses U64 global index, two binary64 horizontal coordinates, signed
32-bit height in millimetres and two U16 fields for surface and validity.
This compact height is for preview only. Reject overflow, flag quantisation
and never feed rounded heights back into placement comparisons. Exact
profiles require a separately approved representation. N03 owns wire design.

    build_range(job):
        require 0 <= first <= total and validated nonzero total
        if first == total: finish only with all ranges acknowledged and no gaps
        count = min(2044, total - first)
        stage rows in [first, first + count) in global index order
        publish immutable chunk only after complete validation
        keep first unchanged while awaiting exact acceptance
        on matching acknowledgement of retained range:
            advance first by count once, increment sequence with overflow check
            release producer interest, wait for reader releases before reuse

For a nonzero corridor, index = 3 × station + track, with tracks ordered
left, centre, right relative to the directed segment under the declared
frame. A chunk can split a station. Reconstruct from global index, never
from chunk position. Zero length follows section 5. Check all products
before allocation. A descriptor with zero input points is invalid. A
complete field search with zero hits is a different, valid result.

A repeated identical acknowledgement is inert. A future or conflicting
range cannot advance progress. A stale generation cannot release a new
slot. Transfer acceptance records consumer retention, not durable effect
settlement. Incremental hashing and copying must fit charged visits. A
transport reader may perform bulk work outside the native callback while
holding an immutable lease. A consumer missing prior ranges after restart
must restart the read under a new generation. Never combine two generations.

### 7.3 Freshness and lifetime

    eligible_for_grant(e, now):
        require current session, owner, request, continuity and revision vector
        require valid nondecreasing local clocks and complete required masks
        for clock in [local monotonic, model]:
            require first_required_sample <= last_sample <= now on that clock
            require now < original_expiry on that clock
            require now - first_required_sample < approved_max_age on that clock
        require same permitted turn for dynamic evidence absent stronger proof
        require current claim and all independent safety gates

Set each expiry by checked addition at admission from the approved profile,
capped by the caller's earlier deadline in that clock domain. No configured
limit means no clearance. Use the earliest contributing observation per
clock, including reused inputs. A revision-only static exemption requires
explicit proof under N06. Missing timestamps, wrap, backwards time or equality
at expiry close eligibility. Never compare clocks across processes. A pause
cannot extend the real deadline. Displaying progress, chunk acceptance,
retrying publication or replacing a worker cannot reset either deadline.
N02A's 10 s no-progress diagnostic does not authorise cancellation of a
parent, a refund or release of its held scope.

    close_read(token, reason):
        in owner order invalidate future acquisitions and grant eligibility
        detach unfinished private work when no callback still owns it
        retain immutable publications until exact readers release
        preserve manager evidence independently if grant already linearised
        queue normal bounded release and contiguous N02A reclamation

    grant_turn(manager, evidence):
        acquire current immutable evidence and reserve effect retention
        repeat final_check fences from section 4 under the manager owner
        if any failed: drop provisional interest, do not invoke
        bind effect evidence before crossing the existing invocation boundary
        invoke once through manager, follow original verification and receipt

There is one grant path. The second sketch refines the last step of section
4. It does not call a second grant. Before invocation, invalidation prevents
use even if a reader still holds the bytes. After invocation, cancellation
can stop a preview but cannot erase the effect. If authority or power changes
during an indivisible call, preserve uncertainty and follow the restricted
verification and shutdown rules. No normal rescan on battery.

Reclaim only after all relevant producer, reader and effect interests are
released or safely transferred, with required durable disposition and the
normal sequence watermark. A timeout can invalidate eligibility without
freeing memory. A lost reader requires proven detach or quarantine within
the existing lane or archive budget. Exhaustion closes dependent admission.
A late release must match full token and reader identity once. Generation
wrap requires a fresh context before reuse.

## 8. Revision 2 adverse cases

| IDs | Injected events | Expected result |
|---|---|---|
| TW40–42 | 336 explicit rows, 337 rows, oversized generated product | fit payload, reject inline, reject before materialisation |
| TW43–45 | 2,044 rows, 2,045 rows, split corridor station | one full chunk, full plus one row, preserve track order |
| TW46–48 | ACK repeated, future ACK, old release after reuse | no second advance, no skipped range, no new pin released |
| TW49–51 | no free buffer, deadline during wait, consumer forgets prior ranges | park, expire read, restart generation |
| TW52–54 | callback ends before next step, overrun during search, unsupported stop semantics | defer unchanged, suppress clearance, disable negative proof |
| TW55–57 | equality at real expiry, model rollback, repeated model timestamp | expire, fault, no additional dwell or renewed freshness |
| TW58–60 | cancellation before acquire, after acquire before grant, after invocation | deny acquire, deny grant while retaining bytes, preserve effect |
| TW61–63 | invalidation midway through row, rehost with old reader, archive full | no cursor advance, retain old bytes, deny dependent admission |
| TW64–66 | lost callback on battery, conflicting duplicate chunk, stale prerequisite after field refresh | independent stop path, invalidate stream, revalidate affected input before grant |

### Offline review

Checked contiguous half-open chunk coverage and byte ceilings for totals
1 through 10,000. Checked a small serial ordering model with publication,
reader acquisition, close, reader release, grant attempt and wrong-generation
release. Publication precedes acquisition and acquisition precedes release
and grant attempt. Across 60 orders, 12 retained an effect and 48 did not.
No released slot retained a live interest in that model. The model assumes
an ordered owner and excludes native re-entry, concurrent memory ordering,
transport failures and persistent recovery. It does not execute TW01–66.

## 9. Dependency and capacity review

Consider a 256-record window with a parent at its head and a later read
whose release requires retirement. If the parent waits for that retirement,
the watermark cannot pass the parent. A different cycle occurs if the
parent pins the earliest read slot while waiting for a new free slot.

Use the following stricter admission rule for this revision. It supersedes
any interpretation of section 7.1 allowing parent-first child admission.

    prepare_dependency(intent):
        before parent admission obtain the stable prerequisite
        reserve independent bounded retention for the required result
        copy or transfer verified evidence under its immutable identity
        verify destination ownership before dropping source interest
        acknowledge the read through normal receipt handling
        only now admit parent when normal window and capacity permit
        recheck eligibility at admission and again at grant

The parent consumes retained evidence, never a child retirement event.
Do not keep the original request slot pinned for a future parent. If the
only available transfer would require admitting the parent first, decline
the design profile. Embedded validation can still run inside its own record.
A stale prerequisite on an admitted parent closes grant eligibility. Use
bounded in-record revalidation if supported. Otherwise report HELD for
authority disposition under N02A. No new child behind that parent, implicit
cancellation or automatic repeated intent. Never move physical checks out
of the final turn to make the sequence fit.

If handoff fails before destination ownership is confirmed, keep the source
and prevent dependent admission. If confirmation is lost after transfer,
reconcile using the same transfer identity before releasing either side.
Two copies convey one right to use the evidence. Neither copy supplies a
second effect entitlement. Unresolved ownership consumes reserved capacity.

At one full 64 KiB chunk per record, two full 256-record lanes would require
32 MiB for chunks alone. The actual shared transport and bulk pool is 4 MiB,
at most 64 such chunks even before other uses. One outstanding chunk per job
is a ceiling, never a reservation guarantee. Use only granted shared credits
after other reservations, metadata, alignment and quarantined buffers have
been accounted for. No credit means defer before starting a chunk. Do not
hold a bulk buffer while waiting for an effect or a second bulk buffer.
Effect retention requires independent budgeted storage. Missing proof of
such storage disables the dependent profile.

| IDs | Injected events | Expected result |
|---|---|---|
| TW67–69 | full window before parent, child requested behind admitted parent, stale retained proof | defer without original read pin, deny nested admission, close eligibility |
| TW70–72 | lost transfer confirmation, pool exhausted by old readers, destination too small | reconcile same transfer, backpressure, no source release or truncation |

Offline arithmetic checked all 256 starting offsets at each window length
0 through 256. The 65,792 layouts had no duplicate occupied index and the
next index collided with the oldest exactly at full capacity. This tests
index arithmetic only. It does not establish scheduler liveness.

Revision 2 closes the local scheduling and interruption review on paper.

## 10. Revision 3 · Cross-system contract

Reviewed against N02A revision 6, N02B.1 revision 5, N02B.2 revision 4
and N02B.3 on main at df503a11. This section governs the earlier sketches.
The reader produces observations. The manager owns candidate selection,
reservations and final invocation. A reported blocker and a usable planning
result are separate facts.

### 10.1 Capability register

All seven operations start UNAVAILABLE. Follow N02A discovery for each
exact build, context and profile. An explicitly approved isolated lab can
use READ_ONLY_TEST for supported reads with the normal host gates. Lab
evidence cannot satisfy campaign dependencies. Only locally verified
profiles may become ENABLED. Recheck the effective capability at use,
including each required dependency. A build change invalidates prior proof.
No row authorises a native mutation.

| Operation | Proof needed before operational use | If absent |
|---|---|---|
| TERRAIN.POINTS | coordinate projection, map domain, channel units, invalid returns and stable revision | affected channel unknown |
| TERRAIN.PROFILE | enabled point reads, exact role samples, model extent and tolerance tests | no acceptable sampled profile |
| FIELD.INTERSECTIONS | complete registry bounds, binding aliases, layer coverage, axis convention and refresh order | no outside conclusion |
| WORLD.OVERLAP | required classes, bounded visitor, identity, volume selection, completion and coherent observation window | no negative conclusion |
| PLACEMENT.CHECK | all role-required profiles, exact dimensions, shared reservation projection and bounded final turn | no placement permission |
| TERRAIN.CORRIDOR | indexed point reads, validated range assembly, precision and spacing metadata | no completed sampled peak |
| WORLD.ROAD_POINT | network identifier, frame, displacement, no-result semantics and bounded cost | optional hint absent |

Corridor previews and road hints are independent of ordinary stand checks.
A verified narrow profile may remain usable when an unrelated optional
profile fails. If a purpose requires a missing layer, the caller cannot
drop it or substitute an easier profile.

### 10.2 One observation, separate decisions

Use N02B.2 CoverageKey in full for each field. Compare FieldBindingKey
(including binding generation), GeometryRevision, ValidityRevision,
CoverageRevision and QueryContractId. Compare the index epoch even with
zero hits. Pin the complete vector or a verified immutable reference.
An unchanged rectangle does not imply unchanged search coverage. A new
refresh attempt alone does not revoke a still-valid published revision.
Order observations with FactOrder. A newer failed required read removes
permission from an older clear result. A late superseded reply cannot
overwrite a newer success.

    interpret(query, observation):
        if superseded: discard reply without changing current facts
        if scope changed or stale: return STALE, no current permission
        if invalid source or contradictory same-predicate proofs:
            quarantine affected evidence, return UNKNOWN with reason
        exact = independently validated current physical intersection
        excluded = proven conservative exclusion under this purpose
        complete = all required layers COMPLETE and gap mask empty
        negative = explicit supported negative proof for this predicate

        occupancy = UNKNOWN
        if exact: occupancy = OCCUPIED_OBSERVED
        else if complete and negative: occupancy = CLEAR_OBSERVED

        placement = UNKNOWN
        if exact or excluded or proven role failure: placement = BLOCKED
        else if complete and negative and every role predicate passed:
            placement = CLEAR
        return occupancy, placement, coverage, proof references and reasons

Use this logic separately for each requested predicate. A setback or
reservation can exclude placement while physical occupancy remains clear.
For field membership use INSIDE_OBSERVED on exact current inclusion,
OUTSIDE_OBSERVED only on complete verified exclusion, otherwise UNKNOWN.
A ground margin cannot supply either aircraft membership result.
Two proofs conflict only for the same predicate, identity, volume and
observation interval. A new observation of movement supersedes the old
one under the normal ordering rule. Neither a conservative envelope hit
nor a missing availability flag identifies a physical object.

    ground_candidate(plan, result):
        if plan inputs changed or result stale: discard speculative plan, return STALE
        if required coverage incomplete or invalid: keep point, yield NEED_EVIDENCE
        if result.placement == BLOCKED: advance candidate exactly once
        else if result.placement == CLEAR: store provisional pose by original slot
        else: keep point, yield NEED_EVIDENCE

A cheap, fully determined domain or within-plan conflict still follows
N02B.3 before requesting the world search. For an early physical hit,
report the witness immediately. Where the ground plan needs complete
coverage, schedule a bounded completion pass without early positive exit.
If completion cannot be proven, hold the affected request with a reason
at the original deadline. Never loop on the same early exit, skip the
candidate as exhausted or return NO_FIT from missing evidence.

    manager_use(intent, result):
        require enabled profile and exact evidence for every affected slot
        require current complete placement checks and original role rules
        for a stand require native availability, compatible terminal,
            physical clearance and the correct reservation independently
        compare all field keys, empty-area epoch, live occupancy and claims
        check current power, clocks, owner and remaining turn allowance
        on any failed check: withhold grant, retain manager disposition
        otherwise continue the single N02B.1 invocation path

For a package, validate all affected footprints including children and
the spaces between samples inside required envelopes. No partial grant
from a clear subset. A newly observed static does not establish usable
field services or warehouse readiness. After invocation, a failed read
is evidence for verification or review. It cannot cause a second creation,
a refund or removal. Battery or unknown AC closes ordinary workload even
with a complete result. Restricted verification requires the separate
N02A safety lease.

### 10.3 Acceptance additions

| IDs | Injected cases | Expected result |
|---|---|---|
| TW73–75 | changed coverage only, changed query contract only, rebound field with identical geometry | reject old permission in each case |
| TW76–78 | exact hit with partial coverage, envelope-only hit, contradictory same-scope proofs | report occupied and retain ground point, exclude without asserting occupancy, quarantine conflict |
| TW79–81 | valid refresh still staging, late failed superseded reply, newer required failure | preserve valid epoch, ignore old reply, withdraw older permission |
| TW82–84 | lab evidence in normal session, unavailable optional road hint, missing required stand layer | refuse promotion, preserve unrelated checks, no stand grant |
| TW85–87 | one unknown child, early hit without bounded completion, expired evidence after grant | withhold package, hold without NO_FIT, preserve effect |
| TW88–90 | physically clear space reserved by another owner, physical clearance with native availability unknown, power revoked before invocation | respect other claim, defer stand, stop normal work |

### 10.4 Offline review and handoff

A reduced truth table combined four coverage statuses with ten Boolean
inputs for current scope, exact hit, conservative exclusion, negative proof,
enabled profile, terrain pass, valid reservation, native availability,
normal power and coherent turn. The fixture assumes an unchanged plan,
all other guards satisfied and missing terrain proof when terrain pass is
false. It models one shared candidate with the stand gates applied as
an extra filter. Of 4,096 combinations, 2,560 reset stale scope, 1,248
waited, 256 advanced and 32 accepted a provisional pose. Only one also
passed every stand gate. This is a logic check, not a probability or
execution of the native fixtures.

Local terrain and world query design review complete. TW01–90 and four
walkthroughs remain specifications. N03 owns encoding and transfer proof,
N04 capability discovery and admission, N05 evidence retention, N06 map
coherence, N07 manager integration and N10 native coverage, interruption
and cost measurements. Reopen this review if a required proof fails or
a downstream contract changes. No production profile enabled.
