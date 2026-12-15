# N06 · Syria map cache and general navigation

15 December 2026 · Local design · Baseline 322a748f

## 1. Separate static shape, observed world and presentation

rebuild/territory06.py 12–35 validates rebuild/sites06.json. It contains
201 Syria sites, 158 circles and 43 quadrilaterals. The 44 airbase records
are campaign locations, not a complete native field registry. The other
locations are 101 outposts, 24 air-defence sites, 16 oil sites and 16
factories. All endpoint IDs in rebuild/front_edges21.json's 566 edges
exist. As rebuild/lua/frontline.lua indicates, these are approximate
display boundaries. They are neither roads nor ownership proof.

Earlier src/mission/campaign/streaming.lua 35–64 attached game ranges
to stored templates. Retain keyed locality. Avoid duplicating full unit
definitions per tile. The current foundation.lua 1367–1385 corridor and
ground_construction.lua 624–665 road lookups are sampled evidence.
Keep N02B.5 live checks. An external coarse map can eliminate repeated
planning work but cannot authorise a spawn or certify an unobstructed path.

## 2. Schema and export

    MapKey = (theatre, terrain build evidence, coordinate schema,
              source catalogue digest, sampling profile, compiler revision)
    TileKey = (MapKey, layer, level, signed eastIndex, signed northIndex)
    Tile = (TileKey, bounds, spacing, origin, dimensions, validity mask,
            source revision, actual sample interval, neighbours, digest)
    OverlayKey = (campaign, session, layer, audience, source revision)

Use local world x,z metres and separate vertical y. Index x then z without
assuming geographic north. Validate screen and geographic transformations
with independent reference points. No hard-coded Syria origin conversions.
All derived keys use floor division for negative coordinates. Proposed
4,096 m cells and 128 m coarse spacing give 32 intervals per axis.
A 33 × 33 vertex lattice includes the shared border. Fetch each border
from its canonical global sample key. Adjacent tiles using a different
map revision cannot be stitched.

    export_visit(job):
        require normal AC and optional budget, matching map revision
        enumerate one deterministic page of N02B.5 point requests
        record original sample index, quality, units and coordinate proof
        verify exact page receipt, reject conflicting duplicate or mixed build
        stage immutable tile with unknown cells explicit
        publish complete manifest only after expected coverage and digest checks

Use approved runtime observations and project catalogue data only. No
private terrain format dependency. Missing map version proof limits reuse
to the current proven context. Keep incomplete previews labelled. No
background export on battery. Cancel speculative work at host stop.

Proposed preview payload per vertex is signed 32-bit height in millimetres,
one surface byte and one validity byte. 1,089 × 6 + 256 B metadata =
6,790 B before indexes and allocator overhead. Round only for previews.
Preserve extrema and unknown masks at coarser levels. A complete set of
valid discrete samples still provides no continuous clearance guarantee.
Bound resident bytes using host credits and evict unpinned least recently
used tiles. A pinned working set that cannot fit returns deferred. Never
borrow memory from the native verifier arena.

## 3. Index and invalidation

    index(shape):
        circle bounds = centre plus and minus radius
        polygon bounds = extrema of all validated vertices
        include cells from floor(min / 4096) through floor(max / 4096)
        add one stable shape reference per intersected bounding cell

    query(shape, purpose):
        expand by purpose margin and candidate extent
        collect referenced IDs, deduplicate and sort stably
        apply exact purpose-specific geometry to each candidate
        return positives with coverage status and missing tile keys

Closed boundary contact deliberately includes the cell on the high side.
Reject invalid polygons, inconsistent winding interpretation and arithmetic
overflow. Guard huge rectangular enumerations with a cursor. Avoid a single
unbounded scan even for a map-wide preview. A negative result requires a
complete matching area revision, including empty tiles. Changes to ownership
invalidate only affected projections. A terrain build change invalidates all
derived tiles, transforms and navigation results. A field validity change
invalidates dependent stands and queries even if the coordinates match.
Stale overlays never fill missing native facts.

## 4. General game navigation

    path_step(job):
        require same graph revision, movement profile and endpoints
        pop smallest (estimated total, cost so far, stable node ID)
        skip stale queue entries, charge each pop and edge evaluation
        for each eligible edge under remaining budget:
            reject invalid, negative or overflowing cost
            if coverage absent: record missing dependency, skip edge
            if improved cost: update parent and enqueue stable candidate
        yield complete cursor including current neighbour on budget exhaustion

For a uniform four-neighbour preview, Manhattan distance times the minimum
step cost is admissible. For an irregular road graph use zero unless a lower
bound is proven. Stop on a settled goal. Reconstruct under bounded parent
checks with cycle detection. Return a supported candidate with contributing
revisions and any unresolved alternatives. Claim no global optimum with
missing edges. If the frontier exhausts, distinguish incomplete coverage
from proven disconnection. A snapped endpoint needs the right network,
maximum displacement and a separately valid connector. Never draw a straight
traversable segment across a missing edge. Native movement remains with DCS.

A proposed route depends on its exact graph and local overlays. A changed
tile on that path invalidates the dependent segment before submission.
An unrelated UI pan cannot change an accepted order. No faction-private
dynamic observations enter the reusable static cache.

## 5. Verification

| IDs | Inputs | Expected |
|---|---|---|
| MP01–03 | negative coordinates, exact cell boundary, large polygon | floor indexing, include contact, no missed candidate |
| MP04–06 | missing border, conflicting duplicate, mixed map builds | incomplete, quarantine, reject |
| MP07–09 | unknown altitude, empty uncached tile, converted frame mismatch | no invented ground, unknown, disable transformation |
| MP10–12 | invalid road snap, unknown edge, exhausted search budget | reject, partial coverage, resumable cursor |
| MP13–15 | captured site, field revision change, power revoked | update overlay, invalidate dependants, cancel optional export |
| MP16–18 | all tiles pinned, cyclic parent, false audience | defer, reject corrupt path, suppress projection |

Offline catalogue indexing used 515 occupied cells and 516 site references,
at most two references per cell. For each site centre and half-width
0, 150, 4,000, 20,000 or 50,000 m, a brute-force bounding-box comparison
found zero missed candidates in 1,005 queries. This does not validate
native airbase extents. Separately A* matched breadth-first path length
or disconnection for 11,520 valid endpoint pairs over all 512 obstacle
masks of a 3 × 3 uniform grid. No actual Syria terrain was exported.

Local design complete. MP01–18, native coordinate anchors, actual export
coverage, memory footprint, path execution and latency remain N10 tests.

### Encoding boundary

The earlier ai-implementation/06-map-persistence.md reference uses metre
cell centres with signed little-endian 32-bit heights, one surface byte and
a separate validity bitset. Keep that as a distinct schema. The millimetre
vertex example here is a preview candidate only. Never identify either by
byte count alone. Record origin, units, sample convention, byte order,
validity layout and level. Apply floor to coordinates relative to origin.
The test index uses origin (0,0). Reject out-of-domain coordinates instead
of clamping. No silent centre-to-vertex conversion.


## 6. Deferred map portability (future direction)

Owner scope clarification: get the new campaign working on Syria first.
Use the existing Syria catalogue, mission template and map data paths for the
initial implementation. Do not introduce a universal package loader, terrain
selection, new map generator/editor, second-map fixtures or cross-map schema
migration as prerequisites for Syria. Keep existing map data separate from
core logic where convenient, without adding speculative abstraction or
rewriting working functions solely for portability. Preserve Syria identity,
coordinate validity, save integrity and native validation. The following
package proposal is retained for a later phase, not an initial release gate.
Keep Level 4 access and existing native validation restrictions.

### Package boundary

Proposed logical layout (filenames and wire encoding subject to implementation review):

    Maps/<theatre-id>/
        map.json             # manifest, schema, native theatre, bounds, transforms
        locations.json       # campaign sites, types, geometry and stable local IDs
        airfields.json       # native bindings, runway and parking export
        campaign.json        # HQ, opening ownership and configurable entry points
        terrain.cache        # optional versioned static tiles
        navigation.cache     # optional versioned derived graph
        template.miz         # terrain-specific base mission

The manifest records package version, supported schema versions, native terrain
identity/build evidence, catalogue and template digests, required and optional
capabilities, cache provenance, coordinate units and transform validity.
Distinguish native airfield identities from campaign locations. Namespace IDs
by theatre and package identity; save headers and protocol sessions bind to the
selected package and compatible revision. Incompatible saves fail closed;
never silently relocate entities or start a fresh campaign.

Core code consumes typed map queries, not theatre names, location names,
hardcoded coordinates, runway headings, map sizes or assumed airbase density.
Syria's Rayak HQ, site geometry and display edges belong to its package.
The engine, authority, guard, aircraft/ground managers, economy, logistics,
Commander and player workflows share the same interface. Map-specific native
quirks use explicitly validated adapter capabilities or data overrides, not
unconditional branches in campaign logic.

### Package generation and review

    prepare_map(native_theatre, author_choices):
        verify installed terrain and matching mission template
        export supported airfield, runway and stand observations
        validate coordinate reference points and boundaries
        sample available terrain and surface data within host credits
        generate optional navigation and candidate campaign site data
        require author review of site types, HQ, initial ownership and entry points
        validate all references, geometry, reachability and required capabilities
        write manifest and immutable revision; publish only validated package

Extract roads only where supported; otherwise mark coverage unknown. Factories,
oil sites and other authored locations may need manual placement. Generate
candidate locations separately from authoritative selections. Supplier entry
points must not assume a coastline; use configured, validated entry regions
and a supported fallback or explicitly disable the affected delivery path.
Do not infer placement safety or native ATC clearance from static exports.
Commander must use the selected package's bounds and transforms, and expose
missing layers rather than displaying Syria defaults. A graphical map editor
is optional later work, not a dependency for the first port.

### Deferred portability acceptance additions

| ID | Exercise | Expected |
|---|---|---|
| MP19 | Load a synthetic second package with different origin, field IDs, heading and bounds | same core binary; correct map-specific references |
| MP20 | No coast or no known road coverage | explicit supported entry policy; no invented road |
| MP21 | Mismatched terrain, template or saved package | fail startup before mutations |
| MP22 | Missing optional layer or unknown capability | degraded map function; no false positive |
| MP23 | Same local site ID in different theatres | no cross-package save, cache or observation collision |
| MP24 | Change only package data and run core fixtures | no Syria-specific constants or code changes required |
| MP25 | Second real DCS terrain | bulk verify actual bindings, geometry, startup and representative workflows before claiming support |

MP19, MP20 and MP23–25 belong to the later portability phase. Enforce
Syria-specific identity and capability checks corresponding to MP21–22 now,
without requiring a universal package format. Native export reliability
remains unverified. Keep existing 06a30 release unchanged until N10 gates pass.
