# N02B.5 · Terrain and world observations

15 December 2026 · Revision 1 · Pseudocode only. Source baseline 485771e8.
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
| FIELD.INTERSECTIONS | bounded shape, purpose, registry revision | intersecting GeometryKey and ValidityRevision pairs, layer mask and coverage proof including empty sets |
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
            pin GeometryKey and ValidityRevision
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
        if request invalidated or evidence belongs to another scope: STALE
        if independent current blocker exists: BLOCKED with gaps retained
        if any required gap, error, unsupported layer or early exit: UNKNOWN
        if all required predicates passed and coverage complete: CLEAR
        otherwise: UNKNOWN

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
            compare registry epoch and every geometry validity revision
            reject expired evidence on either clock or interrupted coverage
            require CLEAR and unchanged authority immediately before grant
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
