# System map · how the pieces fit

Current release: see `rebuild/release.py` (`CURRENT`). This page describes the code as it stands. [Rebuild decision](architecture.md) records why it is shaped this way, and [roadmap](plan/roadmap.md) says what comes next.

For the proposed future host/C++ architecture and terrain cache, see
[external campaign engine](plan/external-campaign-engine.md). This system
map describes the current live Python/Lua implementation, not that proposal.

## One-minute picture

```
 Saved Games/DCS/                                         the host's PC
 ┌──────────────────────────────────────────────────────────────────────────────┐
 │  DCS.exe (multiplayer host)                                                  │
 │  ┌──────────────────────────────┐   hook file API    ┌─────────────────────┐ │
 │  │ Mission script (Lua 5.1)     │◄── net.dostring_in─│ StasiDebugHook.lua  │ │
 │  │ rebuild/lua/foundation.lua   │                    │ (Scripts/Hooks)     │ │
 │  │ owns every native mutation   │                    └──────────▲──────────┘ │
 │  └───────────────┬──────────────┘                               │ polls      │
 │                  │ env.info lines                  StasiDebug/ request.txt    │
 │                  ▼                                              restore.txt   │
 │            Logs/dcs.log                                         save-now.txt  │
 └──────────────────┼──────────────────────────────────────────────▲─────────────┘
                    │ tailed                                       │ written
 ┌──────────────────▼──────────────────────────────────────────────┴─────────────┐
 │ Host Python (rebuild/, started by Start Stasi.cmd → launch03.py)              │
 │   debug_bridge  typed requests ⇄ log acknowledgements                         │
 │   market03      session order book (what was bought, what state it is in)     │
 │   campaign04    log checkpoints → verified save-*.json; restore packet        │
 │     manage04    which campaign is active, load / import / export / new         │
 │     world04     builds the next hostable MIZ from the last save               │
 │   commander03   localhost HTTP + Commander.html (host controls, friends later)│
 └───────────────────────────────────────────────────────────────────────────────┘
```

DCS is the authority for anything physical. Python never touches a running mission, and the mission never reads a file. The crossings are the typed request, restore, save and defeat hook files in, and log lines out.

## Where things live

| Concern | File | Notes |
|---|---|---|
| Which release is current | `rebuild/release.py` | The only place a tag is spelled. `tools/check_release.py` enforces it. |
| Mission runtime (the live game logic) | `rebuild/lua/foundation.lua` | One chunk, shared locals. Packed into the MIZ as `l10n/DEFAULT/foundation.lua`. |
| Release files | `releases/DCS_Stasi_Foundation_<tag>.miz` + `.sha256` | Built by `tools/pack_release.py`. Older ones kept as fallbacks. |
| Historical build chain | `rebuild/build04a.py … build05e.py` | Provenance only: each patched the previous MIZ by string replacement. From 05f the plain-text file above is the source and `git diff` shows what a release changed. |
| DCS hook | `rebuild/StasiDebugHook.lua` | Whitelist forwarder. No arbitrary Lua, sockets or `MissionScripting.lua` change. |
| Territory catalogue | `rebuild/sites06.json`, `rebuild/territory06.py` | 201 imported site definitions; schema 5 verified opening ownership, income by owned types, Commander/F10 maps. Capture deferred. |
| Treasury | `rebuild/economy05.py` | Integer cash from verified order states and income from saved advancing simulation seconds. Schema 4 persists the remainder and terminal defeat. |
| Campaign saves | `Saved Games/DCS/StasiCampaign/Syria/` | `save-NNNNNNNNNNNN.json`, newest five kept; `selection.json`; per-session `market-<session>.json`. |
| Prepared missions | `Saved Games/DCS/Missions/Stasi/Stasi_<tag>_A.miz` / `_B.miz` | Alternates so the file being hosted is never overwritten. |
| Legacy campaign | `src/`, `archive/`, `tools/build.py` | 031x. Reference and parity only; not on the 05x path. |

### Inside `foundation.lua` (top to bottom)

1. **`Fleet`**, pure. Serial ledger `AS-001…`: `new, credit, claim, release, loss, counts`.
2. **`Parking`**, pure. Capacity-aware stand choice: `separated, fits, choose, reserve`.
3. **DCS adapters.** `base, rows, clear, spec, reserve` read the world; they never write.
4. **Shared aircraft manager** (`rebuild/lua/aircraft_manager.lua`, injected by `aircraft_manager.py`). Native creation, identity, delayed registration, departure planning and home-airfield geometry. All seven aircraft creation paths use it; route and ownership policy remain with their callers.
4b. **Shared ground and intelligence primitives** (`ground_manager.lua`, `intelligence_manager.lua`). Common ground-group creation, placement checks, capture timers and sensor adapter. Ownership and contact ledgers remain separate by faction; native census is not intelligence.
4a. **Ramp displays.** `create, retire, updateDisplays` own the inert parked aircraft.
5. **Players.** `roster` observes; `reconcile` binds a player unit to a serial (claim, release, loss).
6. **`publish`.** Writes available aircraft counts into the Rayak warehouse.
7. **`StasiFleet.acceptDelivered`.** The only entry point that credits an aircraft.
8. **Events.** Two handlers record births, losses, runway touches and landings. They only set flags.
9. **Cargo.** `depot` (warehouse items), `promise` / `settle` (paid freight), `StasiDebug.submit`.
10. **Supplier flights.** `startSupplier`, `trackFlight`, `debugPoll`, with up to three concurrent slots.
11. **Persistence.** `captureWorld`, `StasiDebug.restore`, `checkpoint`.
12. **`tick`.** The only scheduler (every 2 s). All native mutation happens here, never in an event callback.

## Wire formats

**Log lines** (`env.info`, prefix `[STASI-<tag>] `). The host parses only these:
`resume <boot> <stamp>` · `restored <session> seconds=N` · `debug ready session=` · `debug ack session= id= result= detail=` · `debug flight … state=` · `transport <session> <id> <type> <state>` · `depot <session> a:b:c:d` · `save <session> <seq> <part> <data>!` / `save … end <n> <seconds> <adler32> [request]` · heartbeat `elapsed=… stock=… | occupied= | parked= | held= | lost=`.

**Checkpoint** (chunked 700 characters per log line, adler-32 verified, at most 100 chunks):
`rows ; results ; stands ; flights ; weather ; warehouse`. `rows` is `code:type` per serial with codes `a o h l r`.

**Restore packet** (`restore.txt`, one line, adler-32 at the end):
`boot ; session ; seconds ; rows ; flightIds ; stands ; positions ; warehouse ; manifests ; hash`. The mission only accepts it when `boot` matches the script it is running. It is validated completely before any state changes.

**Hook files** (`Saved Games/DCS/StasiDebug/`): `request.txt` (one typed order or debug action), `restore.txt`, `save-now.txt` in; `forward.txt` and `hook.pulse` out. While `restore.txt` exists the hook forwards nothing else.

## State machines

| Thing | States |
|---|---|
| Aircraft record | `available → occupied → available`; `lost`, `removed` terminal. `held` is a per-session hold (see below). |
| Ramp display | `creating → visible → retiring → gone`. Any surprise calls `failDisplay`: hold the airframe, stop ramp changes, never retry. |
| Supplier flight | `spawning → inbound → touchdown → taxiing → parked → retiring → complete`; side exits `outbound`, `rechecking`, `review`, `lost`, `uncertain_spawn`. |
| Paid order | host: `submitted → dispatched/restart → complete`; also `rejected`, `lost`, `review`, `collected`. Freight is guaranteed: the flight can fail, the cargo still settles once. |

## Invariants the code relies on

- A serial has at most one owner. An unconfirmed disappearance never grants a replacement.
- Native mutations run on the tick only, are verified by reading back, and are never repeated after an ambiguous result.
- Warehouse writes are absolute at restore and additive only once per order; an ambiguous write blocks the depot and records the target for the next host.
- Nothing advances while DCS is off. Time is mission time plus the saved offset.
- The mission is rebuilt from nothing at every host. The save holds data, never handles.

## Releasing

1. Edit `rebuild/lua/foundation.lua` (log tag `STASI-<new>` throughout).
2. In `rebuild/release.py` set `CURRENT` and append the old tag to `COMPATIBLE`.
3. `python tools/pack_release.py <old> <new>` builds the MIZ and its `.sha256`.
4. `python tools/check_release.py` (hash, snapshot equals MIZ, Lua 5.1 compile, no stray tags).
5. Add a note under `docs/`, update the root README, run the suites in [release.md](plan/release.md).

## Things to know when extending

- **DCS embeds Lua 5.1.** Offline Lua tests default to `texlua` (5.3). The suite also passes under real 5.1. A tiny shim (`load` with an environment, `table.unpack`) is all that is needed. Lua 5.1 allows 200 locals per function; the runtime chunk uses about 80.
- Host Python only knows releases listed in `release.py`. A new log line needs a regex in `debug_bridge.py` or `campaign04.py`, a test, and an entry in the wire formats above.
- Known conservative behaviours, not bugs: a supplier flight that ends in `review` keeps its slot until restart; the first ramp fault disables ramp changes until restart; a freight order that times out while the mission is unsafe settles into a blocked depot and restores at the next host.
