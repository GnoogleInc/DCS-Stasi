# 06 — Coarse map, checkpointing and performance

## Static cache contract

General simulator display/logistics and benign navigation only. Native terrain and placement remain final; no threat-based routing, terrain masking or attack path design specified.

```text
CacheKey {schema, theatre_id, map_revision, native_build,
 coordinate_convention, origin_x_m, origin_z_m, step_m,
 width_cells, height_cells, tile_size}
TileHeader {cache_key_digest, tile_x, tile_z, width, height,
 sample_format, byte_count, sha256, completeness}
```

Reference encoding: row-major signed int32 elevation in metres (little endian) and uint8 native surface class in separate contiguous arrays. Unknown represented with separate validity bitset, not zero. Actual surface enum mapping documented by native adapter; do not invent enum values. Coordinate-to-cell: floor((x-origin_x)/step), floor((z-origin_z)/step); reject outside bounds, not clamp. Sample centre convention explicitly recorded; tile index integer division by tile_size, local index remainder. Edge tiles dimensions validated. Raw bytes=5*N + ceil(N/8) validity bytes, excluding headers/indexes. A 1000x1000 grid is 5,125,000 bytes. Previously quoted 5 MB omitted validity mask.

```text
accept_tile(header, bytes):
 require key matches active export
 require coordinates and edge dimensions valid
 require byte_count matches format and digest
 validate known sample values and native surface mapping
 write temp, flush, verify checksum, rename
 mark tile available in manifest
 if all expected tiles verified: mark complete
```

Export incremental native queries in separate test mission. No full export at startup. Partial cache has explicit unknown cells; incompatible cache key invalidates. Cache is read-only for workers; no native calls from worker threads. Navigation candidate interface accepts benign game movement geometry and returns pending native validation; cache cannot certify terrain clearance/obstacles. Actual map bounds, spacing and export cost open.

## Streaming

Persistent records retain ownership and verified state whether represented natively or virtually. Existing streaming rules provide eligibility; no new virtual combat. Request transition only if no pending native mutation. Unload requires exact identity and verified final state/retirement. Native loss versus streamed-out distinct. Active airborne flights remain physical. Host proximity does not become Red intelligence. Friendly units and long-range systems retain existing requirements; actual native capacity validated.

## Persistence protocol

Use existing save manager as sole writer. Candidate revision includes ledger, receipt watermarks, pending reservations, planner state, clock and native verified records. Validate cross-references. Serialize canonical form with stable key ordering; include schema, revision, SHA256. Write to temp in same directory, flush/fsync where supported, verify readback, atomically rename to immutable revision path. Update selection pointer only after revision exists. On Windows sharing errors defer; never delete last good revision. Keep existing retention policy and older playable saves. If failure before pointer update, scan valid complete revisions according to explicit recovery rule, never merge revisions. Validate checksum and schema, choose highest valid revision in campaign; unresolved native requests reconciled on startup. Offline wall time ignored.

## Performance test methodology

Use fixed-seed fixture replay, identical inputs and stable output digest, warmup separately, record median, p95 (nearest-rank), max, throughput, peak memory and queue age. Compare reference Python and candidate C++ on same machine and configuration. Measure native request-to-receipt and native update overhead separately. Include dirty update, unchanged snapshot, full replay, ledger contention and checkpoint I/O. Test map export cost per tile, cache open/lookup, missing tile and invalidation. Do not introduce arbitrary sortie caps; work scheduling and physical engine capacity distinct. No claimed speedup before actual measurements. F27–F30.
